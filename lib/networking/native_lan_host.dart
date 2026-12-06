import 'dart:async';

import 'lan_network_info.dart';
import 'native_lan_host_stub.dart'
    if (dart.library.io) 'native_lan_host_io.dart'
    as impl;
import 'network_defaults.dart';

class NativeHostStartConfig {
  const NativeHostStartConfig({
    this.port = NetworkDefaults.defaultNativeLanPort,
    this.allowAlternativePort = true,
    this.wsPath = NetworkDefaults.wsPath,
    this.loopbackOnly = false,
    this.idleRoomTimeout = const Duration(minutes: 15),
  });

  final int port;
  final bool allowAlternativePort;
  final String wsPath;
  final bool loopbackOnly;
  final Duration idleRoomTimeout;
}

abstract class NativeHostedRoomHandle {
  String get code;
  String get hostId;

  bool sendToGuest(String guestId, Object data);
  void broadcast(Object data);
  void closeGuest(String guestId);
  void setRacing(bool racing);
  Future<void> closeRoom({String reason});
}

abstract class NativeLanHostServer {
  static bool get isSupported => impl.isNativeLanHostSupported();

  static Future<NativeLanHostServer> start([
    NativeHostStartConfig config = const NativeHostStartConfig(),
  ]) => impl.startNativeLanHostServer(config);

  int get requestedPort;
  int get boundPort;
  bool get usedAlternativePort;
  String get wsPath;
  bool get isRunning;
  List<LanAddressInfo> get localAddresses;
  int get activeClientCount;
  int get activeRoomCount;

  /// Best reachable LAN IPv4 address + bound port (`192.168.x.y:8080`), or `null` if offline.
  String? get primaryJoinAddress;

  Future<List<LanAddressInfo>> refreshAddresses();

  NativeHostedRoomHandle openHostedRoom({
    String? preferredCode,
    required void Function(String peerId, bool reconnected) onPeerOpen,
    required void Function(String peerId, bool transient) onPeerClose,
    required void Function(String peerId, Object? data) onGuestData,
  });

  Future<void> close();
}
