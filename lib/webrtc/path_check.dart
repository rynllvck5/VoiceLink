import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../models/session_info.dart';

/// Result of the local-path check for the connected WebRTC peers.
class LocalPathResult {
  const LocalPathResult({
    required this.isLocal,
    required this.localAddress,
    required this.remoteAddress,
  });

  /// True when both ends used a private or link-local address.
  final bool isLocal;

  /// Address of this phone, as found in the network statistics.
  final String localAddress;

  /// Address of the other phone, as found in the network statistics.
  final String remoteAddress;
}

/// Checks that WebRTC voice traffic stays on the local network.
abstract final class PathCheck {
  /// Read the selected ICE candidate pair from [reports] and check both
  /// addresses. Returns null when no selected pair or no address is found.
  static LocalPathResult? fromStats(List<StatsReport> reports) {
    String? pairId;
    for (final report in reports) {
      if (report.type != 'transport') {
        continue;
      }
      final id = _text(report.values, 'selectedCandidatePairId');
      if (id != null && id.isNotEmpty) {
        pairId = id;
      }
    }

    Map<dynamic, dynamic>? pair;
    if (pairId != null) {
      for (final report in reports) {
        if (report.type == 'candidate-pair' && report.id == pairId) {
          pair = report.values;
          break;
        }
      }
    }
    pair ??= _findNominatedPair(reports) ?? _findSucceededPair(reports);
    if (pair == null) {
      return null;
    }

    final localId = _text(pair, 'localCandidateId');
    final remoteId = _text(pair, 'remoteCandidateId');
    if (localId == null || remoteId == null) {
      return null;
    }

    final localAddress = _candidateAddress(reports, localId);
    final remoteAddress = _candidateAddress(reports, remoteId);
    if (localAddress == null || remoteAddress == null) {
      return null;
    }

    return LocalPathResult(
      isLocal: isLocalAddress(localAddress) && isLocalAddress(remoteAddress),
      localAddress: localAddress,
      remoteAddress: remoteAddress,
    );
  }

  /// Fallback when statistics are not available: read the addresses from the
  /// candidate texts of the selected pair.
  static LocalPathResult? fromCandidates(
    String? localCandidate,
    String? remoteCandidate,
  ) {
    final localAddress = addressFromCandidate(localCandidate);
    final remoteAddress = addressFromCandidate(remoteCandidate);
    if (localAddress == null || remoteAddress == null) {
      return null;
    }
    return LocalPathResult(
      isLocal: isLocalAddress(localAddress) && isLocalAddress(remoteAddress),
      localAddress: localAddress,
      remoteAddress: remoteAddress,
    );
  }

  /// Address part of a candidate line, for example `192.168.43.5` from
  /// `candidate:1 1 udp 2122260223 192.168.43.5 51234 typ host ...`.
  static String? addressFromCandidate(String? candidate) {
    if (candidate == null) {
      return null;
    }
    final parts = candidate.trim().split(RegExp(r'\s+'));
    if (parts.length < 6 || !parts.first.startsWith('candidate:')) {
      return null;
    }
    final address = _normalize(parts[4]);
    return address.isEmpty ? null : address;
  }

  /// True for private/link-local IPv4 and IPv6 addresses used on a local
  /// network, and for loopback addresses (used by the hotspot relay, which
  /// stays inside the phone). Public addresses return false.
  static bool isLocalAddress(String address) {
    final value = _normalize(address);
    if (value.isEmpty) {
      return false;
    }
    if (value.contains(':')) {
      return _isLocalIpv6(value);
    }
    return SessionInfo.isPrivateIpv4(value) || _isLoopbackIpv4(value);
  }

  static bool _isLoopbackIpv4(String value) {
    final match = RegExp(
      r'^127\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$',
    ).firstMatch(value);
    if (match == null) {
      return false;
    }
    for (var i = 1; i <= 3; i++) {
      final octet = int.tryParse(match.group(i)!);
      if (octet == null || octet > 255) {
        return false;
      }
    }
    return true;
  }

  static bool _isLocalIpv6(String value) {
    final lower = value.toLowerCase();
    if (lower == '::1') {
      return true;
    }
    // IPv4-mapped address, for example ::ffff:192.168.1.5
    final mapped = RegExp(r'^::ffff:(\d+\.\d+\.\d+\.\d+)$').firstMatch(lower);
    if (mapped != null) {
      return SessionInfo.isPrivateIpv4(mapped.group(1)!);
    }
    final first = lower.split(':').first;
    // Link-local fe80::/10
    if (first.startsWith('fe8') ||
        first.startsWith('fe9') ||
        first.startsWith('fea') ||
        first.startsWith('feb')) {
      return true;
    }
    // Unique local fc00::/7
    return first.startsWith('fc') || first.startsWith('fd');
  }

  static String _normalize(String address) {
    var value = address.trim();
    if (value.startsWith('[') && value.endsWith(']')) {
      value = value.substring(1, value.length - 1);
    }
    final zone = value.indexOf('%');
    if (zone >= 0) {
      value = value.substring(0, zone);
    }
    return value;
  }

  static Map<dynamic, dynamic>? _findNominatedPair(List<StatsReport> reports) {
    for (final report in reports) {
      if (report.type != 'candidate-pair') {
        continue;
      }
      final nominated = _flag(report.values, 'nominated');
      final state = _text(report.values, 'state');
      if (nominated && (state == null || state == 'succeeded')) {
        return report.values;
      }
    }
    return null;
  }

  static Map<dynamic, dynamic>? _findSucceededPair(List<StatsReport> reports) {
    for (final report in reports) {
      if (report.type != 'candidate-pair') {
        continue;
      }
      if (_text(report.values, 'state') == 'succeeded') {
        return report.values;
      }
    }
    return null;
  }

  static String? _candidateAddress(
    List<StatsReport> reports,
    String candidateId,
  ) {
    for (final report in reports) {
      if (report.type != 'candidate' || report.id != candidateId) {
        continue;
      }
      final address =
          _text(report.values, 'address') ?? _text(report.values, 'ip');
      if (address == null) {
        return null;
      }
      final value = _normalize(address);
      return value.isEmpty ? null : value;
    }
    return null;
  }

  static String? _text(Map<dynamic, dynamic> values, String key) {
    final value = values[key];
    return value is String ? value : null;
  }

  static bool _flag(Map<dynamic, dynamic> values, String key) {
    final value = values[key];
    return value == true || value == 'true';
  }
}
