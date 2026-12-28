import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../config/app_config.dart';
import '../services/audio_route.dart';
import 'hotspot_relay.dart';
import 'path_check.dart';

/// Called for each local ICE candidate that is ready to send.
typedef LocalCandidateHandler = void Function(RTCIceCandidate candidate);

/// Called when the WebRTC connection state changes.
typedef ConnectionStateHandler = void Function(RTCPeerConnectionState state);

/// Owns the WebRTC peer connection, the microphone track and audio routing
/// for one call. No STUN or TURN servers are configured: only local
/// candidates are gathered.
class PeerConnectionService {
  PeerConnectionService({required this.isHost});

  /// The host creates the offer; the guest creates the answer.
  final bool isHost;

  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  MediaStreamTrack? _micTrack;
  RTCRtpSender? _audioSender;
  RTCIceCandidatePair? _selectedPair;
  bool _localDescriptionSent = false;
  bool _remoteDescriptionSet = false;
  bool _disposed = false;
  AudioOutputMode _audioMode = AudioOutputMode.loudspeaker;
  bool _audioStarted = false;
  HotspotRelay? _relay;
  final List<RTCIceCandidate> _pendingLocalCandidates = <RTCIceCandidate>[];
  final List<RTCIceCandidate> _pendingRemoteCandidates = <RTCIceCandidate>[];

  LocalCandidateHandler? onLocalCandidate;
  ConnectionStateHandler? onConnectionState;
  void Function(String message)? onError;

  /// True after [dispose] was called.
  bool get isDisposed => _disposed;

  /// Create the microphone track and the peer connection (no offer yet).
  Future<void> initialize() async {
    if (_disposed) {
      throw StateError('Peer connection is disposed.');
    }
    // On a phone that shares its hotspot, WebRTC gathers only loopback
    // candidates. A UDP relay makes the call work there. On a normal Wi-Fi
    // phone detect() returns null and nothing changes.
    HotspotRelay? relay;
    try {
      relay = await HotspotRelay.detect();
    } on Object {
      relay = null;
    }
    if (_disposed) {
      await relay?.close();
      return;
    }
    _relay = relay;
    if (relay != null && kDebugMode) {
      debugPrint('[OV] hotspot relay active on ${relay.hotspotAddress}');
    }
    await _initializeConnection();
  }

  /// Start the microphone, the peer connection and the audio track.
  Future<void> _initializeConnection() async {
    if (_disposed) {
      return;
    }
    if (Platform.isAndroid) {
      try {
        await AudioRoute.start(mode: _audioMode);
        _audioStarted = true;
      } on Object {
        // Audio routing is not available on this platform.
      }
    }

    final stream = await navigator.mediaDevices.getUserMedia(
      <String, dynamic>{
        'audio': <String, dynamic>{
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
          'channelCount': AppConfig.audioChannelCount,
          'sampleRate': AppConfig.audioSampleRate,
        },
        'video': false,
      },
    );
    if (_disposed) {
      await _stopStream(stream);
      return;
    }
    _localStream = stream;
    final tracks = stream.getAudioTracks();
    if (tracks.isEmpty) {
      await _stopStream(stream);
      throw StateError('No microphone track available.');
    }
    final mic = tracks.first;
    _micTrack = mic;
    mic.enabled = true;

    final pc = await createPeerConnection(<String, dynamic>{
      'iceServers': <Map<String, dynamic>>[],
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
    });
    if (_disposed) {
      await pc.close();
      await pc.dispose();
      await _stopStream(stream);
      return;
    }
    _pc = pc;
    pc.onIceCandidate = _handleLocalCandidate;
    pc.onConnectionState = (state) {
      if (!_disposed) {
        onConnectionState?.call(state);
      }
    };
    pc.onSelectedCandidatePairChanged = (pair) {
      _selectedPair = pair;
    };

    _audioSender = await pc.addTrack(mic, stream);
    await _setAudioBitrate(AppConfig.maxAudioBitrateBps);
  }

  /// Create the offer and set it as the local description. Returns the SDP.
  Future<String> createOffer() async {
    final pc = _requirePeerConnection();
    final offer = await pc.createOffer(<String, dynamic>{
      'mandatory': <String, dynamic>{
        'OfferToReceiveAudio': true,
        'OfferToReceiveVideo': false,
      },
      'optional': <dynamic>[],
    });
    await pc.setLocalDescription(offer);
    _logDescription('offer sent', offer.sdp);
    return offer.sdp ?? '';
  }

