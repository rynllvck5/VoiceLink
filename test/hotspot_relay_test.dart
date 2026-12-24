import 'package:flutter_test/flutter_test.dart';
import 'package:offline_voice/webrtc/hotspot_relay.dart';

const String _udpCandidate =
    'candidate:851104664 1 udp 2122260223 10.148.146.14 59156 typ host '
    'generation 0 ufrag m42f network-id 3 network-cost 10';
const String _loopbackCandidate =
    'candidate:1158449142 1 udp 2122194687 127.0.0.1 49112 typ host '
    'generation 0 ufrag m42f network-id 1';
const String _tcpCandidate =
    'candidate:3148239714 1 tcp 1518149375 127.0.0.1 50607 typ host '
    'tcptype passive generation 0 ufrag m42f network-id 1';

void main() {
  group('candidate text helpers', () {
    test('reads protocol, address and port', () {
      expect(candidateProtocol(_udpCandidate), 'udp');
      expect(candidateProtocol(_tcpCandidate), 'tcp');
      expect(candidateAddress(_udpCandidate), '10.148.146.14');
      expect(candidatePort(_udpCandidate), 59156);
      expect(candidateAddress(_loopbackCandidate), '127.0.0.1');
      expect(candidatePort(_loopbackCandidate), 49112);
    });

    test('returns null for bad text', () {
      expect(candidateProtocol('hello'), isNull);
      expect(candidateAddress('hello'), isNull);
      expect(candidatePort('hello'), isNull);
      expect(candidateAddress('candidate:1 1 udp 2 host'), isNull);
      expect(candidatePort('candidate:1 1 udp 2 127.0.0.1 port'), isNull);
    });

    test('rewrites address and port and keeps the other fields', () {
      final result = rewriteCandidate(_loopbackCandidate, '10.148.146.14', 40002);
      expect(result, isNotNull);
      expect(candidateAddress(result!), '10.148.146.14');
      expect(candidatePort(result), 40002);
      expect(candidateProtocol(result), 'udp');
      expect(result, startsWith('candidate:1158449142 1 udp 2122194687'));
      expect(result, endsWith('typ host generation 0 ufrag m42f network-id 1'));
    });

    test('rewrite returns null for bad text', () {
      expect(rewriteCandidate('hello', '127.0.0.1', 1), isNull);
    });

    test('detects loopback and IPv4 addresses', () {
      expect(isLoopbackIpv4('127.0.0.1'), isTrue);
      expect(isLoopbackIpv4('10.148.146.14'), isFalse);
      expect(isIpv4('192.168.100.5'), isTrue);
      expect(isIpv4('fe80::1'), isFalse);
      expect(isIpv4('example.com'), isFalse);
    });
  });
}
