import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'lan_network_info.dart';
import 'network_defaults.dart';
import 'protocol.dart';
import 'udp_discovery.dart';

bool isUdpDiscoverySupportedImpl() => true;

class _IoDiscoveryHost implements LanUdpDiscoveryHost {
  RawDatagramSocket? _socket;
  Timer? _timer;
  LanDiscoveredRoom? _room;
  int _discoveryPort = NetworkDefaults.defaultDiscoveryPort;
  List<InternetAddress> _targets = <InternetAddress>[];
  String? _statusMessage;

  @override
  bool get isActive => _socket != null;

  @override
  int? get boundPort => _socket?.port;

  @override
  String? get statusMessage => _statusMessage;

  Future<void> _start({
    required LanDiscoveredRoom initialRoom,
    required int discoveryPort,
    required bool loopbackOnly,
  }) async {
    _room = initialRoom;
    _discoveryPort = discoveryPort;
    try {
      final sock = await RawDatagramSocket.bind(
        loopbackOnly ? InternetAddress.loopbackIPv4 : InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      sock.broadcastEnabled = !loopbackOnly;
      _socket = sock;
      _statusMessage = 'UDP room beacon active on port ${sock.port}.';
      await _refreshTargets(loopbackOnly: loopbackOnly);
      sock.listen(
        (event) {
          if (event != RawSocketEvent.read) return;
          final dg = sock.receive();
          if (dg == null || _room == null) return;
          _handleProbe(sock, dg);
        },
        onError: (_) {},
        cancelOnError: false,
      );
      _broadcastBeacon();
      _timer = Timer.periodic(
        const Duration(milliseconds: 1400),
        (_) => _broadcastBeacon(),
      );
    } on SocketException catch (e) {
      _statusMessage =
          'UDP discovery unavailable (${e.message}); manual IP join still works.';
    } catch (e) {
      _statusMessage =
          'UDP discovery unavailable ($e); manual IP join still works.';
    }
  }

  Future<void> _refreshTargets({required bool loopbackOnly}) async {
    if (loopbackOnly) {
      _targets = <InternetAddress>[InternetAddress.loopbackIPv4];
      return;
    }
    final addrs = await LanNetworkInfo.detectLocalIpv4Addresses();
    final unique = <String>{'255.255.255.255', '127.0.0.1'};
    for (final a in addrs) {
      final b = LanNetworkInfo.directedBroadcastFor(a.address);
      if (b != null) unique.add(b);
    }
    _targets = unique
        .map((ip) => InternetAddress.tryParse(ip))
        .whereType<InternetAddress>()
        .toList(growable: false);
  }

  void _handleProbe(RawDatagramSocket sock, Datagram dg) {
    try {
      final decoded = jsonDecode(utf8.decode(dg.data));
      if (decoded is! Map) return;
      if (decoded['app'] != 'lutangai' || decoded['type'] != 'discover') return;
      final bytes = utf8.encode(jsonEncode(_room!.toBeaconJson()));
      sock.send(bytes, dg.address, dg.port);
    } catch (_) {}
  }

  void _broadcastBeacon() {
    final sock = _socket;
    final room = _room;
    if (sock == null || room == null) return;
    final bytes = utf8.encode(jsonEncode(room.toBeaconJson()));
    for (final target in _targets) {
      try {
        sock.send(bytes, target, _discoveryPort);
      } catch (_) {}
    }
  }

  @override
  void updateRoom(LanDiscoveredRoom room) {
    _room = room;
    _broadcastBeacon();
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    _timer = null;
    _socket?.close();
    _socket = null;
    _room = null;
  }
}

class _IoDiscoveryScanner implements LanUdpDiscoveryScanner {
  final StreamController<List<LanDiscoveredRoom>> _ctrl =
      StreamController<List<LanDiscoveredRoom>>.broadcast();
  final Map<String, LanDiscoveredRoom> _rooms = <String, LanDiscoveredRoom>{};

  RawDatagramSocket? _socket;
  Timer? _probeTimer;
  Timer? _pruneTimer;
  int _targetPort = NetworkDefaults.defaultDiscoveryPort;
  List<InternetAddress> _targets = <InternetAddress>[];
  String? _statusMessage;

  @override
  bool get isScanning => _socket != null;

  @override
  String? get statusMessage => _statusMessage;

  @override
  Stream<List<LanDiscoveredRoom>> get roomsStream => _ctrl.stream;

  @override
  List<LanDiscoveredRoom> get currentRooms {
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    final list = _rooms.values.toList()
      ..sort(
        (a, b) => (b.lastSeenAt ?? epoch).compareTo(a.lastSeenAt ?? epoch),
      );
    return List<LanDiscoveredRoom>.unmodifiable(list);
  }

