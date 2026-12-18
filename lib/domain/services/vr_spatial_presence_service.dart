import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:vrlizate_avatar/vrlizate_avatar.dart' show VrAvatarAppearance;
import 'package:vrlizate_commons/vrlizate_commons.dart';

import '../models/vr_presence_packet.dart';
import '../models/vr_presence_peer.dart';
import 'vr_presence_transport.dart';

class _TrackedPeer {
  _TrackedPeer({
    required this.peer,
    required this.lastSequence,
    required this.lastSeenLocalMs,
    required this.isCloud,
  });

  VrPresencePeer peer;
  int lastSequence;
  int lastSeenLocalMs;
  bool isCloud;
}

/// Live multi-user spatial presence orchestrator for the **VRlizate SDK**.
///
/// Combines zero-config LAN Wi-Fi UDP broadcast with an optional pluggable
/// cloud [VrPresenceTransport], filtering peers in the active room, pruning
/// stale peers by TTL, deduplicating out-of-order sequences, and delivering
/// real-time avatar greeting events.
class VrSpatialPresenceService extends ChangeNotifier with VrSintReactiveMixin {
  VrSpatialPresenceService({
    VrPresenceTransport? lanTransport,
    VrPresenceTransport? cloudTransport,
    Duration lanPeerTtl = const Duration(seconds: 8),
    Duration cloudPeerTtl = const Duration(seconds: 35),
    String? initialPeerId,
    String initialDisplayName = 'Explorador VR',
    String initialSpaceId = 'home_plaza',
    String initialSpaceLabel = 'Plaza Central',
    String initialZoneName = 'Lobby',
    VrAvatarAppearance? initialAppearance,
    int Function()? nowMs,
  }) : _lanTransport = lanTransport ?? VrPresenceTransport.createLan(),
       _cloudTransport = cloudTransport,
       _lanPeerTtlMs = lanPeerTtl.inMilliseconds,
       _cloudPeerTtlMs = cloudPeerTtl.inMilliseconds,
       _peerId = VrPresencePacket.sanitizeId(
         initialPeerId,
         fallback: _generatePeerId(),
       ),
       _displayName = initialDisplayName,
       _spaceId = initialSpaceId,
       _spaceLabel = initialSpaceLabel,
       _zoneName = initialZoneName,
       _appearance = initialAppearance ?? VrAvatarAppearance(),
       _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  final VrPresenceTransport _lanTransport;
  final VrPresenceTransport? _cloudTransport;
  final int _lanPeerTtlMs;
  final int _cloudPeerTtlMs;
  final int Function() _nowMs;

  final Map<String, _TrackedPeer> _peers = <String, _TrackedPeer>{};
  final StreamController<VrPresencePacket> _greetings =
      StreamController<VrPresencePacket>.broadcast();

  StreamSubscription<VrPresencePacket>? _lanSub;
  StreamSubscription<VrPresencePacket>? _cloudSub;
  Timer? _pruneTimer;

  String _peerId;
  String _displayName;
  String _spaceId;
  String _spaceLabel;
  String _zoneName;
  VrAvatarAppearance _appearance;
  int _sequence = 0;
  bool _started = false;
  bool _disposed = false;

  String get localPeerId => _peerId;
  String get activeSpaceId => _spaceId;
  bool get isStarted => _started;
  Stream<VrPresencePacket> get greetings => _greetings.stream;

  /// All currently live peers across every space.
  List<VrPresencePeer> get allPeers =>
      _peers.values.map((e) => e.peer).toList(growable: false);

  /// Only peers currently inside [activeSpaceId].
  List<VrPresencePeer> get peersInActiveSpace => _peers.values
      .where((e) => e.peer.spaceId == _spaceId)
      .map((e) => e.peer)
      .toList(growable: false);

  /// Updates the local participant's public identity and avatar appearance.
  void updateIdentity({
    String? peerId,
    String? displayName,
    VrAvatarAppearance? appearance,
  }) {
    if (peerId != null && peerId.trim().isNotEmpty) {
      _peerId = VrPresencePacket.sanitizeId(peerId, fallback: _peerId);
    }
    if (displayName != null && displayName.trim().isNotEmpty) {
      _displayName = displayName.trim();
    }
    if (appearance != null) {
      _appearance = appearance;
    }
    notifyListeners();
  }

  /// Updates the active space/room and zone name for peer filtering.
  void setActiveSpace({
    required String spaceId,
    required String spaceLabel,
    String zoneName = 'Centro',
  }) {
    _spaceId = VrPresencePacket.sanitizeId(spaceId, fallback: 'home_plaza');
    _spaceLabel = spaceLabel;
    _zoneName = zoneName;
    notifyListeners();
  }

