import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_config.dart';

/// Result of a Share Music key activation attempt.
enum ActivationStatus {
  activated,
  invalidKey,
  keyUsed,
  offline,
  serverError,
  badTicket,
}

/// Outcome of [ShareMusicActivation.activate].
class ActivationResult {
  const ActivationResult(this.status, {this.activatedAt});

  const ActivationResult.activated(DateTime this.activatedAt)
    : status = ActivationStatus.activated;

  final ActivationStatus status;
  final DateTime? activatedAt;

  bool get isActivated => status == ActivationStatus.activated;
}

/// Checks Share Music tickets (Ed25519-signed by the key server).
///
/// The ticket is `base64url(payload) + "." + base64url(signature)`.
/// The public key is safe to keep in the app: it can only verify, not sign.
abstract final class ShareMusicTicket {
  static Future<Map<String, dynamic>?> verify({
    required String ticket,
    required String deviceId,
    required String publicKeyBase64,
  }) async {
    final parts = ticket.split('.');
    if (parts.length != 2) {
      return null;
    }
    try {
      final payloadBytes = base64Url.decode(base64Url.normalize(parts[0]));
      final signatureBytes = base64Url.decode(base64Url.normalize(parts[1]));
      final publicKeyBytes = base64.decode(publicKeyBase64);
      if (publicKeyBytes.length != 32) {
        return null;
      }
      final ok = await Ed25519().verify(
        payloadBytes,
        signature: Signature(
          signatureBytes,
          publicKey: SimplePublicKey(publicKeyBytes, type: KeyPairType.ed25519),
        ),
      );
      if (!ok) {
        return null;
      }
      final decoded = jsonDecode(utf8.decode(payloadBytes));
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      if (decoded['v'] != 1 || decoded['deviceId'] != deviceId) {
        return null;
      }
      return decoded;
    } on Object {
      return null;
    }
  }
}

class _SavedActivation {
  const _SavedActivation(this.activatedAt);

  final DateTime? activatedAt;
}

/// Activates Share Music with a key, then keeps working offline.
///
/// The key is checked online once (Cloudflare Worker). The Worker returns a
/// signed ticket tied to this phone's random ID. The ticket is saved in safe
/// storage and checked on the phone from then on, with no internet.
class ShareMusicActivation {
  ShareMusicActivation({
    FlutterSecureStorage? storage,
    this.baseUrl = AppConfig.shareMusicActivateUrl,
    this.publicKey = AppConfig.shareMusicPublicKey,
    HttpClient Function()? clientFactory,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _clientFactory = clientFactory ?? HttpClient.new;

  static const Duration _timeout = Duration(seconds: 10);

  static const String _keyDeviceId = 'share_music_device_id';
  static const String _keyTicket = 'share_music_ticket';
  static const String _keyActivatedAt = 'share_music_activated_at';

  final FlutterSecureStorage _storage;
  final String baseUrl;
  final String publicKey;
  final HttpClient Function() _clientFactory;

  /// Uppercase letters and digits only, so `vl-early-abcd...` also works.
  static String normalizeKey(String raw) {
    return raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  }

  /// True when this phone has a valid, signed activation ticket.
  Future<bool> isActivated() async {
    return await _readValid() != null;
  }

  /// When this phone was activated, or null if it is not activated.
  Future<DateTime?> activatedAt() async {
    final saved = await _readValid();
    return saved?.activatedAt;
  }

  /// Asks the key server to activate [rawKey] for this phone.
  ///
  /// Needs internet. On success, the ticket is saved and later checks work
  /// offline.
  Future<ActivationResult> activate(String rawKey) async {
    final key = normalizeKey(rawKey);
    if (key.length < 12) {
      return const ActivationResult(ActivationStatus.invalidKey);
    }

    final String deviceId;
    try {
      deviceId = await _deviceId();
    } on Object {
      return const ActivationResult(ActivationStatus.serverError);
    }

    final http = _clientFactory()..connectionTimeout = _timeout;
    try {
      final request = await http.postUrl(Uri.parse(baseUrl)).timeout(_timeout);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'key': key, 'deviceId': deviceId}));
      final response = await request.close().timeout(_timeout);
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_timeout);

