## 1.0.0

- Extracted live multi-user spatial presence module into the public VRlizate SDK:
  - `VrPresencePacket` & `VrPresencePacketType` strictly validated wire format (`vrlz_presence_v1`, max 1,536 bytes, public `VrAvatarAppearance` only).
  - `VrPresencePeer` immutable remote avatar snapshot.
  - `VrPresenceTransport` pluggable interface with zero-config LAN Wi-Fi UDP broadcast (`VrLanPresenceTransport`) and safe Web stub.
  - `VrSpatialPresenceService` (`ChangeNotifier`) managing active-space filtering, sequence deduplication, peer TTL eviction, and greeting events.
