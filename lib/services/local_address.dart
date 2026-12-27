import 'dart:io';

import '../models/session_info.dart';

/// Thrown when no usable local Wi-Fi IPv4 address is found.
class LocalAddressException implements Exception {
  const LocalAddressException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Finds the phone's private IPv4 address on the Wi-Fi or hotspot network.
class LocalAddressService {
  const LocalAddressService();

  /// Returns the best local (private) IPv4 address, or throws
  /// [LocalAddressException] when there is no Wi-Fi / hotspot address.
  Future<String> findLocalIpv4() async {
    final List<NetworkInterface> interfaces;
    try {
      interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: true,
      );
    } on Object {
      throw const LocalAddressException(
        'Could not read the network interfaces.',
      );
    }

    final candidates = <({String address, int score})>[];
    for (final interface in interfaces) {
      final name = interface.name.toLowerCase();
      final priority = _interfacePriority(name);
      if (priority == null) {
        continue;
      }
      for (final address in interface.addresses) {
        final value = address.address;
        if (!SessionInfo.isPrivateIpv4(value)) {
          continue;
        }
        final isLinkLocal = value.startsWith('169.254.');
        candidates.add((
          address: value,
          score: priority * 10 + (isLinkLocal ? 5 : 0),
        ));
      }
    }

    if (candidates.isEmpty) {
      throw const LocalAddressException(
        'No Wi-Fi connection found. Connect to Wi-Fi or a hotspot, then try '
        'again.',
      );
    }
    candidates.sort((a, b) => a.score.compareTo(b.score));
    return candidates.first.address;
  }

  /// Lower number is better. Returns null for interfaces to skip
  /// (mobile data, VPN, Wi-Fi Direct and similar).
  int? _interfacePriority(String name) {
    for (final blocked in const [
      'rmnet',
      'ccmni',
      'tun',
      'ppp',
      'dummy',
      'p2p',
      'clat',
      'seth',
      'v4-',
    ]) {
      if (name.startsWith(blocked)) {
        return null;
      }
    }
    // A phone that shares its hotspot can also be on a Wi-Fi router at the
    // same time. The other phone joins the hotspot, so the hotspot address
    // must come first.
    if (name.startsWith('ap') ||
        name.startsWith('rndis') ||
        name.contains('softap') ||
        name.contains('hotspot') ||
        name.contains('swlan')) {
      return 0;
    }
    if (name.contains('wlan') || name.contains('wifi')) {
      return 1;
    }
    return 2;
  }
}
