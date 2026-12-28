import 'dart:async';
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

/// Result of checking the saved key with the key server.
enum RevalidationOutcome {
  /// The server confirmed the key for this phone. A new ticket is saved.
  valid,

  /// The key is not valid for this phone any more. Share Music is turned off.
  invalid,

  /// The saved activation was checked less than 7 days ago.
  skipped,

  /// No internet now. The saved activation keeps working. Try again later.
  offline,

  /// The server could not be reached or gave a bad answer. Keep the ticket.
  error,

  /// This phone has no saved activation.
  notActivated,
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
  const _SavedActivation({
    required this.deviceId,
    this.activatedAt,
    this.keyId,
  });

  final String deviceId;
  final DateTime? activatedAt;
  final String? keyId;
}

/// Activates Share Music with a key, then keeps working offline.
///
/// The key is checked online once (Cloudflare Worker). The Worker returns a
/// signed ticket tied to this phone's ID. The ticket is saved in safe
/// storage and checked on the phone from then on, with no internet.
///
/// About every 7 days, when the phone has internet, the app checks the saved
/// key with the Worker again ([revalidateIfDue]). The Worker is the
/// authority: it can confirm the key, or say that the key was reclaimed or
/// given to another phone. Then the local activation is removed.
class ShareMusicActivation {
  ShareMusicActivation({
    FlutterSecureStorage? storage,
    this.baseUrl = AppConfig.shareMusicActivateUrl,
    this.revalidateUrl = AppConfig.shareMusicRevalidateUrl,
    this.publicKey = AppConfig.shareMusicPublicKey,
    HttpClient Function()? clientFactory,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _clientFactory = clientFactory ?? HttpClient.new;

  /// How often the saved key is checked with the key server.
  static const Duration revalidateInterval = Duration(days: 7);

  /// Days without validation before the key server can take the key back.
  static const Duration activeWindow = Duration(days: 30);

  static const Duration _timeout = Duration(seconds: 10);

  static const String _keyDeviceId = 'share_music_device_id';
  static const String _keyTicket = 'share_music_ticket';
  static const String _keyActivatedAt = 'share_music_activated_at';
  static const String _keySavedKey = 'share_music_key';
  static const String _keyValidatedAt = 'share_music_validated_at';
  static const String _keyInvalidated = 'share_music_invalidated';

  static final StreamController<void> _changes =
      StreamController<void>.broadcast();

  /// Tells open screens when the activation changes (activated, revalidated,
  /// or removed by the server).
  static Stream<void> get changes => _changes.stream;

  static void _notifyChanged() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  final FlutterSecureStorage _storage;
  final String baseUrl;
  final String revalidateUrl;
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

  /// The key this phone used, so Settings can show it again.
  Future<String?> savedKey() async {
    try {
      final value = await _storage.read(key: _keySavedKey);
      return (value == null || value.isEmpty) ? null : value;
    } on Object {
      return null;
    }
  }

  /// True when the server said that the saved key is no longer valid.
  Future<bool> wasInvalidatedByServer() async {
    try {
      return await _storage.read(key: _keyInvalidated) == 'true';
    } on Object {
      return false;
    }
  }

  /// True when the activation is old enough for a new check.
  Future<bool> isRevalidationDue() async {
    final saved = await _readValid();
    if (saved == null) {
      return false;
    }
    return _isDue(await _lastValidatedAt(saved));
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
        final now = DateTime.now().toUtc();
        final at =
            DateTime.tryParse('${data?['activatedAt'] ?? ''}') ?? now;
        final validatedAt =
            DateTime.tryParse('${data?['validatedAt'] ?? ''}') ?? now;
        await _storage.write(key: _keyTicket, value: ticket);
        await _storage.write(key: _keyActivatedAt, value: at.toIso8601String());
        await _storage.write(key: _keySavedKey, value: key);
        await _storage.write(
          key: _keyValidatedAt,
          value: validatedAt.toIso8601String(),
        );
        await _storage.write(key: _keyInvalidated, value: 'false');
        _notifyChanged();
        return ActivationResult.activated(at);
      }

      final code = data?['code'];
      if (response.statusCode == HttpStatus.notFound || code == 'invalid_key') {
        return const ActivationResult(ActivationStatus.invalidKey);
      }
      if (response.statusCode == HttpStatus.conflict ||
          code == 'key_used' ||
          code == 'key_revoked' ||
          code == 'key_reclaimed') {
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

  /// Checks the saved key with the server when 7 days have passed.
  ///
  /// Does nothing when the check is not due or the phone is offline.
  Future<RevalidationOutcome> revalidateIfDue() async {
    final saved = await _readValid();
    if (saved == null) {
      return RevalidationOutcome.notActivated;
    }
    final last = await _lastValidatedAt(saved);
    if (!_isDue(last)) {
      return RevalidationOutcome.skipped;
    }
    return _sendRevalidate(saved);
  }

  /// Checks the saved key with the server now, even if a check is not due.
  Future<RevalidationOutcome> revalidate() async {
    final saved = await _readValid();
    if (saved == null) {
      return RevalidationOutcome.notActivated;
    }
    return _sendRevalidate(saved);
  }

  Future<RevalidationOutcome> _sendRevalidate(_SavedActivation saved) async {
    if (!await _hasInternet()) {
      // Offline: keep the saved activation. Try again later.
      return RevalidationOutcome.offline;
    }

    final key = await savedKey();
    final http = _clientFactory()..connectionTimeout = _timeout;
    try {
      final request = await http
          .postUrl(Uri.parse(revalidateUrl))
          .timeout(_timeout);
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'deviceId': saved.deviceId,
          'keyId': ?saved.keyId,
          'key': ?key,
        }),
      );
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
          return RevalidationOutcome.error;
        }
        final payload = await ShareMusicTicket.verify(
          ticket: ticket,
          deviceId: saved.deviceId,
          publicKeyBase64: publicKey,
        );
        if (payload == null) {
          return RevalidationOutcome.error;
        }
        final now = DateTime.now().toUtc();
        final validatedAt =
            DateTime.tryParse('${data?['validatedAt'] ?? ''}') ?? now;
        await _storage.write(key: _keyTicket, value: ticket);
        await _storage.write(
          key: _keyValidatedAt,
          value: validatedAt.toIso8601String(),
        );
        await _storage.write(key: _keyInvalidated, value: 'false');
        _notifyChanged();
        return RevalidationOutcome.valid;
      }

