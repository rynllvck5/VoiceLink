import 'dart:convert';
import 'dart:math';

import '../config/app_config.dart';

/// Thrown when a QR code text is not a valid VoiceLink session.
class SessionInfoFormatException implements Exception {
  const SessionInfoFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Session details for one host session.
///
/// The host shows these values in the QR code. The guest reads them from the
/// QR code and uses them to reach the host's local signaling server.
class SessionInfo {
  const SessionInfo({
    required this.ip,
    required this.port,
    required this.sessionId,
    required this.token,
    this.version = AppConfig.protocolVersion,
  });

  final int version;

  /// Local IPv4 address of the host on the Wi-Fi / hotspot network.
  final String ip;

  /// Port of the host's local WebSocket server.
  final int port;

  /// Random 8-character session ID.
  final String sessionId;

  /// Random 128-bit token as 32 lowercase hex characters.
  final String token;

  static const String _idAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static final RegExp _sessionIdPattern = RegExp(r'^[A-Z0-9]{8}$');
  static final RegExp _tokenPattern = RegExp(r'^[0-9a-f]{32}$');

  /// Create a new session with a random session ID and a random 128-bit token.
  factory SessionInfo.generate({
    required String ip,
    required int port,
    Random? random,
  }) {
    final rng = random ?? Random.secure();
    final sessionId = List<String>.generate(
      AppConfig.sessionIdLength,
      (_) => _idAlphabet[rng.nextInt(_idAlphabet.length)],
    ).join();
    final token = List<String>.generate(
      AppConfig.tokenLength,
      (_) => rng.nextInt(16).toRadixString(16),
    ).join();
    return SessionInfo(ip: ip, port: port, sessionId: sessionId, token: token);
  }

  /// Readable address, for example `192.168.43.1:51234`.
  String get address => '$ip:$port';

  /// JSON text for the QR code. About 100 characters.
  String toQrPayload() => jsonEncode({
    'v': version,
    'ip': ip,
    'port': port,
    'sid': sessionId,
    'tok': token,
  });

  /// Parse and validate QR code text. Throws [SessionInfoFormatException].
  static SessionInfo parse(String raw) {
    if (raw.length > 512) {
      throw const SessionInfoFormatException('QR code text is too long.');
    }
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      throw const SessionInfoFormatException('Not a VoiceLink QR code.');
    }
    if (json is! Map<String, dynamic>) {
      throw const SessionInfoFormatException('Not a VoiceLink QR code.');
    }
    final version = json['v'];
    if (version is! int || version != AppConfig.protocolVersion) {
      throw const SessionInfoFormatException('Unsupported QR code version.');
    }
    final ip = json['ip'];
    if (ip is! String || !isPrivateIpv4(ip)) {
      throw const SessionInfoFormatException(
        'The QR code does not contain a local Wi-Fi address.',
      );
    }
    final port = json['port'];
    if (port is! int || port < AppConfig.minPort || port > AppConfig.maxPort) {
      throw const SessionInfoFormatException(
        'The QR code has an invalid port.',
      );
    }
    final sessionId = json['sid'];
    if (sessionId is! String || !isValidSessionId(sessionId)) {
      throw const SessionInfoFormatException(
        'The QR code has an invalid session ID.',
      );
    }
    final token = json['tok'];
    if (token is! String || !isValidToken(token)) {
      throw const SessionInfoFormatException(
        'The QR code has an invalid token.',
      );
    }
    return SessionInfo(
      version: version,
      ip: ip,
      port: port,
      sessionId: sessionId,
      token: token,
    );
  }

  /// Like [parse], but returns null instead of throwing.
  static SessionInfo? tryParse(String raw) {
    try {
      return parse(raw);
    } on SessionInfoFormatException {
      return null;
    }
  }

  static bool isValidSessionId(String value) =>
      _sessionIdPattern.hasMatch(value);

  static bool isValidToken(String value) => _tokenPattern.hasMatch(value);

  /// True for private and link-local IPv4 addresses:
  /// 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 and 169.254.0.0/16.
  /// All other addresses (public, loopback, invalid) return false.
  static bool isPrivateIpv4(String address) {
    final octets = _ipv4Octets(address);
    if (octets == null) {
      return false;
    }
    final first = octets[0];
    final second = octets[1];
    if (first == 10) {
      return true;
    }
    if (first == 172 && second >= 16 && second <= 31) {
      return true;
    }
    if (first == 192 && second == 168) {
      return true;
    }
    if (first == 169 && second == 254) {
      return true;
    }
    return false;
  }

  static List<int>? _ipv4Octets(String address) {
    final parts = address.split('.');
    if (parts.length != 4) {
      return null;
    }
    final octets = <int>[];
    for (final part in parts) {
      if (part.isEmpty || part.length > 3) {
        return null;
      }
      if (part.length > 1 && part.startsWith('0')) {
        return null;
      }
      final value = int.tryParse(part);
      if (value == null || value < 0 || value > 255) {
        return null;
      }
      octets.add(value);
    }
    return octets;
  }
}
