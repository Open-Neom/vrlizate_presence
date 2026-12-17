/// Live multi-user spatial avatar presence for the **VRlizate SDK**.
///
/// Combines zero-configuration LAN Wi-Fi UDP broadcast with an optional
/// pluggable cloud transport (`VrPresenceTransport`), keeping auth, accounts,
/// and backend storage outside the SDK.
library;

export 'domain/models/vr_presence_packet.dart';
export 'domain/models/vr_presence_peer.dart';
export 'domain/services/vr_presence_transport.dart';
export 'domain/services/vr_spatial_presence_service.dart';
