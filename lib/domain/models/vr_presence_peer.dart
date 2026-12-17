import 'package:flutter/foundation.dart' show immutable;
import 'package:vrlizate_avatar/vrlizate_avatar.dart' show VrAvatarAppearance;

/// Immutable live snapshot of a remote participant inside a shared VR space.
@immutable
class VrPresencePeer {
  VrPresencePeer({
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
    VrAvatarAppearance? appearance,
    required this.updatedAtMs,
    this.transportLabel = 'Wi-Fi local',
  }) : appearance = appearance ?? VrAvatarAppearance();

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
  final VrAvatarAppearance appearance;
  final int updatedAtMs;
  final String transportLabel;
}