      Map<String, dynamic>? data;
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          data = decoded;
        }
      } on FormatException {
        data = null;
      }

      if (response.statusCode == HttpStatus.ok && data?['ok'] == true) {
        final ticket = data?['ticket'];
        if (ticket is! String) {
          return const ActivationResult(ActivationStatus.badTicket);
        }
        final payload = await ShareMusicTicket.verify(
          ticket: ticket,
          deviceId: deviceId,
          publicKeyBase64: publicKey,
        );
        if (payload == null) {
          return const ActivationResult(ActivationStatus.badTicket);
        }
        final at =
            DateTime.tryParse('${data?['activatedAt'] ?? ''}') ??
            DateTime.now().toUtc();
        await _storage.write(key: _keyTicket, value: ticket);
        await _storage.write(key: _keyActivatedAt, value: at.toIso8601String());
        return ActivationResult.activated(at);
      }

      final code = data?['code'];
      if (response.statusCode == HttpStatus.notFound || code == 'invalid_key') {
        return const ActivationResult(ActivationStatus.invalidKey);
      }
      if (response.statusCode == HttpStatus.conflict ||
          code == 'key_used' ||
          code == 'key_revoked') {
        return const ActivationResult(ActivationStatus.keyUsed);
      }
      return const ActivationResult(ActivationStatus.serverError);
    } on Object {
      // No internet, timeout, or the server could not be reached.
      return const ActivationResult(ActivationStatus.offline);
    } finally {
      http.close(force: true);
    }
  }

  /// Removes the saved ticket and phone ID (used for testing or a fresh start).
  Future<void> clear() async {
    await _storage.delete(key: _keyTicket);
    await _storage.delete(key: _keyDeviceId);
    await _storage.delete(key: _keyActivatedAt);
  }

  Future<_SavedActivation?> _readValid() async {
    try {
      final deviceId = await _storage.read(key: _keyDeviceId);
      final ticket = await _storage.read(key: _keyTicket);
      if (deviceId == null || ticket == null) {
        return null;
      }
      final payload = await ShareMusicTicket.verify(
        ticket: ticket,
        deviceId: deviceId,
        publicKeyBase64: publicKey,
      );
      if (payload == null) {
        await _storage.delete(key: _keyTicket);
        return null;
      }
      final savedAt = await _storage.read(key: _keyActivatedAt);
      return _SavedActivation(
        savedAt == null ? null : DateTime.tryParse(savedAt),
      );
    } on Object {
      return null;
    }
  }

  /// Short code shown in Settings. It is made from the same phone ID that
  /// the key is tied to, so it stays the same after a reinstall.
  Future<String?> supportCode() async {
    try {
      final id = await _deviceId();
      return id.substring(0, 8).toUpperCase();
    } on Object {
      return null;
    }
  }

  /// A stable ID for this phone. It is made from the Android ID, so the same
  /// phone gets the same ID after a reinstall. The user can then enter the
  /// same key again, and the key server accepts it.
  Future<String> _deviceId() async {
    final existing = await _storage.read(key: _keyDeviceId);
    if (existing != null && existing.length >= 8) {
      return existing;
    }
    String? id;
    try {
      final androidId = await const MethodChannel(
        'com.offlinevoice.app/share_music',
      ).invokeMethod<String>('deviceId');
      if (androidId != null && androidId.trim().isNotEmpty) {
        final hash = await Sha256().hash(
          utf8.encode('voicelink:${androidId.trim()}'),
        );
        id = hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      }
    } on Object {
      id = null;
    }
    if (id == null) {
      final random = Random.secure();
      final bytes = List<int>.generate(16, (_) => random.nextInt(256));
      id = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    }
    await _storage.write(key: _keyDeviceId, value: id);
    return id;
  }
}
