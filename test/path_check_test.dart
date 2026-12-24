import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_voice/webrtc/path_check.dart';

StatsReport _report(String id, String type, Map<String, Object?> values) =>
    StatsReport(id, type, 0, values);

void main() {
  group('PathCheck.fromStats', () {
    test('private addresses on the nominated pair are local', () {
      final result = PathCheck.fromStats([
        _report('CP1', 'candidate-pair', {
          'localCandidateId': 'L',
          'remoteCandidateId': 'R',
          'state': 'succeeded',
          'nominated': true,
        }),
        _report('L', 'candidate', {'address': '192.168.43.5'}),
        _report('R', 'candidate', {'address': '192.168.43.9'}),
      ]);

      expect(result, isNotNull);
      expect(result!.isLocal, isTrue);
      expect(result.localAddress, '192.168.43.5');
      expect(result.remoteAddress, '192.168.43.9');
    });

    test('a public address on the remote side is not local', () {
      final result = PathCheck.fromStats([
        _report('CP1', 'candidate-pair', {
          'localCandidateId': 'L',
          'remoteCandidateId': 'R',
          'state': 'succeeded',
          'nominated': true,
        }),
        _report('L', 'candidate', {'address': '192.168.43.5'}),
        _report('R', 'candidate', {'address': '8.8.8.8'}),
      ]);

      expect(result, isNotNull);
      expect(result!.isLocal, isFalse);
    });

    test('uses the pair named by the transport stats', () {
      final result = PathCheck.fromStats([
        _report('T1', 'transport', {'selectedCandidatePairId': 'CP2'}),
        _report('CP1', 'candidate-pair', {
          'localCandidateId': 'OLD_L',
          'remoteCandidateId': 'OLD_R',
          'state': 'succeeded',
          'nominated': true,
        }),
        _report('CP2', 'candidate-pair', {
          'localCandidateId': 'L2',
          'remoteCandidateId': 'R2',
          'state': 'succeeded',
        }),
        _report('OLD_L', 'candidate', {'address': '192.168.1.2'}),
        _report('OLD_R', 'candidate', {'address': '192.168.1.3'}),
        _report('L2', 'candidate', {'address': '10.0.0.5'}),
        _report('R2', 'candidate', {'ip': '10.0.0.6'}),
      ]);

      expect(result, isNotNull);
      expect(result!.isLocal, isTrue);
      expect(result.localAddress, '10.0.0.5');
      expect(result.remoteAddress, '10.0.0.6');
    });

    test('returns null when there is no candidate pair', () {
      final result = PathCheck.fromStats([
        _report('C1', 'codec', {'mimeType': 'audio/opus'}),
      ]);

      expect(result, isNull);
    });

    test('returns null when an address is missing', () {
      final result = PathCheck.fromStats([
        _report('CP1', 'candidate-pair', {
          'localCandidateId': 'L',
          'remoteCandidateId': 'R',
          'state': 'succeeded',
          'nominated': true,
        }),
        _report('L', 'candidate', {'address': '192.168.43.5'}),
      ]);

      expect(result, isNull);
    });
  });

  group('PathCheck.addressFromCandidate', () {
    test('reads the address of an IPv4 candidate', () {
      const line =
          'candidate:1 1 udp 2122260223 192.168.43.5 51234 typ host '
          'generation 0 ufrag abcd network-id 1';
      expect(PathCheck.addressFromCandidate(line), '192.168.43.5');
    });

    test('reads the address of a link-local IPv6 candidate', () {
      const line =
          'candidate:2 1 udp 2122261247 fe80::a1b2:c3d4:e5f6:1234 51235 typ host';
      expect(PathCheck.addressFromCandidate(line), 'fe80::a1b2:c3d4:e5f6:1234');
    });

    test('returns null for a non-candidate line', () {
      expect(PathCheck.addressFromCandidate('not a candidate'), isNull);
      expect(PathCheck.addressFromCandidate(null), isNull);
    });
  });

  group('PathCheck.fromCandidates', () {
    test('private pair is local and public pair is not', () {
      const local =
          'candidate:1 1 udp 2122260223 192.168.43.5 51234 typ host';
      const remoteLocal =
          'candidate:2 1 udp 2122260223 192.168.43.9 51234 typ host';
      const remotePublic =
          'candidate:2 1 udp 2122260223 203.0.113.7 51234 typ host';

      final good = PathCheck.fromCandidates(local, remoteLocal);
      expect(good, isNotNull);
      expect(good!.isLocal, isTrue);

      final bad = PathCheck.fromCandidates(local, remotePublic);
      expect(bad, isNotNull);
      expect(bad!.isLocal, isFalse);
    });
  });

  group('PathCheck.isLocalAddress', () {
    test('accepts private and link-local IPv4 and IPv6 addresses', () {
      for (final address in [
        '10.1.2.3',
        '172.16.0.1',
        '172.31.255.254',
        '192.168.0.1',
        '169.254.10.20',
        'fe80::1',
        'fe80::a1b2:c3d4:e5f6:1234%wlan0',
        'fd12:3456:789a::1',
        '::ffff:192.168.1.9',
        '127.0.0.1',
        '127.1.2.3',
        '::1',
      ]) {
        expect(PathCheck.isLocalAddress(address), isTrue, reason: address);
      }
    });

    test('rejects public, invalid and empty addresses', () {
      for (final address in [
        '8.8.8.8',
        '172.32.0.1',
        '203.0.113.7',
        '2001:db8::1',
        '127.0.0.256',
        '127.0.0',
        '',
        'not-an-ip',
      ]) {
        expect(PathCheck.isLocalAddress(address), isFalse, reason: address);
      }
    });
  });
}