  /// Starts LAN (and optional cloud) transports and begins periodic TTL pruning.
  Future<bool> start({
    Duration pruneInterval = const Duration(seconds: 2),
  }) async {
    if (_disposed) return false;
    if (_started) return true;
    _started = true;

    _lanSub = _lanTransport.incoming.listen(
      (pkt) => _handleIncoming(pkt, isCloud: false, transportLabel: _lanTransport.label),
    );
    final lanOk = await _lanTransport.start();

    var cloudOk = false;
    final cloud = _cloudTransport;
    if (cloud != null) {
      _cloudSub = cloud.incoming.listen(
        (pkt) => _handleIncoming(pkt, isCloud: true, transportLabel: cloud.label),
      );
      cloudOk = await cloud.start();
    }

    _pruneTimer = Timer.periodic(pruneInterval, (_) => pruneStalePeers());
    notifyListeners();
    return lanOk || cloudOk;
  }

  /// Broadcasts the local participant's 3D pose to active transports.
  Future<void> publishPose({
    required double x,
    double y = 0.0,
    required double z,
    double yaw = 0.0,
    double vx = 0.0,
    double vz = 0.0,
  }) async {
    if (_disposed || !_started) return;
    final packet = VrPresencePacket(
      type: VrPresencePacketType.pose,
      peerId: _peerId,
      displayName: _displayName,
      spaceId: _spaceId,
      spaceLabel: _spaceLabel,
      zoneName: _zoneName,
      x: x,
      y: y,
      z: z,
      yaw: yaw,
      vx: vx,
      vz: vz,
      sequence: ++_sequence,
      timestampMs: _nowMs(),
      appearance: _appearance,
    );
    await _broadcast(packet);
  }

  /// Sends a greeting emote/ping to [targetPeerId] (or everyone in the room).
  Future<void> sendGreeting({String? targetPeerId}) async {
    if (_disposed || !_started) return;
    final packet = VrPresencePacket(
      type: VrPresencePacketType.greet,
      peerId: _peerId,
      displayName: _displayName,
      spaceId: _spaceId,
      spaceLabel: _spaceLabel,
      zoneName: _zoneName,
      x: 0,
      z: 0,
      sequence: ++_sequence,
      timestampMs: _nowMs(),
      appearance: _appearance,
      targetPeerId: targetPeerId,
    );
    await _broadcast(packet);
  }

  /// Broadcasts an explicit leave notice before shutting down.
  Future<void> publishLeave() async {
    if (_disposed || !_started) return;
    final packet = VrPresencePacket(
      type: VrPresencePacketType.leave,
      peerId: _peerId,
      displayName: _displayName,
      spaceId: _spaceId,
      spaceLabel: _spaceLabel,
      zoneName: _zoneName,
      x: 0,
      z: 0,
      sequence: ++_sequence,
      timestampMs: _nowMs(),
      appearance: _appearance,
    );
    await _broadcast(packet);
  }

  /// Evicts peers whose last heartbeat exceeded their transport TTL.
  int pruneStalePeers() {
    final now = _nowMs();
    final before = _peers.length;
    _peers.removeWhere((_, tracked) {
      final ttl = tracked.isCloud ? _cloudPeerTtlMs : _lanPeerTtlMs;
      return (now - tracked.lastSeenLocalMs) > ttl;
    });
    final removed = before - _peers.length;
    if (removed > 0 && !_disposed) notifyListeners();
    return removed;
  }

  Future<void> _broadcast(VrPresencePacket packet) async {
    if (_lanTransport.isActive) {
      await _lanTransport.send(packet);
    }
    final cloud = _cloudTransport;
    if (cloud != null && cloud.isActive) {
      await cloud.send(packet);
    }
  }

  void _handleIncoming(
    VrPresencePacket packet, {
    required bool isCloud,
    required String transportLabel,
  }) {
    if (_disposed || packet.peerId == _peerId) return;

    if (packet.type == VrPresencePacketType.leave) {
      if (_peers.remove(packet.peerId) != null) {
        notifyListeners();
      }
      return;
    }

    if (packet.type == VrPresencePacketType.greet) {
      if (packet.targetPeerId == null || packet.targetPeerId == _peerId) {
        if (!_greetings.isClosed) _greetings.add(packet);
      }
      return;
    }

    final existing = _peers[packet.peerId];
    if (existing != null &&
        existing.isCloud == isCloud &&
        packet.sequence <= existing.lastSequence &&
        (existing.lastSequence - packet.sequence) < 1000) {
      return;
    }

    _peers[packet.peerId] = _TrackedPeer(
      peer: packet.toPeer(transportLabel: transportLabel),
      lastSequence: packet.sequence,
      lastSeenLocalMs: _nowMs(),
      isCloud: isCloud,
    );
    notifyListeners();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _started = false;
    _pruneTimer?.cancel();
    _pruneTimer = null;
    await _lanSub?.cancel();
    await _cloudSub?.cancel();
    await _lanTransport.dispose();
    await _cloudTransport?.dispose();
    await _greetings.close();
    _peers.clear();
    super.dispose();
  }

  static String _generatePeerId() {
    final rng = math.Random();
    final hex = List<String>.generate(
      8,
      (_) => rng.nextInt(16).toRadixString(16),
    ).join();
    return 'peer_$hex';
  }
}
