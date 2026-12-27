import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_voice/config/app_config.dart';
import 'package:offline_voice/signaling/protocol.dart';

void main() {
  const token = '0123456789abcdef0123456789abcdef';

  group('SignalMessage encode and decode', () {
    test('auth with name round trip', () {
      const message = AuthMessage(
        sessionId: 'AB12CD34',
        token: token,
        name: 'Ray Phone',
      );
      final decoded = SignalMessage.decode(message.encode());
      expect(decoded, isA<AuthMessage>());
      final auth = decoded as AuthMessage;
      expect(auth.v, AppConfig.protocolVersion);
      expect(auth.sessionId, 'AB12CD34');
      expect(auth.token, token);
      expect(auth.name, 'Ray Phone');
    });

    test('auth without name round trip', () {
      const message = AuthMessage(sessionId: 'AB12CD34', token: token);
      final json = jsonDecode(message.encode()) as Map<String, dynamic>;
      expect(json.containsKey('name'), isFalse);
      final decoded = SignalMessage.decode(message.encode()) as AuthMessage;
      expect(decoded.name, isEmpty);
    });

    test('auth_ok round trip', () {
      const message = AuthOkMessage(name: 'Host Phone');
      final decoded = SignalMessage.decode(message.encode());
      expect(decoded, isA<AuthOkMessage>());
      expect((decoded as AuthOkMessage).name, 'Host Phone');
      expect(decoded.v, AppConfig.protocolVersion);
    });

    test('offer round trip keeps nested sdp type', () {
      const offer = OfferMessage(sdp: 'v=0 test offer');
      final json = jsonDecode(offer.encode()) as Map<String, dynamic>;
      expect(json['type'], 'offer');
      final sdp = json['sdp'] as Map<String, dynamic>;
      expect(sdp['type'], 'offer');
      expect(sdp['sdp'], 'v=0 test offer');
      final decoded = SignalMessage.decode(offer.encode());
      expect(decoded, isA<OfferMessage>());
      expect((decoded as OfferMessage).sdp, 'v=0 test offer');
    });

    test('answer round trip keeps nested sdp type', () {
      const answer = AnswerMessage(sdp: 'v=0 test answer');
      final json = jsonDecode(answer.encode()) as Map<String, dynamic>;
      expect(json['type'], 'answer');
      expect((json['sdp'] as Map<String, dynamic>)['type'], 'answer');
      final decoded = SignalMessage.decode(answer.encode());
      expect(decoded, isA<AnswerMessage>());
      expect((decoded as AnswerMessage).sdp, 'v=0 test answer');
    });

    test('ice round trip with and without optional fields', () {
      const full = IceMessage(
        candidate: 'candidate:1 1 udp 2122260223 192.168.1.5 54321 typ host',
        sdpMid: '0',
        sdpMLineIndex: 0,
      );
      final decodedFull = SignalMessage.decode(full.encode()) as IceMessage;
      expect(decodedFull.candidate, full.candidate);
      expect(decodedFull.sdpMid, '0');
      expect(decodedFull.sdpMLineIndex, 0);

      const bare = IceMessage(candidate: '');
      final decodedBare = SignalMessage.decode(bare.encode()) as IceMessage;
      expect(decodedBare.candidate, isEmpty);
      expect(decodedBare.sdpMid, isNull);
      expect(decodedBare.sdpMLineIndex, isNull);
    });

    test('music round trip', () {
      for (final on in [true, false]) {
        final decoded = SignalMessage.decode(MusicMessage(on: on).encode());
        expect(decoded, isA<MusicMessage>());
        expect((decoded as MusicMessage).on, on);
      }
    });

    test('bye round trip', () {
      const message = ByeMessage(reason: 'user_ended');
      final decoded = SignalMessage.decode(message.encode());
      expect(decoded, isA<ByeMessage>());
      expect((decoded as ByeMessage).reason, 'user_ended');
    });

    test('error round trip', () {
      const message = ErrorMessage(code: 'busy', message: 'Host is busy.');
      final decoded = SignalMessage.decode(message.encode());
      expect(decoded, isA<ErrorMessage>());
      final error = decoded as ErrorMessage;
      expect(error.code, 'busy');
      expect(error.message, 'Host is busy.');
    });
  });

  group('SignalMessage decode rejects bad input', () {
    Matcher throwsProtocol() => throwsA(isA<SignalProtocolException>());

    test('not JSON', () {
      expect(() => SignalMessage.decode('hello'), throwsProtocol());
    });

    test('not a JSON object', () {
      expect(() => SignalMessage.decode('[]'), throwsProtocol());
      expect(() => SignalMessage.decode('"text"'), throwsProtocol());
    });

    test('missing or unknown type', () {
      expect(() => SignalMessage.decode('{"v":1}'), throwsProtocol());
      expect(() => SignalMessage.decode('{"type":5}'), throwsProtocol());
      expect(
        () => SignalMessage.decode('{"type":"unknown"}'),
        throwsProtocol(),
      );
    });

    test('auth with wrong protocol version', () {
      final raw = jsonEncode({
        'type': 'auth',
        'v': 2,
        'sid': 'AB12CD34',
        'tok': token,
      });
      expect(() => SignalMessage.decode(raw), throwsProtocol());
    });

    test('auth with wrong field types', () {
      expect(
        () => SignalMessage.decode(
          '{"type":"auth","v":1,"sid":5,"tok":"$token"}',
        ),
        throwsProtocol(),
      );
      expect(
        () => SignalMessage.decode(
          '{"type":"auth","v":1,"sid":"AB12CD34","tok":5}',
        ),
        throwsProtocol(),
      );
    });

    test('auth name too long', () {
      final raw = jsonEncode({
        'type': 'auth',
        'v': 1,
        'sid': 'AB12CD34',
        'tok': token,
        'name': 'x' * (AppConfig.maxNameLength + 1),
      });
      expect(() => SignalMessage.decode(raw), throwsProtocol());
    });

    test('offer with wrong nested sdp type', () {
      final raw = jsonEncode({
        'type': 'offer',
        'sdp': {'type': 'answer', 'sdp': 'v=0'},
      });
      expect(() => SignalMessage.decode(raw), throwsProtocol());
    });

    test('ice with wrong candidate type', () {
      expect(
        () => SignalMessage.decode('{"type":"ice","candidate":"text"}'),
        throwsProtocol(),
      );
      expect(
        () =>
            SignalMessage.decode('{"type":"ice","candidate":{"candidate":5}}'),
        throwsProtocol(),
      );
    });

    test('control message over 4 KB', () {
      final big = ByeMessage(
        reason: 'x' * (AppConfig.maxControlMessageBytes + 10),
      );
      expect(() => SignalMessage.decode(big.encode()), throwsProtocol());
    });

    test('music with wrong field type', () {
      expect(
        () => SignalMessage.decode('{"type":"music","on":"yes"}'),
        throwsProtocol(),
      );
    });

    test('offer over 64 KB', () {
      final big = OfferMessage(sdp: 'x' * (AppConfig.maxSdpMessageBytes + 10));
      expect(() => SignalMessage.decode(big.encode()), throwsProtocol());
    });

    test('offer just under 64 KB is accepted', () {
      final sdp = 'x' * (AppConfig.maxSdpMessageBytes - 200);
      final decoded = SignalMessage.decode(OfferMessage(sdp: sdp).encode());
      expect((decoded as OfferMessage).sdp.length, sdp.length);
    });
  });
}
