import 'dart:async';
import 'dart:io';

import '../models/vr_presence_packet.dart';
import 'vr_presence_transport.dart';

/// Zero-configuration LAN Wi-Fi UDP broadcast transport (`dart:io`).
///
/// Discovers all peers on the same Wi-Fi subnet without requiring Internet
/// access, servers, or accounts. Supports deterministic `loopbackOnly` mode
/// for automated multi-peer tests.
class VrLanPresenceTransport implements VrPresenceTransport {
  VrLanPresenceTransport({
    this.port = VrPresenceTransport.defaultLanPresencePort,
    this.bindPort,
    this.loopbackOnly = false,
  });

  final int port;
  final int? bindPort;
  final bool loopbackOnly;

  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _sub;
  final StreamController<VrPresencePacket> _incoming =
      StreamController<VrPresencePacket>.broadcast();
  List<InternetAddress> _broadcastTargets = const <InternetAddress>[];
  DateTime _lastTargetRefresh = DateTime.fromMillisecondsSinceEpoch(0);
  bool _active = false;
  bool _disposed = false;

  @override
  String get label => loopbackOnly ? 'Loopback local' : 'Wi-Fi local';

  @override
  bool get isActive => _active;

  @override
  Stream<VrPresencePacket> get incoming => _incoming.stream;

  /// Actual bound local UDP port (useful when binding to ephemeral port `0`).
  int? get boundPort => _socket?.port;

  @override
  Future<bool> start() async {
    if (_disposed) return false;
    if (_active && _socket != null) return true;

    final bindAddress = loopbackOnly
        ? InternetAddress.loopbackIPv4
        : InternetAddress.anyIPv4;
    final localBindPort = bindPort ?? port;

    RawDatagramSocket? sock;
    try {
      sock = await RawDatagramSocket.bind(
        bindAddress,
        localBindPort,
        reuseAddress: true,
        reusePort: !Platform.isWindows && !Platform.isAndroid,
      );
    } catch (_) {
      try {
        sock = await RawDatagramSocket.bind(
          bindAddress,
          localBindPort,
          reuseAddress: true,
        );
      } catch (_) {
        try {
          sock = await RawDatagramSocket.bind(
            bindAddress,
            0,
            reuseAddress: true,
          );
        } catch (_) {
          _active = false;
          return false;
        }
      }
    }

    if (_disposed) {
      sock.close();
      return false;
    }

    try {
      sock.broadcastEnabled = !loopbackOnly;
    } catch (_) {}

    _socket = sock;
    _active = true;
    await _refreshBroadcastTargets(force: true);

    _sub = sock.listen(
      (event) {
        if (event != RawSocketEvent.read || _disposed) return;
        Datagram? dg;
        while ((dg = _socket?.receive()) != null) {
          final packet = VrPresencePacket.tryDecodeBytes(dg!.data);
          if (packet != null && !_incoming.isClosed) {
            _incoming.add(packet);
          }
        }
      },
      onError: (_) {},
      onDone: () {
        _active = false;
      },
      cancelOnError: false,
    );
    return true;
  }

  @override
  Future<void> send(VrPresencePacket packet) async {
    final sock = _socket;
    if (_disposed || !_active || sock == null) return;
    final bytes = packet.encodeBytes();
    if (bytes.length > VrPresencePacket.maxWireBytes) return;

    if (loopbackOnly) {
      try {
        sock.send(
          bytes,
          InternetAddress.loopbackIPv4,
          port == 0 ? sock.port : port,
        );
      } catch (_) {}
      return;
    }

    await _refreshBroadcastTargets();
    for (final target in _broadcastTargets) {
      try {
        sock.send(bytes, target, port);
      } catch (_) {}
    }
  }

  Future<void> _refreshBroadcastTargets({bool force = false}) async {
    final now = DateTime.now();
    if (!force && now.difference(_lastTargetRefresh).inSeconds < 12) return;
    _lastTargetRefresh = now;

    final targets = <String, InternetAddress>{
      '255.255.255.255': InternetAddress('255.255.255.255'),
    };
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          final parts = addr.address.split('.');
          if (parts.length == 4 && parts[0] != '127') {
            final subnet = '${parts[0]}.${parts[1]}.${parts[2]}.255';
            targets.putIfAbsent(subnet, () => InternetAddress(subnet));
          }
        }
      }
    } catch (_) {}
    _broadcastTargets = targets.values.toList(growable: false);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _active = false;
    await _sub?.cancel();
    _sub = null;
    _socket?.close();
    _socket = null;
    await _incoming.close();
  }
}

VrPresenceTransport createLanPresenceTransport({
  int port = VrPresenceTransport.defaultLanPresencePort,
  int? bindPort,
  bool loopbackOnly = false,
}) => VrLanPresenceTransport(
  port: port,
  bindPort: bindPort,
  loopbackOnly: loopbackOnly,
);
