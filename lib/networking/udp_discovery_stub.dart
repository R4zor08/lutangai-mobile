import 'dart:async';

import 'network_defaults.dart';
import 'udp_discovery.dart';

bool isUdpDiscoverySupportedImpl() => false;

class _StubDiscoveryHost implements LanUdpDiscoveryHost {
  @override
  bool get isActive => false;

  @override
  int? get boundPort => null;

  @override
  String? get statusMessage =>
      'UDP room discovery is unavailable in web browsers. Enter Host IP and port manually.';

  @override
  void updateRoom(LanDiscoveredRoom room) {}

  @override
  Future<void> close() async {}
}

class _StubDiscoveryScanner implements LanUdpDiscoveryScanner {
  final StreamController<List<LanDiscoveredRoom>> _ctrl =
      StreamController<List<LanDiscoveredRoom>>.broadcast();

  @override
  bool get isScanning => false;

  @override
  String? get statusMessage =>
      'Automatic UDP discovery is unavailable in web browsers. Enter Host IP and port manually.';

  @override
  Stream<List<LanDiscoveredRoom>> get roomsStream => _ctrl.stream;

  @override
  List<LanDiscoveredRoom> get currentRooms => const <LanDiscoveredRoom>[];

  @override
  Future<void> sendProbe() async {}

  @override
  Future<void> close() async {
    await _ctrl.close();
  }
}

Future<LanUdpDiscoveryHost> startUdpDiscoveryHostImpl({
  required LanDiscoveredRoom initialRoom,
  int discoveryPort = NetworkDefaults.defaultDiscoveryPort,
  bool loopbackOnly = false,
}) async => _StubDiscoveryHost();

Future<LanUdpDiscoveryScanner> startUdpDiscoveryScannerImpl({
  int discoveryPort = NetworkDefaults.defaultDiscoveryPort,
  bool loopbackOnly = false,
}) async => _StubDiscoveryScanner();
