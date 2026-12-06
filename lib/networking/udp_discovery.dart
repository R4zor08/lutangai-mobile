import 'dart:async';

import 'network_defaults.dart';
import 'udp_discovery_stub.dart'
    if (dart.library.io) 'udp_discovery_io.dart'
    as impl;

class LanDiscoveredRoom {
  const LanDiscoveredRoom({
    required this.roomCode,
    required this.hostName,
    required this.hostAddress,
    required this.wsPort,
    required this.mapId,
    required this.playerCount,
    required this.maxPlayers,
    required this.racing,
    this.wsPath = NetworkDefaults.wsPath,
    this.mode = 'solo',
    this.advertisedIps = const <String>[],
    this.lastSeenAt,
  });

  final String roomCode;
  final String hostName;
  final String hostAddress;
  final int wsPort;
  final String mapId;
  final int playerCount;
  final int maxPlayers;
  final bool racing;
  final String wsPath;
  final String mode;
  final List<String> advertisedIps;
  final DateTime? lastSeenAt;

  String get hostWithPort => '$hostAddress:$wsPort';

  LanDiscoveredRoom copyWith({
    String? roomCode,
    String? hostName,
    String? hostAddress,
    int? wsPort,
    String? mapId,
    int? playerCount,
    int? maxPlayers,
    bool? racing,
    String? wsPath,
    String? mode,
    List<String>? advertisedIps,
    DateTime? lastSeenAt,
  }) {
    return LanDiscoveredRoom(
      roomCode: roomCode ?? this.roomCode,
      hostName: hostName ?? this.hostName,
      hostAddress: hostAddress ?? this.hostAddress,
      wsPort: wsPort ?? this.wsPort,
      mapId: mapId ?? this.mapId,
      playerCount: playerCount ?? this.playerCount,
      maxPlayers: maxPlayers ?? this.maxPlayers,
      racing: racing ?? this.racing,
      wsPath: wsPath ?? this.wsPath,
      mode: mode ?? this.mode,
      advertisedIps: advertisedIps ?? this.advertisedIps,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    );
  }

  Map<String, dynamic> toBeaconJson() => <String, dynamic>{
    'app': 'lutangai',
    'v': NetworkDefaults.protocolVersion,
    'type': 'host-beacon',
    'code': roomCode,
    'hostName': hostName,
    'mapId': mapId,
    'mode': mode,
    'port': wsPort,
    'wsPath': wsPath,
    'players': playerCount,
    'maxPlayers': maxPlayers,
    'racing': racing,
    'ips': advertisedIps.isNotEmpty ? advertisedIps : <String>[hostAddress],
  };
}

abstract class LanUdpDiscoveryHost {
  static bool get isSupported => impl.isUdpDiscoverySupportedImpl();

  bool get isActive;
  int? get boundPort;
  String? get statusMessage;

  void updateRoom(LanDiscoveredRoom room);
  Future<void> close();

  static Future<LanUdpDiscoveryHost> start({
    required LanDiscoveredRoom initialRoom,
    int discoveryPort = NetworkDefaults.defaultDiscoveryPort,
    bool loopbackOnly = false,
  }) => impl.startUdpDiscoveryHostImpl(
    initialRoom: initialRoom,
    discoveryPort: discoveryPort,
    loopbackOnly: loopbackOnly,
  );
}

abstract class LanUdpDiscoveryScanner {
  static bool get isSupported => impl.isUdpDiscoverySupportedImpl();

  bool get isScanning;
  String? get statusMessage;
  Stream<List<LanDiscoveredRoom>> get roomsStream;
  List<LanDiscoveredRoom> get currentRooms;

  Future<void> sendProbe();
  Future<void> close();

  static Future<LanUdpDiscoveryScanner> start({
    int discoveryPort = NetworkDefaults.defaultDiscoveryPort,
    bool loopbackOnly = false,
  }) => impl.startUdpDiscoveryScannerImpl(
    discoveryPort: discoveryPort,
    loopbackOnly: loopbackOnly,
  );
}
