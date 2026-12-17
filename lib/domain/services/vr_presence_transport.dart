import '../models/vr_presence_packet.dart';
import 'vr_presence_transport_stub.dart'
    if (dart.library.io) 'vr_presence_transport_io.dart'
    as impl;

/// Pluggable real-time spatial presence transport interface.
///
/// Built-in zero-config LAN Wi-Fi UDP broadcast is created via
/// [VrPresenceTransport.createLan]; host apps can also supply a custom cloud
/// implementation (e.g. Firestore, Supabase, or WebSockets).
abstract class VrPresenceTransport {
  String get label;
  bool get isActive;
  Stream<VrPresencePacket> get incoming;

  Future<bool> start();
  Future<void> send(VrPresencePacket packet);
  Future<void> dispose();

  /// Creates the platform-native LAN Wi-Fi UDP presence transport (no-op on Web).
  static VrPresenceTransport createLan({
    int port = defaultLanPresencePort,
    int? bindPort,
    bool loopbackOnly = false,
  }) => impl.createLanPresenceTransport(
    port: port,
    bindPort: bindPort,
    loopbackOnly: loopbackOnly,
  );

  static const int defaultLanPresencePort = 47791;
}
