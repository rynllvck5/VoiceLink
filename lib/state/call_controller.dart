import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../background/call_background_service.dart';
import '../config/app_config.dart';
import '../models/call_status.dart';
import '../services/audio_route.dart';
import '../services/share_music.dart';
import '../services/share_music_activation.dart';
import '../signaling/protocol.dart';
import '../webrtc/path_check.dart';
import '../webrtc/peer_connection_service.dart';

/// Which phone creates the WebRTC offer.
enum CallRole { host, guest }

/// Runs one voice call: WebRTC offer/answer/ICE over the local signaling
/// link, the timer, mute/speaker, the local-path check and the background
/// call service.
class CallController extends ChangeNotifier {
  CallController({
    required this.role,
    required this.peerName,
    required this.sendSignal,
    required Stream<SignalMessage> messages,
    required Stream<String> closed,
    required this.closeSignaling,
    bool speakerOn = true,
    PeerConnectionService Function()? peerFactory,
    ShareMusicActivation? shareMusicActivation,
    this.connectTimeout = AppConfig.callConnectTimeout,
    this.reconnectTimeout = AppConfig.reconnectTimeout,
  }) : _peer =
           (peerFactory ??
           () => PeerConnectionService(isHost: role == CallRole.host))(),
       _activation = shareMusicActivation ?? ShareMusicActivation() {
    _messagesSub = messages.listen(_onMessageReceived);
    _closedSub = closed.listen(_onSignalingClosed);
    _audioOutput = speakerOn
        ? AudioOutputMode.loudspeaker
        : AudioOutputMode.phone;
    _audioRouteSub = AudioRoute.events.listen(_onAudioRouteChanged);
  }

  final CallRole role;

  /// Name shown for the other device. The guest screen sets it after sign-in.
  String peerName;

  final Duration connectTimeout;
  final Duration reconnectTimeout;

  /// Send one signaling message to the other phone.
  final bool Function(SignalMessage message) sendSignal;

  /// End the signaling link.
  final Future<void> Function() closeSignaling;

  final PeerConnectionService _peer;
  final ShareMusicActivation _activation;

  StreamSubscription<SignalMessage>? _messagesSub;
  StreamSubscription<String>? _closedSub;
  StreamSubscription<AudioRouteState>? _audioRouteSub;
  StreamSubscription<String>? _shareMusicSub;

  final List<SignalMessage> _incoming = <SignalMessage>[];
  Future<void> _messageQueue = Future<void>.value();

  CallStatus _status = CallStatus.connecting;
  bool _muted = false;
  Duration _elapsed = Duration.zero;
  LocalPathResult? _localPath;
  String? _endedReason;
  String? _pendingClosedReason;
  Timer? _ticker;
  Timer? _connectTimer;
  Timer? _reconnectTimer;
  bool _started = false;
  bool _initialized = false;
  bool _checkingPath = false;
  bool _pathVerified = false;
  bool _ended = false;
  bool _disposed = false;
  late AudioOutputMode _audioOutput;
  bool _headsetAvailable = false;
  bool _sharingMusic = false;
  bool _peerSharingMusic = false;
  bool _shareMusicBusy = false;
  String? _notice;
  int _noticeSeq = 0;

  CallStatus get status => _status;
  bool get muted => _muted;
  Duration get elapsed => _elapsed;
  bool get isEnded => _ended;

  /// Active audio output: loudspeaker, phone (earpiece) or headset.
  AudioOutputMode get audioOutput => _audioOutput;

  /// True when a wired, USB or Bluetooth headset is connected.
  bool get headsetAvailable => _headsetAvailable;

  /// True when the loudspeaker is the active output.
  bool get speakerOn => _audioOutput == AudioOutputMode.loudspeaker;

  /// True while this phone shares its sound in the call.
  bool get sharingMusic => _sharingMusic;

  /// True while the other phone shares its sound in the call.
  bool get peerSharingMusic => _peerSharingMusic;

  /// True while Android shows the consent box or Share Music is stopping.
  bool get shareMusicBusy => _shareMusicBusy;

