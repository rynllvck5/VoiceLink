import 'dart:async';
import 'dart:io';

import '../config/app_config.dart';
import '../models/session_info.dart';
import 'protocol.dart';

/// Events for a signed-in guest signaling connection.
sealed class SignalingClientEvent {
  const SignalingClientEvent();
}

/// The host sent a signaling message.
class SignalingClientMessage extends SignalingClientEvent {
  const SignalingClientMessage(this.message);

  final SignalMessage message;
}

/// The connection to the host ended.
class SignalingClientClosed extends SignalingClientEvent {
  const SignalingClientClosed(this.reason);

  final String reason;
}

/// Thrown when the guest cannot reach the host or the host refuses it.
class SignalingClientException implements Exception {
  const SignalingClientException(this.code, this.message);

  /// Short code: `unreachable`, `timeout`, `busy`, `invalid_token`,
  /// `version`, `protocol` or another code from the host.
  final String code;

  /// Plain text for the user.
  final String message;

  @override
  String toString() => message;
}

/// Guest-side WebSocket signaling connection to the host phone.
class SignalingClient {
  SignalingClient({
    required this.info,
    required this.localName,
    this.connectTimeout = AppConfig.connectTimeout,
  });

  final SessionInfo info;
  final String localName;
  final Duration connectTimeout;

  final StreamController<SignalingClientEvent> _events =
      StreamController<SignalingClientEvent>.broadcast();
  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  String? _hostName;
  bool _closed = false;

  /// Messages from the host after sign-in, plus the closed event.
  Stream<SignalingClientEvent> get events => _events.stream;

  /// Device name the host sent in `auth_ok`.
  String get hostName => _hostName ?? 'Other phone';

  /// True after the connection ended or [close] was called.
  bool get isClosed => _closed;

  static const String _unreachableMessage =
      'Cannot reach the other phone. Check the Wi-Fi and scan again.';

  /// Connect to the host, send `auth` and wait for `auth_ok`.
  ///
  /// Throws [SignalingClientException] when the host cannot be reached,
  /// does not answer in time, or refuses the sign-in.
  Future<void> connect() async {
    final WebSocket socket;
    try {
      socket = await WebSocket.connect(
        'ws://${info.ip}:${info.port}',
      ).timeout(connectTimeout);
    } on Object {
      throw const SignalingClientException('unreachable', _unreachableMessage);
    }

    _socket = socket;
    final completer = Completer<void>();

    _subscription = socket.listen(
      (dynamic data) {
        if (!completer.isCompleted) {
          if (data is! String) {
            completer.completeError(
              const SignalingClientException(
                'protocol',
                'Unexpected reply from the other phone.',
              ),
            );
            return;
          }
          final SignalMessage message;
          try {
            message = SignalMessage.decode(data);
          } on SignalProtocolException {
            completer.completeError(
              const SignalingClientException(
                'protocol',
                'Unexpected reply from the other phone.',
              ),
            );
            return;
          }
          if (message is AuthOkMessage) {
            _hostName = message.name.trim().isEmpty
                ? 'Other phone'
                : message.name.trim();
            completer.complete();
          } else if (message is ErrorMessage) {
            completer.completeError(
              SignalingClientException(message.code, _friendlyError(message)),
            );
          } else {
            completer.completeError(
              const SignalingClientException(
                'protocol',
                'Unexpected reply from the other phone.',
              ),
            );
          }
          return;
        }
        if (data is! String) {
          return;
        }
        final SignalMessage message;
        try {
          message = SignalMessage.decode(data);
        } on SignalProtocolException {
          return;
        }
        if (message is ErrorMessage) {
          _finish(
            message.message.trim().isEmpty
                ? 'The other phone reported a problem.'
                : message.message,
          );
          return;
        }
        if (message is ByeMessage) {
          _finish('The other phone ended the session.');
          return;
        }
        if (!_events.isClosed) {
          _events.add(SignalingClientMessage(message));
        }
      },
      onDone: () {
        if (!completer.isCompleted) {
          completer.completeError(
            const SignalingClientException('unreachable', _unreachableMessage),
          );
        }
        _finish('The other phone closed the connection.');
      },
      onError: (Object _) {
        if (!completer.isCompleted) {
          completer.completeError(
            const SignalingClientException('unreachable', _unreachableMessage),
          );
        }
        _finish('The connection to the other phone was lost.');
      },
      cancelOnError: true,
    );

    socket.add(
      AuthMessage(
        sessionId: info.sessionId,
        token: info.token,
        name: localName,
      ).encode(),
    );

    try {
      await completer.future.timeout(
        connectTimeout,
        onTimeout: () {
          throw const SignalingClientException(
            'timeout',
            'The other phone did not answer. Scan the QR code again.',
          );
        },
      );
    } on Object {
      _closed = true;
      await _shutdown();
      if (!_events.isClosed) {
        await _events.close();
      }
      rethrow;
    }
  }

  /// Send a signaling message to the host. Returns false when closed.
  bool send(SignalMessage message) {
    final socket = _socket;
    if (socket == null || _closed) {
      return false;
    }
    try {
      socket.add(message.encode());
      return true;
    } on Object {
      return false;
    }
  }

  /// End the session: send `bye` and release the socket.
  Future<void> close({String reason = 'closed'}) async {
    if (_closed) {
      return;
    }
    _closed = true;
    final socket = _socket;
    if (socket != null) {
      try {
        socket.add(ByeMessage(reason: reason).encode());
      } on Object {
        // The socket is already gone.
      }
    }
    await _shutdown();
    if (!_events.isClosed) {
      await _events.close();
    }
  }

  void _finish(String reason) {
    if (_closed) {
      return;
    }
    _closed = true;
    if (!_events.isClosed) {
      _events.add(SignalingClientClosed(reason));
      unawaited(_events.close());
    }
    unawaited(_shutdown());
  }

  Future<void> _shutdown() async {
    try {
      await _subscription?.cancel();
    } on Object {
      // The subscription is already gone.
    }
    try {
      await _socket?.close();
    } on Object {
      // The socket is already gone.
    }
  }

  String _friendlyError(ErrorMessage message) => switch (message.code) {
    'busy' => 'Host is busy. Try again in a moment.',
    'invalid_token' =>
      'Session is no longer valid. Scan a new QR code.',
    'version' =>
      'App version mismatch. Install the same app version on both phones.',
    _ => message.message.trim().isEmpty
        ? 'The other phone refused the connection.'
        : message.message,
  };
}