  /// Apply the remote offer and return the local answer SDP.
  Future<String> acceptOffer(String sdp) async {
    final pc = _requirePeerConnection();
    _logDescription('offer received', sdp);
    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    _remoteDescriptionSet = true;
    await _flushRemoteCandidates();
    final answer = await pc.createAnswer(<String, dynamic>{
      'mandatory': <String, dynamic>{
        'OfferToReceiveAudio': true,
        'OfferToReceiveVideo': false,
      },
      'optional': <dynamic>[],
    });
    await pc.setLocalDescription(answer);
    _logDescription('answer sent', answer.sdp);
    return answer.sdp ?? '';
  }

  /// Apply the remote answer.
  Future<void> acceptAnswer(String sdp) async {
    final pc = _requirePeerConnection();
    _logDescription('answer received', sdp);
    try {
      await pc.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
    } on Object catch (error) {
      _logDescription('answer rejected', sdp);
      debugPrint('[OV] setRemoteDescription(answer) failed: $error');
      rethrow;
    }
    _remoteDescriptionSet = true;
    await _flushRemoteCandidates();
  }

  /// Debug helper: print the m-lines of a session description.
  void _logDescription(String label, String? sdp) {
    if (!kDebugMode || sdp == null) {
      return;
    }
    final lines = sdp.split('\r\n').where((line) => line.startsWith('m='));
    debugPrint('[OV] $label: ${lines.length} m-lines ${lines.join(' | ')}');
  }

  /// Send local candidates only after the offer or answer was sent, so the
  /// other phone never gets a candidate before the description.
  void markLocalDescriptionSent() {
    _localDescriptionSent = true;
    final pending = List<RTCIceCandidate>.from(_pendingLocalCandidates);
    _pendingLocalCandidates.clear();
    for (final candidate in pending) {
      if (!_disposed) {
        onLocalCandidate?.call(candidate);
      }
    }
  }

  /// Add one ICE candidate from the other phone.
  Future<void> addRemoteCandidate({
    required String candidate,
    String? sdpMid,
    int? sdpMLineIndex,
  }) async {
    if (_disposed) {
      return;
    }
    var mapped = candidate;
    final relay = _relay;
    if (relay != null) {
      final String? relayed;
      try {
        relayed = await relay.mapRemoteCandidate(candidate);
      } on Object {
        return;
      }
      if (_disposed || relayed == null) {
        return;
      }
      mapped = relayed;
    }
    final ice = RTCIceCandidate(mapped, sdpMid, sdpMLineIndex);
    if (kDebugMode) {
      debugPrint('[OV] remote candidate: mid=$sdpMid index=$sdpMLineIndex $mapped');
    }
    if (!_remoteDescriptionSet) {
      _pendingRemoteCandidates.add(ice);
      return;
    }
    await _addCandidate(ice);
  }

  /// Mute or unmute the microphone track.
  void setMuted(bool muted) {
    final track = _micTrack;
    if (track == null) {
      return;
    }
    track.enabled = !muted;
  }

  /// Audio output to use when call audio starts.
  void setInitialAudioMode(AudioOutputMode mode) {
    _audioMode = mode;
  }

  /// Switch the call sound to [mode] (loudspeaker, phone or headset).
  Future<void> setAudioMode(AudioOutputMode mode) async {
    if (_disposed) {
      return;
    }
    _audioMode = mode;
    if (!_audioStarted) {
      return;
    }
    try {
      if (Platform.isAndroid) {
        await AudioRoute.select(mode);
      } else if (Platform.isIOS) {
        await Helper.setSpeakerphoneOn(mode == AudioOutputMode.loudspeaker);
      }
    } on Object {
      // Audio routing is not available on this platform.
    }
  }

  /// Check the selected ICE candidate pair. Returns null when the phone has
  /// no statistics or selected pair yet.
  Future<LocalPathResult?> checkLocalPath() async {
    final pc = _pc;
    if (pc == null || _disposed) {
      return null;
    }
    LocalPathResult? result;
    try {
      final stats = await pc.getStats();
      result = PathCheck.fromStats(stats);
    } on Object {
      result = null;
    }
    if (result == null) {
      // Fall back to the selected candidate pair event.
      final pair = _selectedPair;
      if (pair != null) {
        result = PathCheck.fromCandidates(
          pair.local.candidate,
          pair.remote.candidate,
        );
      }
    }
    return _relayPathAddresses(result);
  }

  /// Show the real addresses when the hotspot relay is used, in place of the
  /// loopback relay addresses.
  LocalPathResult? _relayPathAddresses(LocalPathResult? result) {
    final relay = _relay;
    if (result == null || relay == null) {
      return result;
    }
    if (!isLoopbackIpv4(result.localAddress)) {
      return result;
    }
    final remote = relay.remoteAddress;
    if (remote == null) {
      return result;
    }
    return LocalPathResult(
      isLocal: result.isLocal,
      localAddress: relay.hotspotAddress,
      remoteAddress: remote,
    );
  }