  /// Last short message for the call screen. Check [noticeSeq] for new ones.
  String? get notice => _notice;

  /// Changes each time [notice] is set.
  int get noticeSeq => _noticeSeq;

  /// Addresses of the verified local path after the call connects.
  LocalPathResult? get localPath => _localPath;

  /// Why the call ended. Null after a normal end by this phone.
  String? get endedReason => _endedReason;

  /// Call duration as mm:ss (or hh:mm:ss after one hour).
  String get formattedElapsed {
    final total = _elapsed.inSeconds;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    String two(int value) => value.toString().padLeft(2, '0');
    return hours > 0
        ? '${two(hours)}:${two(minutes)}:${two(seconds)}'
        : '${two(minutes)}:${two(seconds)}';
  }

  /// One line of plain text for the call screen under the timer.
  String get detailText {
    switch (_status) {
      case CallStatus.connecting:
        return 'Setting up the voice connection…';
      case CallStatus.connected:
        final path = _localPath;
        return path == null
            ? 'Voice call connected.'
            : 'Local connection: ${path.localAddress} to '
                  '${path.remoteAddress}';
      case CallStatus.reconnecting:
        return 'Connection is weak. Stay close to the other phone.';
      case CallStatus.ended:
        return _endedReason ?? 'The call has ended.';
    }
  }

  /// Start the call. The call screen calls this once.
  void start() {
    if (_started || _disposed) {
      return;
    }
    _started = true;
    final closedReason = _pendingClosedReason;
    if (closedReason != null) {
      unawaited(_finish(closedReason));
      return;
    }
    _connectTimer = Timer(connectTimeout, () {
      if (_status == CallStatus.connecting) {
        unawaited(_finish('Could not connect. Try again.'));
      }
    });
    unawaited(_startBackground());
    unawaited(_initialize());
  }

  void toggleMute() {
    if (_ended) {
      return;
    }
    _muted = !_muted;
    _peer.setMuted(_muted);
    notifyListeners();
  }

  /// Switch between the loudspeaker and the phone earpiece.
  void toggleSpeaker() {
    if (_ended) {
      return;
    }
    final next = _audioOutput == AudioOutputMode.loudspeaker
        ? AudioOutputMode.phone
        : AudioOutputMode.loudspeaker;
    unawaited(selectAudioOutput(next));
  }

  /// Switch the call sound to [mode]. Android can change the mode again
  /// when the selected output is not available.
  Future<void> selectAudioOutput(AudioOutputMode mode) async {
    if (_ended || _disposed) {
      return;
    }
    if (mode == AudioOutputMode.headset && !_headsetAvailable) {
      return;
    }
    if (mode != _audioOutput) {
      _audioOutput = mode;
      notifyListeners();
    }
    try {
      await _peer.setAudioMode(mode);
    } on Object {
      // Keep the state that Android reports.
    }
  }

  void _onAudioRouteChanged(AudioRouteState state) {
    if (_disposed || _ended) {
      return;
    }
    final notice = state.notice;
    final hasNotice = notice != null && notice.isNotEmpty;
    if (hasNotice) {
      _setNotice(notice);
    }
    if (state.mode == _audioOutput &&
        state.headsetAvailable == _headsetAvailable) {
      if (hasNotice) {
        notifyListeners();
      }
      return;
    }
    _audioOutput = state.mode;
    _headsetAvailable = state.headsetAvailable;
    notifyListeners();
  }

  /// True when this phone can start Share Music (a valid key ticket).
  ///
  /// Otherwise, puts a short message in [notice] and returns false.
  Future<bool> canStartShareMusic() async {
    if (_peerSharingMusic) {
      _setNotice('The other phone is already sharing music.');
      if (!_disposed) {
        notifyListeners();
      }
      return false;
    }
    final activated = await _activation.isActivated();
    if (!activated) {
      _setNotice('Share Music is not activated. Activate it in Settings.');
      if (!_disposed) {
        notifyListeners();
      }
      return false;
    }
    return true;
  }

