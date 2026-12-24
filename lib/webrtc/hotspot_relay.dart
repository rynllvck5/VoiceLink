import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/session_info.dart';

/// Helpers that read and change the text of an ICE candidate.
///
/// Candidate text looks like:
/// `candidate:123 1 udp 2122260223 192.168.1.5 49152 typ host ...`
/// The fields after `candidate:` are separated by spaces.
String? candidateProtocol(String candidate) {
  final parts = candidate.split(' ');
  if (parts.length < 6 || !parts[0].startsWith('candidate:')) {
    return null;
  }
  return parts[2].toLowerCase();
}

/// IP address field of a candidate line.
String? candidateAddress(String candidate) {
  final parts = candidate.split(' ');
  if (parts.length < 6 || !parts[0].startsWith('candidate:')) {
    return null;
  }
  return parts[4];
}

/// Port field of a candidate line.
int? candidatePort(String candidate) {
  final parts = candidate.split(' ');
  if (parts.length < 6 || !parts[0].startsWith('candidate:')) {
    return null;
  }
  return int.tryParse(parts[5]);
}

/// Same candidate line with a new IP address and port.
String? rewriteCandidate(String candidate, String address, int port) {
  final parts = candidate.split(' ');
  if (parts.length < 6 || !parts[0].startsWith('candidate:')) {
    return null;
  }
  parts[4] = address;
  parts[5] = port.toString();
  return parts.join(' ');
}

bool isLoopbackIpv4(String address) => address.startsWith('127.');

bool isIpv4(String address) =>
    !address.contains(':') && RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(address);

/// Makes a call work on the phone that shares its Wi-Fi hotspot.
///
/// WebRTC on Android does not gather candidates on the hotspot interface
/// (`ap0`). It gathers only loopback candidates (`127.0.0.1`). This class
/// runs a small UDP relay on that phone:
///
/// - A local loopback candidate is advertised to the other phone with the
///   hotspot IP address and a relay port. Packets from the other phone are
///   forwarded to the loopback candidate of the peer connection.
/// - A remote candidate from the other phone is given to the peer connection
///   as a loopback relay address. Packets from the peer connection are
///   forwarded through the hotspot interface to the other phone.
///
/// The peer connection itself does not change: it still sees only loopback
/// addresses. The other phone does not need this class.
class HotspotRelay {
  HotspotRelay({required this.hotspotAddress});

  /// IPv4 address of the hotspot interface on this phone.
  final String hotspotAddress;

  final Map<int, _LocalRelay> _locals = <int, _LocalRelay>{};
  final Map<String, _RemoteRelay> _remotes = <String, _RemoteRelay>{};
  bool _closed = false;

  /// True after [close] was called.
  bool get isClosed => _closed;

  /// Address of the other phone when exactly one remote relay is open.
  String? get remoteAddress {
    if (_remotes.length != 1) {
      return null;
    }
    return _remotes.values.first.address;
  }

