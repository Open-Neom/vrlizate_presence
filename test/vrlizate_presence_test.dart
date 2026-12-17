import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_avatar/vrlizate_avatar.dart';
import 'package:vrlizate_presence/vrlizate_presence.dart';

class _InMemoryBusTransport implements VrPresenceTransport {
  _InMemoryBusTransport(this._bus);
  final StreamController<VrPresencePacket> _bus;

  @override
  String get label => 'Test Bus';
  bool _active = false;

  @override
  bool get isActive => _active;

  @override
  Stream<VrPresencePacket> get incoming => _bus.stream;

  @override
  Future<bool> start() async {
    _active = true;
    return true;
  }

  @override
  Future<void> send(VrPresencePacket packet) async {
    if (_active && !_bus.isClosed) _bus.add(packet);
  }

  @override
  Future<void> dispose() async {
    _active = false;
  }
}

void main() {
  test('VrPresencePacket encodes, decodes, clamps bounds, and preserves public avatar', () {
    final packet = VrPresencePacket(
      type: VrPresencePacketType.pose,
      peerId: 'alice_01',
      displayName: 'Alice VR',
      spaceId: 'plaza_central',
      spaceLabel: 'Plaza Central',
      zoneName: 'Fuente',
      x: 9999.0, // clamped to 500
      y: 1.6,
      z: -12.5,
      yaw: 1.2,
      sequence: 7,
      timestampMs: 1700000000000,
      appearance: VrAvatarAppearance(species: VrAvatarSpecies.fox),
    );
    final bytes = packet.encodeBytes();
    expect(bytes.length, lessThanOrEqualTo(VrPresencePacket.maxWireBytes));

    final decoded = VrPresencePacket.tryDecodeBytes(bytes);
    expect(decoded, isNotNull);
    expect(decoded!.peerId, 'alice_01');
    expect(decoded.x, 500.0);
    expect(decoded.z, -12.5);
    expect(decoded.appearance.species, VrAvatarSpecies.fox);
  });

  test('VrSpatialPresenceService syncs peers across rooms, filters active space, and prunes TTL', () async {
    final bus = StreamController<VrPresencePacket>.broadcast();
    var now = 1000;

    final alice = VrSpatialPresenceService(
      lanTransport: _InMemoryBusTransport(bus),
      initialPeerId: 'alice',
      initialDisplayName: 'Alice',
      initialSpaceId: 'cinema',
      lanPeerTtl: const Duration(seconds: 5),
      nowMs: () => now,
    );
    final bob = VrSpatialPresenceService(
      lanTransport: _InMemoryBusTransport(bus),
      initialPeerId: 'bob',
      initialDisplayName: 'Bob',
      initialSpaceId: 'cinema',
      lanPeerTtl: const Duration(seconds: 5),
      nowMs: () => now,
    );

    await alice.start();
    await bob.start();

    await bob.publishPose(x: 2.0, z: -4.0, yaw: 0.5);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(alice.peersInActiveSpace.length, 1);
    expect(alice.peersInActiveSpace.single.peerId, 'bob');

    // Moving Alice to another space hides Bob from active space while keeping global list
    alice.setActiveSpace(spaceId: 'arcade', spaceLabel: 'Arcade');
    expect(alice.peersInActiveSpace, isEmpty);
    expect(alice.allPeers.length, 1);

    // Advancing clock beyond TTL prunes stale peer
    now += 6000;
    expect(alice.pruneStalePeers(), 1);
    expect(alice.allPeers, isEmpty);

    await alice.dispose();
    await bob.dispose();
    await bus.close();
  });
}
