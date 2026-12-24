import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../config/app_config.dart';
import '../models/session_info.dart';
import 'protocol.dart';

/// Events emitted by [SignalingServer] for the host UI.
sealed class SignalingServerEvent {
  const SignalingServerEvent();
}

/// A guest passed the session ID and token check.
class GuestJoined extends SignalingServerEvent {
  const GuestJoined(this.name);

  /// Device name the guest sent in `auth`.
  final String name;
}

/// The signed-in guest sent a signaling message.
class GuestMessageReceived extends SignalingServerEvent {
  const GuestMessageReceived(this.message);

  final SignalMessage message;
}

/// The signed-in guest left or its connection ended.
class GuestLeft extends SignalingServerEvent {
  const GuestLeft();
}

/// A connection was refused: wrong token, busy, first message not `auth`,
/// bad message or sign-in timeout.
class ConnectionRefused extends SignalingServerEvent {
  const ConnectionRefused(this.code, this.reason);

  final String code;
  final String reason;
}

class _Guest {
  _Guest({required this.socket, required this.subscription});

  final WebSocket socket;
  final StreamSubscription<dynamic> subscription;
}

/// Local WebSocket signaling server that runs on the host phone.
///
/// Rules:
/// - One guest at a time.
/// - The first message must be `auth` within [authTimeout].
/// - The session ID and token must match this session.
/// - The token is discarded when the server closes.
class SignalingServer {
  SignalingServer({
    required this.hostIp,
    required this.localName,
    this.random,
    this.authTimeout = AppConfig.authTimeout,
  });

  final String hostIp;
  final String localName;
  final Random? random;
  final Duration authTimeout;

  HttpServer? _httpServer;
  _Guest? _guest;
  SessionInfo? _session;
  bool _closed = false;
  final StreamController<SignalingServerEvent> _events =
      StreamController<SignalingServerEvent>.broadcast();

  /// The session for the QR code. Null before [start] and after [close].
  SessionInfo? get session => _session;

  /// True while a guest is signed in.
  bool get hasGuest => _guest != null;

  Stream<SignalingServerEvent> get events => _events.stream;