  /// Returns a relay when this phone is in hotspot mode (it has a hotspot
  /// interface with a private IPv4 address and no normal Wi-Fi or Ethernet
  /// interface). Returns null in all other cases, so the normal call code
  /// stays the same.
  static Future<HotspotRelay?> detect() async {
    final List<NetworkInterface> interfaces;
    try {
      interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: true,
      );
    } on Object {
      return null;
    }
    String? hotspot;
    var hasClientNetwork = false;
    for (final interface in interfaces) {
      final name = interface.name.toLowerCase();
      if (_blockedName(name)) {
        continue;
      }
      final isHotspot = _hotspotName(name);
      final isClient = !isHotspot && _clientName(name);
      for (final address in interface.addresses) {
        final value = address.address;
        if (!SessionInfo.isPrivateIpv4(value) || value.startsWith('169.254.')) {
          continue;
        }
        if (isHotspot) {
          hotspot ??= value;
        } else if (isClient) {
          hasClientNetwork = true;
        }
      }
    }
    if (hasClientNetwork || hotspot == null) {
      return null;
    }
    return HotspotRelay(hotspotAddress: hotspot);
  }

  /// Rewrite one local candidate from the peer connection before it is sent
  /// to the other phone. Returns null when the candidate must not be sent.
  Future<String?> mapLocalCandidate(String candidate) async {
    if (_closed) {
      return null;
    }
    final protocol = candidateProtocol(candidate);
    final address = candidateAddress(candidate);
    final port = candidatePort(candidate);
    if (protocol == null || address == null || port == null) {
      return null;
    }
    if (protocol != 'udp') {
      // The relay carries UDP only.
      return null;
    }
    if (!isIpv4(address) || !isLoopbackIpv4(address)) {
      // A non-loopback candidate does not need the relay; this phone should
      // not have one in hotspot mode.
      return null;
    }
    final existing = _locals[port];
    if (existing != null) {
      return rewriteCandidate(candidate, hotspotAddress, existing.socket.port);
    }
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress(hotspotAddress),
        0,
      );
      if (_closed) {
        socket.close();
        return null;
      }
      final relay = _LocalRelay(pcPort: port, socket: socket);
      _locals[port] = relay;
      relay.subscription = socket.listen(
        (event) => _onHotspotEvent(relay, event),
      );
      if (kDebugMode) {
        debugPrint(
          '[OV] hotspot relay local $hotspotAddress:${socket.port} -> '
          '127.0.0.1:$port',
        );
      }
      return rewriteCandidate(candidate, hotspotAddress, socket.port);
    } on Object {
      return null;
    }
  }

  /// Rewrite one remote candidate before it is given to the peer connection.
  /// Returns null when the candidate must not be added.
  Future<String?> mapRemoteCandidate(String candidate) async {
    if (_closed) {
      return null;
    }
    final protocol = candidateProtocol(candidate);
    final address = candidateAddress(candidate);
    final port = candidatePort(candidate);
    if (protocol == null || address == null || port == null) {
      return null;
    }
    if (protocol != 'udp') {
      return null;
    }
    if (!isIpv4(address) || isLoopbackIpv4(address)) {
      return null;
    }
    final key = '$address:$port';
    final existing = _remotes[key];
    if (existing != null) {
      return rewriteCandidate(candidate, '127.0.0.1', existing.socket.port);
    }
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      if (_closed) {
        socket.close();
        return null;
      }
      final relay = _RemoteRelay(
        address: address,
        port: port,
        socket: socket,
      );
      _remotes[key] = relay;
      relay.subscription = socket.listen(
        (event) => _onLoopbackEvent(relay, event),
      );
      if (kDebugMode) {
        debugPrint(
          '[OV] hotspot relay remote 127.0.0.1:${socket.port} -> '
          '$address:$port',
        );
      }
      return rewriteCandidate(candidate, '127.0.0.1', socket.port);
    } on Object {
      return null;
    }
  }

  /// Packets from the other phone arrive on the hotspot relay socket.
  /// Send them to the loopback candidate of the peer connection.
  void _onHotspotEvent(_LocalRelay local, RawSocketEvent event) {
    if (event != RawSocketEvent.read || _closed) {
      return;
    }
    final Datagram? packet = local.socket.receive();
    if (packet == null) {
      return;
    }
    final remote = _remotes['${packet.address.address}:${packet.port}'];
    if (remote == null) {
      return;
    }
    _send(remote.socket, packet.data, InternetAddress.loopbackIPv4, local.pcPort);
  }

  /// Packets from the peer connection arrive on the loopback relay socket.
  /// Send them through the hotspot interface to the other phone.
  void _onLoopbackEvent(_RemoteRelay remote, RawSocketEvent event) {
    if (event != RawSocketEvent.read || _closed) {
      return;
    }
    final Datagram? packet = remote.socket.receive();
    if (packet == null) {
      return;
    }
    final local = _locals[packet.port];
    if (local == null) {
      return;
    }
    _send(local.socket, packet.data, InternetAddress(remote.address), remote.port);
  }

  void _send(
    RawDatagramSocket socket,
    Uint8List data,
    InternetAddress address,
    int port,
  ) {
    try {
      socket.send(data, address, port);
    } on Object {
      // A closed socket or a network change can drop one packet.
    }
  }

  /// Close all relay sockets.
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    for (final local in _locals.values) {
      await local.subscription?.cancel();
      local.socket.close();
    }
    for (final remote in _remotes.values) {
      await remote.subscription?.cancel();
      remote.socket.close();
    }
    _locals.clear();
    _remotes.clear();
  }

  static bool _blockedName(String name) {
    for (final blocked in const <String>[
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
        return true;
      }
    }
    return false;
  }

  static bool _hotspotName(String name) =>
      name.startsWith('ap') ||
      name.startsWith('rndis') ||
      name.contains('softap') ||
      name.contains('hotspot') ||
      name.contains('swlan');

  static bool _clientName(String name) =>
      name.contains('wlan') || name.contains('wifi') || name.startsWith('eth');
}

class _LocalRelay {
  _LocalRelay({required this.pcPort, required this.socket});

  /// Loopback port of the local candidate of the peer connection.
  final int pcPort;

  /// Socket bound to the hotspot interface.
  final RawDatagramSocket socket;

  StreamSubscription<RawSocketEvent>? subscription;
}

class _RemoteRelay {
  _RemoteRelay({
    required this.address,
    required this.port,
    required this.socket,
  });

  /// Real address and port of the remote candidate of the other phone.
  final String address;
  final int port;

  /// Socket bound to loopback that the peer connection sends to.
  final RawDatagramSocket socket;

  StreamSubscription<RawSocketEvent>? subscription;
}