  /// Close the peer connection and stop the microphone.
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    onLocalCandidate = null;
    onConnectionState = null;
    _pendingLocalCandidates.clear();
    _pendingRemoteCandidates.clear();

    final track = _micTrack;
    _micTrack = null;
    if (track != null) {
      try {
        track.enabled = false;
      } on Object {
        // The track is already stopped.
      }
      try {
        await track.stop();
      } on Object {
        // The track is already stopped.
      }
    }
    final stream = _localStream;
    _localStream = null;
    if (stream != null) {
      await _stopStream(stream);
    }
    final pc = _pc;
    _pc = null;
    if (pc != null) {
      pc.onIceCandidate = null;
      pc.onConnectionState = null;
      pc.onSelectedCandidatePairChanged = null;
      try {
        await pc.close();
      } on Object {
        // The peer connection is already closed.
      }
      try {
        await pc.dispose();
      } on Object {
        // The peer connection is already disposed.
      }
    }
    _audioSender = null;
    final relay = _relay;
    _relay = null;
    if (relay != null) {
      try {
        await relay.close();
      } on Object {
        // The relay sockets are already closed.
      }
    }
    _audioStarted = false;
    if (Platform.isAndroid) {
      try {
        await AudioRoute.stop();
      } on Object {
        // Audio routing is already released.
      }
    } else if (Platform.isIOS) {
      try {
        await Helper.setSpeakerphoneOn(false);
      } on Object {
        // Audio routing is already released.
      }
    }
  }

  /// Raise the audio bitrate while Share Music is on, and lower it after.
  Future<void> setMusicMode(bool musicMode) async {
    if (_disposed) {
      return;
    }
    await _setAudioBitrate(
      musicMode
          ? AppConfig.musicAudioBitrateBps
          : AppConfig.maxAudioBitrateBps,
    );
  }

  Future<void> _setAudioBitrate(int bitrateBps) async {
    final sender = _audioSender;
    if (sender == null) {
      return;
    }
    try {
      final parameters = sender.parameters;
      final encodings = parameters.encodings;
      if (encodings == null || encodings.isEmpty) {
        return;
      }
      for (final encoding in encodings) {
        encoding.maxBitrate = bitrateBps;
      }
      await sender.setParameters(parameters);
    } on Object {
      // Keep the WebRTC default bitrate if the phone rejects the change.
    }
  }

  void _handleLocalCandidate(RTCIceCandidate candidate) {
    if (_disposed) {
      return;
    }
    final text = candidate.candidate;
    if (text == null || text.isEmpty) {
      return;
    }
    if (kDebugMode) {
      debugPrint('[OV] local candidate: $text');
    }
    final relay = _relay;
    if (relay == null) {
      _deliverLocalCandidate(candidate);
      return;
    }
    unawaited(_relayLocalCandidate(relay, candidate, text));
  }

  /// Rewrite a local candidate for the hotspot relay, then send it.
  Future<void> _relayLocalCandidate(
    HotspotRelay relay,
    RTCIceCandidate candidate,
    String text,
  ) async {
    final String? mapped;
    try {
      mapped = await relay.mapLocalCandidate(text);
    } on Object {
      return;
    }
    if (_disposed || mapped == null) {
      return;
    }
    if (kDebugMode) {
      debugPrint('[OV] local candidate after relay: $mapped');
    }
    _deliverLocalCandidate(
      RTCIceCandidate(mapped, candidate.sdpMid, candidate.sdpMLineIndex),
    );
  }

  void _deliverLocalCandidate(RTCIceCandidate candidate) {
    if (_disposed) {
      return;
    }
    if (!_localDescriptionSent) {
      _pendingLocalCandidates.add(candidate);
      return;
    }
    onLocalCandidate?.call(candidate);
  }

  Future<void> _flushRemoteCandidates() async {
    final pending = List<RTCIceCandidate>.from(_pendingRemoteCandidates);
    _pendingRemoteCandidates.clear();
    for (final candidate in pending) {
      if (_disposed) {
        return;
      }
      await _addCandidate(candidate);
    }
  }

  Future<void> _addCandidate(RTCIceCandidate candidate) async {
    try {
      await _pc?.addCandidate(candidate);
    } on Object {
      // A bad or late candidate does not end the call.
    }
  }

  Future<void> _stopStream(MediaStream stream) async {
    for (final track in stream.getTracks()) {
      try {
        await track.stop();
      } on Object {
        // The track is already stopped.
      }
    }
    try {
      await stream.dispose();
    } on Object {
      // The stream is already disposed.
    }
  }

  RTCPeerConnection _requirePeerConnection() {
    final pc = _pc;
    if (pc == null || _disposed) {
      throw StateError('Peer connection is not ready.');
    }
    return pc;
  }
}
