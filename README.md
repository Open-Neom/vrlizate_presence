# vrlizate_presence

![Arquitectura de vrlizate_presence](doc/overview.png)

Presencia espacial multijugador en vivo para el **VRlizate SDK** (`v1.0.0`): descubrimiento instantáneo por **Wi-Fi LAN UDP** sin servidores ni cuentas, protocolo binario acotado (`vrlz_presence_v1`), poda automática por TTL, saludos entre avatares e interfaz `VrPresenceTransport` para enchufar cualquier nube propia (Firestore, Supabase o WebSockets).

> Versión actual: **1.0.0**. Consulta [CHANGELOG.md](CHANGELOG.md). Solo transmite datos públicos (`displayName`, sala, coordenadas y `VrAvatarAppearance`); jamás envía tokens ni preferencias privadas.

---

## ¿Qué resuelve y cuándo usarlo?

- **Multijugador instantáneo en la misma red Wi-Fi:** dos o más smartphones en el mismo router se ven como avatares 3D en segundos usando `VrPresenceTransport.createLan()` sin configurar servidores.
- **Nube opcional agnóstica del proveedor:** implementa `VrPresenceTransport` e inyéctalo en `cloudTransport` para sincronizar usuarios remotos con tu backend favorito sin acoplar el SDK a Firebase.
- **Aislamiento automático por sala:** `peersInActiveSpace` devuelve solo los participantes dentro del `spaceId` actual, retirando avatares al cambiar de mundo o vencer el TTL.
- **Seguridad y robustez de red:** `VrPresencePacket` rechaza payloads > 1,536 bytes, descarta secuencias repetidas/viejas y sanitiza textos y coordenadas.

---

## Instalación

```yaml
dependencies:
  vrlizate_presence: ^1.0.0
  vrlizate_avatar: ^1.0.0
```

---

## Ejemplos de implementación

Consulta los 3 escenarios verificables en [example/vrlizate_presence_example.dart](example/vrlizate_presence_example.dart).

### 1. Iniciar presencia LAN Wi-Fi y publicar tu posición 3D

```dart
import 'package:vrlizate_avatar/vrlizate_avatar.dart';
import 'package:vrlizate_presence/vrlizate_presence.dart';

final presence = VrSpatialPresenceService(
  initialDisplayName: 'Sofía VR',
  initialSpaceId: 'gran_plaza',
  initialSpaceLabel: 'Gran Plaza Central',
  initialAppearance: VrAvatarAppearance(species: VrAvatarSpecies.axolotl),
);

await presence.start();
await presence.publishPose(x: 2.5, y: 1.6, z: -6.0, yaw: 0.4);
final visiblePeers = presence.peersInActiveSpace;
```

### 2. Escuchar saludos entre participantes y cambiar de sala

```dart
presence.greetings.listen((greet) {
  print('${greet.displayName} te saludó en ${greet.spaceLabel}');
});

await presence.sendGreeting(targetPeerId: otherPeerId);
presence.setActiveSpace(spaceId: 'cinema_360', spaceLabel: 'Sala 360°');
```

### 3. Conectar tu propio transporte en la nube (`VrPresenceTransport`)

```dart
final presence = VrSpatialPresenceService(
  lanTransport: VrPresenceTransport.createLan(),
  cloudTransport: myWebSocketOrFirestoreTransport,
);
```

---

## API principal

| Clase | Responsabilidad |
| --- | --- |
| `VrSpatialPresenceService` | `ChangeNotifier` que coordina LAN + nube, filtra `peersInActiveSpace`, poda por TTL y emite `greetings`. |
| `VrPresencePacket` & `VrPresencePacketType` | Codec `vrlz_presence_v1` (`pose`, `leave`, `greet`) validado (≤ 1,536 B). |
| `VrPresencePeer` | Snapshot inmutable de un participante remoto listo para `VrPeerAvatarStage`. |
| `VrPresenceTransport` | Contrato pluggable con `VrPresenceTransport.createLan()` (`dart:io` UDP / stub Web). |

---

## Verificación

```sh
flutter pub get
flutter analyze
flutter test
```

## Licencia

Apache License 2.0 — consulta [LICENSE](LICENSE).
