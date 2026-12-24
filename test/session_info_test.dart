import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_voice/config/app_config.dart';
import 'package:offline_voice/models/session_info.dart';

void main() {
  const token = '0123456789abcdef0123456789abcdef';

  SessionInfo valid() => const SessionInfo(
    ip: '192.168.43.1',
    port: 51234,
    sessionId: 'AB12CD34',
    token: token,
  );

  group('SessionInfo.generate', () {
    test('makes a valid session ID and a 32-char hex token', () {
      final info = SessionInfo.generate(ip: '192.168.1.20', port: 40000);
      expect(SessionInfo.isValidSessionId(info.sessionId), isTrue);
      expect(info.sessionId.length, AppConfig.sessionIdLength);
      expect(SessionInfo.isValidToken(info.token), isTrue);
      expect(info.token.length, AppConfig.tokenLength);
      expect(info.version, AppConfig.protocolVersion);
      expect(info.ip, '192.168.1.20');
      expect(info.port, 40000);
    });

    test('two generated sessions are different', () {
      final a = SessionInfo.generate(ip: '192.168.1.20', port: 40000);
      final b = SessionInfo.generate(ip: '192.168.1.20', port: 40000);
      expect(a.sessionId, isNot(b.sessionId));
      expect(a.token, isNot(b.token));
    });
  });

  group('QR payload', () {
    test('round trip keeps all fields', () {
      final info = valid();
      final parsed = SessionInfo.parse(info.toQrPayload());
      expect(parsed.version, info.version);
      expect(parsed.ip, info.ip);
      expect(parsed.port, info.port);
      expect(parsed.sessionId, info.sessionId);
      expect(parsed.token, info.token);
      expect(parsed.address, '192.168.43.1:51234');
    });

    test('payload uses the documented field names', () {
      final json = jsonDecode(valid().toQrPayload()) as Map<String, dynamic>;
      expect(json, {
        'v': 1,
        'ip': '192.168.43.1',
        'port': 51234,
        'sid': 'AB12CD34',
        'tok': token,
      });
    });

    test('accepts 10/8, 172.16/12 and link-local addresses', () {
      for (final ip in ['10.1.2.3', '172.20.10.1', '169.254.1.2']) {
        final info = SessionInfo(
          ip: ip,
          port: 51234,
          sessionId: 'AB12CD34',
          token: token,
        );
        expect(SessionInfo.parse(info.toQrPayload()).ip, ip);
      }
    });

    test('rejects bad payloads', () {
      Map<String, Object?> base() =>
          jsonDecode(valid().toQrPayload()) as Map<String, Object?>;
      void expectInvalid(String text) {
        expect(
          () => SessionInfo.parse(text),
          throwsA(isA<SessionInfoFormatException>()),
        );
        expect(SessionInfo.tryParse(text), isNull);
      }

      expectInvalid('not json');
      expectInvalid('[]');
      expectInvalid('{}');
      expectInvalid(jsonEncode({...base(), 'v': 2}));
      expectInvalid(jsonEncode({...base(), 'v': '1'}));
      expectInvalid(jsonEncode({...base(), 'ip': '8.8.8.8'}));
      expectInvalid(jsonEncode({...base(), 'ip': '127.0.0.1'}));
      expectInvalid(jsonEncode({...base(), 'ip': '192.168.1'}));
      expectInvalid(jsonEncode({...base(), 'ip': '192.168.1.999'}));
      expectInvalid(jsonEncode({...base(), 'port': 80}));
      expectInvalid(jsonEncode({...base(), 'port': 70000}));
      expectInvalid(jsonEncode({...base(), 'port': '51234'}));
      expectInvalid(jsonEncode({...base(), 'sid': 'AB12'}));
      expectInvalid(jsonEncode({...base(), 'sid': 'ab12cd34'}));
      expectInvalid(jsonEncode({...base(), 'tok': 'abc'}));
      expectInvalid(
        jsonEncode({...base(), 'tok': 'ghij0123456789abcdef0123456789ab'}),
      );
      expectInvalid(jsonEncode(base()..remove('tok')));
      expectInvalid(jsonEncode(base()..remove('ip')));
      expectInvalid('x' * 600);
    });
  });

  group('isPrivateIpv4', () {
    test('accepts private and link-local addresses', () {
      for (final ip in [
        '10.0.0.1',
        '10.255.255.255',
        '172.16.0.1',
        '172.31.255.255',
        '192.168.0.1',
        '192.168.43.1',
        '169.254.10.20',
      ]) {
        expect(SessionInfo.isPrivateIpv4(ip), isTrue, reason: ip);
      }
    });

    test('rejects public, loopback and invalid addresses', () {
      for (final ip in [
        '8.8.8.8',
        '172.15.0.1',
        '172.32.0.1',
        '192.167.1.1',
        '127.0.0.1',
        '0.0.0.0',
        '192.168.1',
        '192.168.1.256',
        '192.168.1.01',
        'a.b.c.d',
        '',
      ]) {
        expect(SessionInfo.isPrivateIpv4(ip), isFalse, reason: ip);
      }
    });
  });
}