      final code = data?['code'];
      if (response.statusCode == HttpStatus.notFound ||
          response.statusCode == HttpStatus.forbidden ||
          response.statusCode == HttpStatus.conflict ||
          response.statusCode == HttpStatus.gone ||
          code == 'invalid_key' ||
          code == 'key_revoked' ||
          code == 'key_used' ||
          code == 'key_reclaimed') {
        // The key is no longer valid for this phone. Turn Share Music off,
        // but keep the saved key so Settings can show it again.
        await _storage.delete(key: _keyTicket);
        await _storage.delete(key: _keyValidatedAt);
        await _storage.write(key: _keyInvalidated, value: 'true');
        _notifyChanged();
        return RevalidationOutcome.invalid;
      }
      return RevalidationOutcome.error;
    } on Object {
      return RevalidationOutcome.offline;
    } finally {
      http.close(force: true);
    }
  }

  /// Removes the saved ticket, key and phone ID (used for testing).
  Future<void> clear() async {
    await _storage.delete(key: _keyTicket);
    await _storage.delete(key: _keyDeviceId);
    await _storage.delete(key: _keyActivatedAt);
    await _storage.delete(key: _keySavedKey);
    await _storage.delete(key: _keyValidatedAt);
    await _storage.delete(key: _keyInvalidated);
    _notifyChanged();
  }

  bool _isDue(DateTime? lastValidatedAt) {
    if (lastValidatedAt == null) {
      return true;
    }
    return DateTime.now().toUtc().difference(lastValidatedAt) >=
        revalidateInterval;
  }

  Future<DateTime?> _lastValidatedAt(_SavedActivation saved) async {
    final raw = await _storage.read(key: _keyValidatedAt);
    final parsed = raw == null ? null : DateTime.tryParse(raw);
    return parsed ?? saved.activatedAt;
  }

  Future<bool> _hasInternet() async {
    try {
      final host = Uri.parse(revalidateUrl).host;
      final result = await InternetAddress.lookup(
        host,
      ).timeout(const Duration(seconds: 4));
      return result.isNotEmpty;
    } on Object {
      return false;
    }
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
      final keyId = payload['keyId'];
      return _SavedActivation(
        deviceId: deviceId,
        activatedAt: savedAt == null ? null : DateTime.tryParse(savedAt),
        keyId: keyId is String && keyId.isNotEmpty ? keyId : null,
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
