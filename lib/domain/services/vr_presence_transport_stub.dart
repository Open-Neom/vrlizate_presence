import 'dart:async';

import '../models/vr_presence_packet.dart';
import 'vr_presence_transport.dart';

class _StubLanPresenceTransport implements VrPresenceTransport {
  @override
  String get label => 'Web (sin UDP)';

  @override
  bool get isActive => false;

  @override
  Stream<VrPresencePacket> get incoming => const Stream<VrPresencePacket>.empty();

  @override
  Future<bool> start() async => false;

  @override
  Future<void> send(VrPresencePacket packet) async {}

  @override
  Future<void> dispose() async {}
}

VrPresenceTransport createLanPresenceTransport({
  int port = VrPresenceTransport.defaultLanPresencePort,
  int? bindPort,
  bool loopbackOnly = false,
}) => _StubLanPresenceTransport();