  /// Bind the server on a free port on all IPv4 interfaces.
  /// Returns the session to show in the QR code.
  Future<SessionInfo> start() async {
    final httpServer = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    _httpServer = httpServer;
    final session = SessionInfo.generate(
      ip: hostIp,
      port: httpServer.port,
      random: random,
    );
    _session = session;
    httpServer.listen((request) {
      unawaited(_handleRequest(request));
    });
    return session;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    if (_closed) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
      return;
    }
    final isUpgrade = WebSocketTransformer.isUpgradeRequest(request);
    final path = request.uri.path;
    if (!isUpgrade || (path.isNotEmpty && path != '/')) {
      request.response.statusCode = isUpgrade
          ? HttpStatus.notFound
          : HttpStatus.badRequest;
      await request.response.close();
      return;
    }
    final WebSocket socket;
    try {
      socket = await WebSocketTransformer.upgrade(request);
    } on Object {
      return;
    }
    await _handleSocket(socket);
  }

  Future<void> _handleSocket(WebSocket socket) async {
    if (_closed) {
      await socket.close();
      return;
    }
    if (_guest != null) {
      await _sendErrorAndClose(socket, 'busy', 'Host is busy. Try again in a moment.');
      _emit(const ConnectionRefused('busy', 'Host is busy.'));
      return;
    }

    var authenticated = false;
    StreamSubscription<dynamic>? subscription;
    Timer? authTimer;

    void refuse(String code, String message) {
      if (authenticated) {
        return;
      }
      authenticated = true;
      authTimer?.cancel();
      unawaited(() async {
        await subscription?.cancel();
        await _sendErrorAndClose(socket, code, message);
        _emit(ConnectionRefused(code, message));
      }());
    }

    authTimer = Timer(authTimeout, () {
      refuse('timeout', 'Sign-in timeout.');
    });

    subscription = socket.listen(
      (dynamic data) {
        if (authenticated) {
          _handleGuestFrame(socket, data);
          return;
        }
        if (data is! String) {
          refuse('bad_message', 'Bad message.');
          return;
        }
        final SignalMessage message;
        try {
          message = SignalMessage.decode(data);
        } on SignalProtocolException {
          refuse('bad_message', 'Bad message.');
          return;
        }
        if (message is! AuthMessage) {
          refuse('auth_required', 'Sign-in required.');
          return;
        }
        final session = _session;
        if (session == null || _closed) {
          refuse('invalid_token', 'Session is no longer valid. Scan a new QR code.');
          return;
        }
        if (_guest != null) {
          refuse('busy', 'Host is busy. Try again in a moment.');
          return;
        }
        if (message.v != AppConfig.protocolVersion) {
          refuse('version', 'App version mismatch.');
          return;
        }
        if (!_secureEquals(message.sessionId, session.sessionId) ||
            !_secureEquals(message.token, session.token)) {
          refuse(
            'invalid_token',
            'Session is no longer valid. Scan a new QR code.',
          );
          return;
        }
        authenticated = true;
        authTimer?.cancel();
        _guest = _Guest(socket: socket, subscription: subscription!);
        socket.add(
          AuthOkMessage(v: AppConfig.protocolVersion, name: localName).encode(),
        );
        final guestName = message.name.trim().isEmpty
            ? 'Other phone'
            : message.name.trim();
        _emit(GuestJoined(guestName));
      },
      onDone: () {
        authTimer?.cancel();
        if (authenticated && _guest?.socket == socket) {
          _guest = null;
          _emit(const GuestLeft());
        }
      },
      onError: (Object _) {
        authTimer?.cancel();
        if (authenticated && _guest?.socket == socket) {
          _guest = null;
          _emit(const GuestLeft());
        }
      },
      cancelOnError: true,
    );
  }

  void _handleGuestFrame(WebSocket socket, dynamic data) {
    if (_guest?.socket != socket) {
      return;
    }
    if (data is! String) {
      _dropGuestWithError(socket, 'bad_message', 'Bad message.');
      return;
    }
    final SignalMessage message;
    try {
      message = SignalMessage.decode(data);
    } on SignalProtocolException {
      _dropGuestWithError(socket, 'bad_message', 'Bad message.');
      return;
    }
    if (message is AuthMessage) {
      _dropGuestWithError(socket, 'bad_message', 'Already signed in.');
      return;
    }
    _emit(GuestMessageReceived(message));
    if (message is ByeMessage) {
      unawaited(_dropGuest(sendBye: false));
    }
  }

  void _dropGuestWithError(WebSocket socket, String code, String message) {
    final guest = _guest;
    if (guest == null || guest.socket != socket) {
      return;
    }
    _guest = null;
    unawaited(() async {
      try {
        guest.socket.add(ErrorMessage(code: code, message: message).encode());
      } on Object {
        // The socket is already gone.
      }
      await guest.subscription.cancel();
      try {
        await guest.socket.close();
      } on Object {
        // The socket is already gone.
      }
      _emit(const GuestLeft());
    }());
  }

  Future<void> _dropGuest({required bool sendBye}) async {
    final guest = _guest;
    if (guest == null) {
      return;
    }
    _guest = null;
    if (sendBye) {
      try {
        guest.socket.add(
          const ByeMessage(reason: 'session_ended').encode(),
        );
      } on Object {
        // The socket is already gone.
      }
    }
    await guest.subscription.cancel();
    try {
      await guest.socket.close();
    } on Object {
      // The socket is already gone.
    }
    _emit(const GuestLeft());
  }

  /// Send a signaling message to the signed-in guest.
  /// Returns false when no guest is connected.
  bool send(SignalMessage message) {
    final guest = _guest;
    if (guest == null || _closed) {
      return false;
    }
    try {
      guest.socket.add(message.encode());
      return true;
    } on Object {
      return false;
    }
  }

  /// End the session: tell the guest, close the server and discard the token.
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    final guest = _guest;
    _guest = null;
    if (guest != null) {
      try {
        guest.socket.add(
          const ByeMessage(reason: 'session_ended').encode(),
        );
      } on Object {
        // The socket is already gone.
      }
      await guest.subscription.cancel();
      try {
        await guest.socket.close();
      } on Object {
        // The socket is already gone.
      }
    }
    final httpServer = _httpServer;
    _httpServer = null;
    _session = null;
    await httpServer?.close(force: true);
    await _events.close();
  }

  Future<void> _sendErrorAndClose(
    WebSocket socket,
    String code,
    String message,
  ) async {
    try {
      socket.add(ErrorMessage(code: code, message: message).encode());
    } on Object {
      // The socket is already gone.
    }
    try {
      await socket.close();
    } on Object {
      // The socket is already gone.
    }
  }

  void _emit(SignalingServerEvent event) {
    if (!_events.isClosed) {
      _events.add(event);
    }
  }
}

/// Compare two short strings without stopping at the first difference.
bool _secureEquals(String a, String b) {
  if (a.length != b.length) {
    return false;
  }
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return difference == 0;
}
