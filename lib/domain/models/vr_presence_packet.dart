import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;
import 'package:vrlizate_avatar/vrlizate_avatar.dart' show VrAvatarAppearance;

import 'vr_presence_peer.dart';

/// Packet types for live multi-user spatial presence (`vrlz_presence_v1`).
enum VrPresencePacketType { pose, leave, greet }

/// Compact, strictly validated wire packet for sharing a participant's live
/// room location and public avatar appearance over LAN UDP or any custom
/// cloud transport.
///
/// Only public fields are serialized (`displayName`, `spaceId`, `zoneName`,
/// spatial coordinates, and public [VrAvatarAppearance]). Private preferences,
/// auth tokens, and account metadata never cross the wire.
@immutable
class VrPresencePacket {
  VrPresencePacket({
    required this.type,
    required this.peerId,
    required this.displayName,
    required this.spaceId,
    required this.spaceLabel,
    required this.zoneName,
    required this.x,
    this.y = 0.0,
    required this.z,
    this.yaw = 0.0,
    this.vx = 0.0,
    this.vz = 0.0,
    required this.sequence,
    required this.timestampMs,
    VrAvatarAppearance? appearance,
    this.targetPeerId,
  }) : appearance = appearance ?? VrAvatarAppearance();

  static const int protocolVersion = 1;
  static const int maxWireBytes = 1536;
  static const double maxCoordAbs = 500.0;
  static const double maxSpeedAbs = 12.0;

  final VrPresencePacketType type;
  final String peerId;
  final String displayName;
  final String spaceId;
  final String spaceLabel;
  final String zoneName;
  final double x;
  final double y;
  final double z;
  final double yaw;
  final double vx;
  final double vz;
  final int sequence;
  final int timestampMs;
  final VrAvatarAppearance appearance;
  final String? targetPeerId;

  Map<String, Object?> toJson() => <String, Object?>{
    'v': protocolVersion,
    't': type.name,
    'id': sanitizeId(peerId),
    'n': sanitizeLabel(displayName, maxLen: 24, fallback: 'Explorador'),
    'e': sanitizeId(spaceId, fallback: 'home_plaza'),
    'el': sanitizeLabel(spaceLabel, maxLen: 40, fallback: 'Plaza Central'),
    'z': sanitizeLabel(zoneName, maxLen: 40, fallback: 'Lobby'),
    'p': <double>[
      _clampFinite(x, maxCoordAbs),
      _clampFinite(y, 80.0),
      _clampFinite(z, maxCoordAbs),
    ],
    'yw': _clampFinite(yaw, 100.0),
    'vl': <double>[
      _clampFinite(vx, maxSpeedAbs),
      _clampFinite(vz, maxSpeedAbs),
    ],
    'seq': sequence < 0 ? 0 : sequence,
    'ts': timestampMs,
    'av': appearance.toJson(),
    if (targetPeerId != null && targetPeerId!.isNotEmpty)
      'to': sanitizeId(targetPeerId!),
  };

  Uint8List encodeBytes() =>
      Uint8List.fromList(utf8.encode(jsonEncode(toJson())));

  VrPresencePeer toPeer({String transportLabel = 'Wi-Fi local'}) =>
      VrPresencePeer(
        peerId: peerId,
        displayName: displayName,
        spaceId: spaceId,
        spaceLabel: spaceLabel,
        zoneName: zoneName,
        x: x,
        y: y,
        z: z,
        yaw: yaw,
        vx: vx,
        vz: vz,
        appearance: appearance,
        updatedAtMs: timestampMs,
        transportLabel: transportLabel,
      );

  static VrPresencePacket? tryDecodeBytes(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > maxWireBytes) return null;
    try {
      final decoded = jsonDecode(utf8.decode(bytes, allowMalformed: false));
      if (decoded is! Map) return null;
      return tryFromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  static VrPresencePacket? tryFromJson(Map<String, dynamic> map) {
    final version = map['v'];
    if (version is! num || version.toInt() != protocolVersion) return null;

    final type = switch (map['t']) {
      'pose' => VrPresencePacketType.pose,
      'leave' => VrPresencePacketType.leave,
      'greet' => VrPresencePacketType.greet,
      _ => null,
    };
    if (type == null) return null;

    final rawPeerId = map['id'];
    if (rawPeerId is! String) return null;
    final peerId = sanitizeId(rawPeerId);
    if (peerId.isEmpty) return null;

    final rawPos = map['p'];
    if (rawPos is! List || rawPos.length < 3) return null;
    final x = _readFinite(rawPos[0], maxCoordAbs);
    final y = _readFinite(rawPos[1], 80.0);
    final z = _readFinite(rawPos[2], maxCoordAbs);
    if (x == null || y == null || z == null) return null;

    final yaw = _readFinite(map['yw'], 100.0) ?? 0.0;
    final rawVel = map['vl'];
    double vx = 0.0;
    double vz = 0.0;
    if (rawVel is List && rawVel.length >= 2) {
      vx = _readFinite(rawVel[0], maxSpeedAbs) ?? 0.0;
      vz = _readFinite(rawVel[1], maxSpeedAbs) ?? 0.0;
    }

    final rawSeq = map['seq'];
    final seq = rawSeq is num ? rawSeq.toInt() : 0;
    if (seq < 0) return null;

    final rawTs = map['ts'];
    final ts = rawTs is num
        ? rawTs.toInt()
        : DateTime.now().millisecondsSinceEpoch;

    VrAvatarAppearance appearance = VrAvatarAppearance();
    final rawAv = map['av'];
    if (rawAv is Map) {
      try {
        appearance = VrAvatarAppearance.fromJson(
          Map<String, dynamic>.from(rawAv),
        );
      } catch (_) {
        appearance = VrAvatarAppearance();
      }
    }

    final rawTo = map['to'];
    final targetPeerId = rawTo is String && rawTo.trim().isNotEmpty
        ? sanitizeId(rawTo)
        : null;

    return VrPresencePacket(
      type: type,
      peerId: peerId,
      displayName: sanitizeLabel(
        map['n']?.toString(),
        maxLen: 24,
        fallback: 'Explorador',
      ),
      spaceId: sanitizeId(map['e']?.toString(), fallback: 'home_plaza'),
      spaceLabel: sanitizeLabel(
        map['el']?.toString(),
        maxLen: 40,
        fallback: 'Plaza Central',
      ),
      zoneName: sanitizeLabel(
        map['z']?.toString(),
        maxLen: 40,
        fallback: 'Lobby',
      ),
      x: x,
      y: y,
      z: z,
      yaw: yaw,
      vx: vx,
      vz: vz,
      sequence: seq,
      timestampMs: ts,
      appearance: appearance,
      targetPeerId: targetPeerId,
    );
  }

  static String sanitizeId(String? raw, {String fallback = ''}) {
    if (raw == null) return fallback;
    final cleaned = raw.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '');
    if (cleaned.isEmpty) return fallback;
    return cleaned.length > 48 ? cleaned.substring(0, 48) : cleaned;
  }

  static String sanitizeLabel(
    String? raw, {
    required int maxLen,
    required String fallback,
  }) {
    if (raw == null) return fallback;
    final cleaned = raw
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return fallback;
    return cleaned.length > maxLen ? cleaned.substring(0, maxLen) : cleaned;
  }

  static double _clampFinite(double v, double limit) {
    if (!v.isFinite) return 0.0;
    return v.clamp(-limit, limit);
  }

  static double? _readFinite(Object? raw, double limit) {
    if (raw is! num) return null;
    final d = raw.toDouble();
    if (!d.isFinite) return null;
    return d.clamp(-limit, limit);
  }
}
