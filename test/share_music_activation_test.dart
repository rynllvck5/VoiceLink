import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_voice/services/share_music_activation.dart';

String _part(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

Future<({String publicKey, String ticket, String deviceId})> _makeTicket({
  String deviceId = 'device-test-1234',
}) async {
  final algorithm = Ed25519();
  final keyPair = await algorithm.newKeyPair();
  final publicKey = await keyPair.extractPublicKey();
  final payload = utf8.encode(
    jsonEncode({
      'v': 1,
      'plan': 'early',
      'deviceId': deviceId,
      'keyId': 'E01',
      'iat': 1798218775,
    }),
  );
  final signature = await algorithm.sign(payload, keyPair: keyPair);
  return (
    publicKey: base64.encode(publicKey.bytes),
    ticket: '${_part(payload)}.${_part(signature.bytes)}',
    deviceId: deviceId,
  );
}

void main() {
  group('ShareMusicActivation.normalizeKey', () {
    test('uppercases letters and removes separators', () {
      expect(
        ShareMusicActivation.normalizeKey('  vl-early-abcd-efgh-jklm '),
        'VLEARLYABCDEFGHJKLM',
      );
    });

    test('keeps digits', () {
      expect(
        ShareMusicActivation.normalizeKey('VL-EARLY-2345-6789-ABCD'),
        'VLEARLY23456789ABCD',
      );
    });
  });

  group('ShareMusicTicket.verify', () {
    test('accepts a signed ticket for the same phone', () async {
      final data = await _makeTicket();
      final payload = await ShareMusicTicket.verify(
        ticket: data.ticket,
        deviceId: data.deviceId,
        publicKeyBase64: data.publicKey,
      );
      expect(payload, isNotNull);
      expect(payload!['plan'], 'early');
      expect(payload['keyId'], 'E01');
      expect(payload['deviceId'], data.deviceId);
    });

    test('rejects a ticket for another phone', () async {
      final data = await _makeTicket();
      final payload = await ShareMusicTicket.verify(
        ticket: data.ticket,
        deviceId: 'other-device-9999',
        publicKeyBase64: data.publicKey,
      );
      expect(payload, isNull);
    });

    test('rejects a changed payload', () async {
      final data = await _makeTicket();
      final parts = data.ticket.split('.');
      final changed = utf8.encode(
        jsonEncode({
          'v': 1,
          'plan': 'early',
          'deviceId': 'other-device-9999',
          'keyId': 'E01',
          'iat': 1798218775,
        }),
      );
      final payload = await ShareMusicTicket.verify(
        ticket: '${_part(changed)}.${parts[1]}',
        deviceId: 'other-device-9999',
        publicKeyBase64: data.publicKey,
      );
      expect(payload, isNull);
    });

    test('rejects a ticket signed by another key', () async {
      final data = await _makeTicket();
      final other = await _makeTicket();
      final payload = await ShareMusicTicket.verify(
        ticket: data.ticket,
        deviceId: data.deviceId,
        publicKeyBase64: other.publicKey,
      );
      expect(payload, isNull);
    });

    test('rejects a malformed ticket', () async {
      final data = await _makeTicket();
      for (final bad in ['', 'abc', 'abc.def', '....']) {
        expect(
          await ShareMusicTicket.verify(
            ticket: bad,
            deviceId: data.deviceId,
            publicKeyBase64: data.publicKey,
          ),
          isNull,
        );
      }
    });
  });
}