  /// Ask for the Android consent and start sharing the phone sound.
  Future<void> startShareMusic() async {
    if (_ended || _disposed || _sharingMusic || _shareMusicBusy) {
      return;
    }
    if (_peerSharingMusic) {
      _setNotice('The other phone is already sharing music.');
      if (!_disposed) {
        notifyListeners();
      }
      return;
    }
    _shareMusicBusy = true;
    if (!_disposed) {
      notifyListeners();
    }
    try {
      final activated = await _activation.isActivated();
      if (_ended || _disposed) {
        return;
      }
      if (!activated) {
        _setNotice('Share Music is not activated. Activate it in Settings.');
        return;
      }
      final status = await ShareMusic.start();
      if (_ended || _disposed) {
        if (status == ShareMusicStartStatus.started) {
          await ShareMusic.stop();
        }
        return;
      }
      switch (status) {
        case ShareMusicStartStatus.started:
          _sharingMusic = true;
          sendSignal(const MusicMessage(on: true));
          _shareMusicSub ??= ShareMusic.events.listen(_onShareMusicEvent);
          try {
            await _peer.setMusicMode(true);
          } on Object {
            // Keep sharing even if the phone rejects the higher bitrate.
          }
        case ShareMusicStartStatus.denied:
          break;
        case ShareMusicStartStatus.unsupported:
          _setNotice('Share Music needs Android 10 or newer.');
        case ShareMusicStartStatus.failed:
          _setNotice('Could not start Share Music. Try again.');
      }
    } on Object {
      _setNotice('Could not start Share Music. Try again.');
    } finally {
      _shareMusicBusy = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  /// Stop sharing the phone sound. The voice call continues.
  Future<void> stopShareMusic() async {
    if (!_sharingMusic || _shareMusicBusy) {
      return;
    }
    _shareMusicBusy = true;
    if (!_disposed) {
      notifyListeners();
    }
    await _stopSharing();
    _shareMusicBusy = false;
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _setNotice(String message) {
    _notice = message;
    _noticeSeq++;
  }

  void _onShareMusicEvent(String state) {
    if (_disposed || _ended || !_sharingMusic) {
      return;
    }
    unawaited(_handleShareMusicStopped(state));
  }

  Future<void> _handleShareMusicStopped(String state) async {
    await _stopSharing(
      notice: state == 'error'
          ? 'Share Music stopped because of an error.'
          : 'Share Music stopped.',
    );
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Stop capture, drop the music bitrate and ignore old state events.
  Future<void> _stopSharing({String? notice}) async {
    final wasSharing = _sharingMusic;
    _sharingMusic = false;
    final sub = _shareMusicSub;
    _shareMusicSub = null;
    if (sub != null) {
      try {
        await sub.cancel();
      } on Object {
        // The subscription is already cancelled.
      }
    }
    if (wasSharing) {
      try {
        sendSignal(const MusicMessage(on: false));
      } on Object {
        // The signaling link is already gone.
      }
      try {
        await ShareMusic.stop();
      } on Object {
        // The capture is already stopped.
      }
      try {
        await _peer.setMusicMode(false);
      } on Object {
        // The peer connection is already closed.
      }
    }
    if (notice != null) {
      _setNotice(notice);
    }
  }

  /// End the call by this phone. Sends `bye` and releases all resources.
  void endCall() {
    if (_ended) {
      return;
    }
    unawaited(_finish(null));
  }

  Future<void> _startBackground() async {
    await CallBackgroundService.start(peerName: peerName, onEndCall: endCall);
  }

  Future<void> _initialize() async {
    _peer.setInitialAudioMode(_audioOutput);
    try {
      await _peer.initialize();
    } on Object {
      if (!_ended && !_disposed) {
        await _finish(
          'Could not start the voice call. Check microphone permission '
          'and try again.',
        );
      }
      return;
    }
    if (_ended || _disposed) {
      await _peer.dispose();
      return;
    }
    _peer.onLocalCandidate = _onLocalCandidate;
    _peer.onConnectionState = _onPeerConnectionState;
    if (role == CallRole.host) {
      try {
        final sdp = await _peer.createOffer();
        if (_ended || _disposed) {
          return;
        }
        if (!sendSignal(OfferMessage(sdp: sdp))) {
          await _finish('Could not reach the other phone. Try again.');
          return;
        }
        _peer.markLocalDescriptionSent();
      } on Object {
        if (!_ended && !_disposed) {
          await _finish('Could not start the voice call. Try again.');
        }
        return;
      }
    }
    if (_ended || _disposed) {
      return;
    }
    _initialized = true;
    final queued = List<SignalMessage>.from(_incoming);
    _incoming.clear();
    for (final message in queued) {
      _enqueue(message);
    }
  }

  void _onMessageReceived(SignalMessage message) {
    if (_ended || _disposed) {
      return;
    }
    if (!_initialized) {
      _incoming.add(message);
      return;
    }
    _enqueue(message);
  }

  void _enqueue(SignalMessage message) {
    _messageQueue = _messageQueue.then((_) async {
      if (_ended || _disposed) {
        return;
      }
      try {
        await _handleMessage(message);
      } on Object {
        await _finish('Could not set up the call. Try again.');
      }
    });
  }

  Future<void> _handleMessage(SignalMessage message) async {
    switch (message) {
      case OfferMessage(:final sdp):
        if (role != CallRole.guest) {
          return;
        }
        final answer = await _peer.acceptOffer(sdp);
        if (_ended || _disposed) {
          return;
        }
        if (!sendSignal(AnswerMessage(sdp: answer))) {
          await _finish('The connection to the other phone was lost.');
          return;
        }
        _peer.markLocalDescriptionSent();
      case AnswerMessage(:final sdp):
        if (role != CallRole.host) {
          return;
        }
        await _peer.acceptAnswer(sdp);
      case IceMessage(:final candidate, :final sdpMid, :final sdpMLineIndex):
        await _peer.addRemoteCandidate(
          candidate: candidate,
          sdpMid: sdpMid,
          sdpMLineIndex: sdpMLineIndex,
        );
      case MusicMessage(:final on):
        _peerSharingMusic = on;
        if (!_disposed) {
          notifyListeners();
        }
      case ByeMessage():
        await _finish('The other phone ended the call.');
      case ErrorMessage(:final message):
        await _finish(
          message.trim().isEmpty
              ? 'The other phone reported a problem.'
              : message,
        );
      case AuthMessage() || AuthOkMessage():
        return;
    }
  }

  void _onSignalingClosed(String reason) {
    if (_ended || _disposed) {
      return;
    }
    final text = reason.trim().isEmpty
        ? 'The other phone ended the call.'
        : reason;
    if (!_started) {
      _pendingClosedReason = text;
      return;
    }
    unawaited(_finish(text));
  }

  void _onLocalCandidate(RTCIceCandidate candidate) {
    if (_ended || _disposed) {
      return;
    }
    final text = candidate.candidate;
    if (text == null || text.isEmpty) {
      return;
    }
    final sent = sendSignal(
      IceMessage(
        candidate: text,
        sdpMid: candidate.sdpMid,
        sdpMLineIndex: candidate.sdpMLineIndex,
      ),
    );
    if (kDebugMode && !sent) {
      debugPrint('[OV] ICE candidate not sent: signaling is closed');
    }
  }

  void _onPeerConnectionState(RTCPeerConnectionState state) {
    if (_ended || _disposed) {
      return;
    }
    if (kDebugMode) {
      debugPrint('[OV] host=$role peer state: $state');
    }
    switch (state) {
      case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
        unawaited(_onConnected());
      case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
        _onDisconnected();
      case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        unawaited(_finish('Could not connect. Try again.'));
      case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
        unawaited(_finish('The call ended.'));
      case RTCPeerConnectionState.RTCPeerConnectionStateNew:
      case RTCPeerConnectionState.RTCPeerConnectionStateConnecting:
        break;
    }
  }

  Future<void> _onConnected() async {
    if (_ended || _disposed) {
      return;
    }
    if (_pathVerified) {
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
      if (_status != CallStatus.connected) {
        _status = CallStatus.connected;
        _startTicker();
        notifyListeners();
      }
      return;
    }
    if (_checkingPath) {
      return;
    }
    _checkingPath = true;
    final path = await _checkLocalPath();
    _checkingPath = false;
    if (_ended || _disposed) {
      return;
    }
    if (path == null || !path.isLocal) {
      await _finish('Not a local connection. The call was ended.');
      return;
    }
    _pathVerified = true;
    _localPath = path;
    _connectTimer?.cancel();
    _connectTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _status = CallStatus.connected;
    _startTicker();
    notifyListeners();
  }

  Future<LocalPathResult?> _checkLocalPath() async {
    for (var attempt = 0; attempt < 5; attempt++) {
      if (_ended || _disposed) {
        return null;
      }
      final result = await _peer.checkLocalPath();
      if (result != null) {
        return result;
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    return null;
  }

  void _onDisconnected() {
    if (_ended || _disposed || _status != CallStatus.connected) {
      return;
    }
    _status = CallStatus.reconnecting;
    _ticker?.cancel();
    _ticker = null;
    notifyListeners();
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(reconnectTimeout, () {
      if (_status == CallStatus.reconnecting) {
        unawaited(_finish('Connection lost. Try again.'));
      }
    });
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_status != CallStatus.connected) {
        return;
      }
      _elapsed += const Duration(seconds: 1);
      if (!_disposed) {
        notifyListeners();
      }
    });
  }

  Future<void> _finish(String? reason) async {
    if (_ended) {
      return;
    }
    _ended = true;
    _cancelTimers();
    _status = CallStatus.ended;
    _endedReason = reason;
    if (!_disposed) {
      notifyListeners();
    }
    await _releaseResources(sendBye: true);
  }

  Future<void> _releaseResources({required bool sendBye}) async {
    final wasSharing = _sharingMusic;
    _sharingMusic = false;
    _shareMusicBusy = false;
    final shareSub = _shareMusicSub;
    _shareMusicSub = null;
    if (shareSub != null) {
      try {
        await shareSub.cancel();
      } on Object {
        // The subscription is already cancelled.
      }
    }
    if (wasSharing) {
      try {
        await ShareMusic.stop();
      } on Object {
        // The capture is already stopped.
      }
    }
    try {
      await CallBackgroundService.stop();
    } on Object {
      // The service may not be running.
    }
    if (sendBye) {
      try {
        sendSignal(const ByeMessage(reason: 'ended'));
      } on Object {
        // The signaling link is already gone.
      }
    }
    try {
      await _peer.dispose();
    } on Object {
      // The peer connection is already closed.
    }
    try {
      await closeSignaling();
    } on Object {
      // The signaling link is already closed.
    }
    await _cancelSubscriptions();
  }

  Future<void> _cancelSubscriptions() async {
    final messages = _messagesSub;
    _messagesSub = null;
    if (messages != null) {
      try {
        await messages.cancel();
      } on Object {
        // The subscription is already cancelled.
      }
    }
    final closed = _closedSub;
    _closedSub = null;
    if (closed != null) {
      try {
        await closed.cancel();
      } on Object {
        // The subscription is already cancelled.
      }
    }
    final audioRoute = _audioRouteSub;
    _audioRouteSub = null;
    if (audioRoute != null) {
      try {
        await audioRoute.cancel();
      } on Object {
        // The subscription is already cancelled.
      }
    }
  }

  void _cancelTimers() {
    _ticker?.cancel();
    _ticker = null;
    _connectTimer?.cancel();
    _connectTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  @override
  void dispose() {
    if (!_disposed) {
      _disposed = true;
      _cancelTimers();
      if (!_ended) {
        _ended = true;
        unawaited(_releaseResources(sendBye: true));
      } else {
        unawaited(_cancelSubscriptions());
      }
    }
    super.dispose();
  }
}