  Future<void> _start({
    required int discoveryPort,
    required bool loopbackOnly,
  }) async {
    _targetPort = discoveryPort;
    _rooms.clear();

    RawDatagramSocket? sock;
    try {
      sock = await RawDatagramSocket.bind(
        loopbackOnly ? InternetAddress.loopbackIPv4 : InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
    } on SocketException {
      // If a host or second client on the same device holds discoveryPort, bind ephemeral port 0.
      try {
        sock = await RawDatagramSocket.bind(
          loopbackOnly ? InternetAddress.loopbackIPv4 : InternetAddress.anyIPv4,
          0,
          reuseAddress: true,
        );
      } catch (e) {
        _statusMessage =
            'UDP discovery unavailable ($e); enter Host IP manually.';
        return;
      }
    } catch (e) {
      _statusMessage =
          'UDP discovery unavailable ($e); enter Host IP manually.';
      return;
    }

    try {
      sock.broadcastEnabled = !loopbackOnly;
    } catch (_) {}
    _socket = sock;
    _statusMessage = 'Scanning local Wi-Fi / hotspot for rooms…';

    await _refreshTargets(loopbackOnly: loopbackOnly);
    sock.listen(
      (event) {
        if (event != RawSocketEvent.read) return;
        final dg = sock!.receive();
        if (dg != null) _handleBeacon(dg);
      },
      onError: (_) {},
      cancelOnError: false,
    );

    await sendProbe();
    _probeTimer = Timer.periodic(
      const Duration(milliseconds: 1500),
      (_) => sendProbe(),
    );
    _pruneTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _pruneExpired(),
    );
  }

  Future<void> _refreshTargets({required bool loopbackOnly}) async {
    if (loopbackOnly) {
      _targets = <InternetAddress>[InternetAddress.loopbackIPv4];
      return;
    }
    final addrs = await LanNetworkInfo.detectLocalIpv4Addresses();
    final unique = <String>{'255.255.255.255', '127.0.0.1'};
    for (final a in addrs) {
      final b = LanNetworkInfo.directedBroadcastFor(a.address);
      if (b != null) unique.add(b);
    }
    _targets = unique
        .map((ip) => InternetAddress.tryParse(ip))
        .whereType<InternetAddress>()
        .toList(growable: false);
  }

  @override
  Future<void> sendProbe() async {
    final sock = _socket;
    if (sock == null) return;
    if (_targets.isEmpty) await _refreshTargets(loopbackOnly: false);
    final payload = utf8.encode(
      jsonEncode(<String, dynamic>{
        'app': 'lutangai',
        'v': protocolVersion,
        'type': 'discover',
      }),
    );
    for (final target in _targets) {
      try {
        sock.send(payload, target, _targetPort);
      } catch (_) {}
    }
  }

  void _handleBeacon(Datagram dg) {
    try {
      final decoded = jsonDecode(utf8.decode(dg.data));
      if (decoded is! Map) return;
      if (decoded['app'] != 'lutangai' || decoded['type'] != 'host-beacon') {
        return;
      }
      final code = normalizeRoomCode('${decoded['code'] ?? ''}');
      final port = (decoded['port'] as num?)?.toInt();
      if (code.length != 5 || !NetworkDefaults.isValidPort(port)) return;

      final advertisedIps = ((decoded['ips'] as List?) ?? const <dynamic>[])
          .map((e) => e.toString())
          .where(NetworkDefaults.isReachableLanIpv4)
          .toList(growable: false);

      var senderIp = dg.address.address;
      if (!NetworkDefaults.isReachableLanIpv4(senderIp) &&
          advertisedIps.isNotEmpty) {
        senderIp = advertisedIps.first;
      }

      final room = LanDiscoveredRoom(
        roomCode: code,
        hostName: cleanPlayerName('${decoded['hostName'] ?? 'Host'}'),
        hostAddress: senderIp,
        wsPort: port!,
        mapId: '${decoded['mapId'] ?? 'the-crossing'}',
        playerCount: ((decoded['players'] as num?)?.toInt() ?? 1).clamp(1, 8),
        maxPlayers: ((decoded['maxPlayers'] as num?)?.toInt() ?? 8).clamp(2, 8),
        racing: decoded['racing'] == true,
        wsPath: '${decoded['wsPath'] ?? NetworkDefaults.wsPath}',
        mode: '${decoded['mode'] ?? 'solo'}',
        advertisedIps: advertisedIps,
        lastSeenAt: DateTime.now(),
      );
      _rooms['$senderIp:$port:$code'] = room;
      _emit();
    } catch (_) {}
  }

  void _pruneExpired() {
    final cutoff = DateTime.now().subtract(const Duration(seconds: 5));
    var removed = false;
    _rooms.removeWhere((_, r) {
      final expired = r.lastSeenAt?.isBefore(cutoff) ?? true;
      if (expired) removed = true;
      return expired;
    });
    if (removed) _emit();
  }

  void _emit() {
    if (!_ctrl.isClosed) {
      _ctrl.add(currentRooms);
    }
  }

  @override
  Future<void> close() async {
    _probeTimer?.cancel();
    _probeTimer = null;
    _pruneTimer?.cancel();
    _pruneTimer = null;
    _socket?.close();
    _socket = null;
    _rooms.clear();
    if (!_ctrl.isClosed) {
      await _ctrl.close();
    }
  }
}

Future<LanUdpDiscoveryHost> startUdpDiscoveryHostImpl({
  required LanDiscoveredRoom initialRoom,
  int discoveryPort = NetworkDefaults.defaultDiscoveryPort,
  bool loopbackOnly = false,
}) async {
  final host = _IoDiscoveryHost();
  await host._start(
    initialRoom: initialRoom,
    discoveryPort: discoveryPort,
    loopbackOnly: loopbackOnly,
  );
  return host;
}

Future<LanUdpDiscoveryScanner> startUdpDiscoveryScannerImpl({
  int discoveryPort = NetworkDefaults.defaultDiscoveryPort,
  bool loopbackOnly = false,
}) async {
  final scanner = _IoDiscoveryScanner();
  await scanner._start(
    discoveryPort: discoveryPort,
    loopbackOnly: loopbackOnly,
  );
  return scanner;
}
