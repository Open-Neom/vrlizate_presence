import 'package:flutter/foundation.dart';
import 'package:vrlizate_avatar/vrlizate_avatar.dart';
import 'package:vrlizate_presence/vrlizate_presence.dart';

/// Escenario 1: Serializar y validar un paquete binario de presencia pública
/// (`VrPresencePacket`), garantizando límites de tamaño y privacidad.
void scenarioWirePacketRoundTrip() {
  final outgoing = VrPresencePacket(
    type: VrPresencePacketType.pose,
    peerId: 'player_mx_01',
    displayName: 'Sofía VR',
    spaceId: 'gran_plaza',
    spaceLabel: 'Gran Plaza Central',
    zoneName: 'Fuente',
    x: 3.5,
    y: 1.6,
    z: -7.2,
    yaw: 0.45,
    sequence: 12,
    timestampMs: DateTime.now().millisecondsSinceEpoch,
    appearance: VrAvatarAppearance(species: VrAvatarSpecies.axolotl),
  );

  final bytes = outgoing.encodeBytes();
  final decoded = VrPresencePacket.tryDecodeBytes(bytes);

  assert(bytes.length <= VrPresencePacket.maxWireBytes);
  assert(decoded != null && decoded.appearance.species == VrAvatarSpecies.axolotl);
  debugPrint(
    '[1] Paquete presencia (${bytes.length} B): '
    '${decoded!.displayName} en "${decoded.spaceLabel}" (${decoded.x}, ${decoded.z})',
  );
}

/// Escenario 2: Configurar `VrSpatialPresenceService` para presencia instantánea
/// en Wi-Fi local (UDP broadcast cero-configuración) filtrada por sala activa.
void scenarioConfigureLanPresenceService() {
  final service = VrSpatialPresenceService(
    initialPeerId: 'visor_living_room',
    initialDisplayName: 'Alex',
    initialSpaceId: 'cinema_360',
    initialSpaceLabel: 'Sala 360°',
    initialAppearance: VrAvatarAppearance(species: VrAvatarSpecies.robot),
  );

  assert(service.activeSpaceId == 'cinema_360');
  assert(service.peersInActiveSpace.isEmpty);
  debugPrint(
    '[2] Servicio LAN listo para "${service.localPeerId}" en sala "${service.activeSpaceId}"',
  );
}

/// Escenario 3: Cambiar dinámicamente de sala para aislar avatares visibles por espacio.
void scenarioSwitchActiveSpace() {
  final service = VrSpatialPresenceService(initialPeerId: 'host_01');
  service.setActiveSpace(
    spaceId: 'arcade_hall',
    spaceLabel: 'Salón Arcade',
    zoneName: 'Gabinetes Retro',
  );

  assert(service.activeSpaceId == 'arcade_hall');
  debugPrint('[3] Sala activa cambiada a "${service.activeSpaceId}"');
}

void main() {
  scenarioWirePacketRoundTrip();
  scenarioConfigureLanPresenceService();
  scenarioSwitchActiveSpace();
}
