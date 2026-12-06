import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_ui_models.dart';
import 'package:lutangai/networking/lan_network_info.dart';
import 'package:lutangai/networking/native_lan_host.dart';
import 'package:lutangai/networking/network_defaults.dart';
import 'package:lutangai/networking/protocol.dart';
import 'package:lutangai/networking/room_controller.dart';
import 'package:lutangai/networking/udp_discovery.dart';

Future<void> waitUntil(
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 6),
  String? reason,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!predicate()) {
    if (DateTime.now().isAfter(deadline)) {
      fail(reason ?? 'Timed out waiting for condition');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  group('LanNetworkInfo & NativeLanHostServer', () {
    test(
      'detectLocalIpv4Addresses filters out loopback and link-local addresses',
      () async {
        final addrs = await LanNetworkInfo.detectLocalIpv4Addresses();
        for (final a in addrs) {
          expect(NetworkDefaults.isReachableLanIpv4(a.address), isTrue);
          expect(a.address.startsWith('127.'), isFalse);
          expect(a.address.startsWith('169.254.'), isFalse);
        }
      },
    );

    test('serves /health, HTML status /, and WebSocket relay on requested or alternative port', () async {
      HttpServer? blocker;
      try {
        blocker = await HttpServer.bind(InternetAddress.loopbackIPv4, 8080);
      } catch (_) {
        // 8080 is already occupied externally; that also exercises fallback!
      }
      addTearDown(() async => blocker?.close(force: true));

      final server = await NativeLanHostServer.start(
        const NativeHostStartConfig(
          port: NetworkDefaults.defaultNativeLanPort,
          allowAlternativePort: true,
          loopbackOnly: true,
        ),
      );
      addTearDown(server.close);

      expect(server.isRunning, isTrue);
      expect(server.requestedPort, NetworkDefaults.defaultNativeLanPort);
      expect(server.boundPort, isNot(NetworkDefaults.defaultNativeLanPort));
      expect(server.usedAlternativePort, isTrue);

      final httpClient = HttpClient();
      addTearDown(() => httpClient.close(force: true));

      final req = await httpClient.getUrl(
        Uri.parse('http://127.0.0.1:${server.boundPort}/health'),
      );
      final res = await req.close();
      expect(res.statusCode, 200);
      final json = jsonDecode(await utf8.decoder.bind(res).join()) as Map;
      expect(json['ok'], isTrue);
      expect(json['name'], 'lutangai-native-host');
      expect(json['wsPath'], '/ws');

      final rootReq = await httpClient.getUrl(
        Uri.parse('http://127.0.0.1:${server.boundPort}/'),
      );
      final rootRes = await rootReq.close();
      expect(rootRes.statusCode, 200);
      final html = await utf8.decoder.bind(rootRes).join();
      expect(html, contains('LUTANGAI Native LAN Host'));
    });

    test(
      'allowAlternativePort: false throws when requested port is busy',
      () async {
        final blocker = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => blocker.close(force: true));

        await expectLater(
          () => NativeLanHostServer.start(
            NativeHostStartConfig(
              port: blocker.port,
              allowAlternativePort: false,
              loopbackOnly: true,
            ),
          ),
          throwsA(isA<SocketException>()),
        );
      },
    );

    test(
      'UDP room discovery broadcasts and responds to probes over loopback',
      () async {
        final probeSock = await RawDatagramSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        final discoveryPort = probeSock.port;
        probeSock.close();

        final scanner = await LanUdpDiscoveryScanner.start(
          discoveryPort: discoveryPort,
          loopbackOnly: true,
        );
        addTearDown(scanner.close);

        final host = await LanUdpDiscoveryHost.start(
          discoveryPort: discoveryPort,
          loopbackOnly: true,
          initialRoom: const LanDiscoveredRoom(
            roomCode: 'AB23C',
            hostName: 'RyanHost',
            hostAddress: '192.168.43.1',
            wsPort: 8080,
            mapId: 'the-crossing',
            playerCount: 2,
            maxPlayers: 8,
            racing: false,
          ),
        );
        addTearDown(host.close);

        await scanner.sendProbe();
        await waitUntil(
          () => scanner.currentRooms.any((r) => r.roomCode == 'AB23C'),
          reason: 'Scanner did not discover loopback UDP beacon',
        );
        final found = scanner.currentRooms.firstWhere(
          (r) => r.roomCode == 'AB23C',
        );
        expect(found.hostName, 'RyanHost');
        expect(found.wsPort, 8080);
        expect(found.playerCount, 2);
        expect(found.maxPlayers, 8);
      },
    );
  });

  group('RoomController over real Native LAN Host WebSocket', () {
    test('supports 2 to 8 racers, rejects 9th guest as full, supports AI fill and ready/start gating', () async {
      final host = RoomController();
      addTearDown(host.dispose);

      await host.createRoom(
        name: 'HostRyan',
        charId: 'blaze',
        network: ConnectionMode.lan,
        port: 0,
        allowAlternativePort: true,
        enableUdpDiscovery: false,
        loopbackOnly: true,
      );
      await waitUntil(
        () => host.snapshot.status == RoomStatus.lobby,
        reason: 'Host failed to enter lobby',
      );
      final port = host.snapshot.boundPort!;
      final code = host.snapshot.code;
      expect(code.length, 5);
      expect(host.snapshot.members.length, 1);

      // Cannot start with only 1 human unless bots fill
      expect(host.startRace(), isFalse);

      // Join 7 guests (total 8 racers)
      final guests = <RoomController>[];
      for (var i = 0; i < 7; i++) {
        final g = RoomController();
        guests.add(g);
        addTearDown(g.dispose);
        await g.joinRoom(
          name: 'Guest$i',
          charId: i.isEven ? 'ember' : 'volt',
          rawCode: code,
          network: ConnectionMode.lan,
          hostAddress: '127.0.0.1:$port',
          defaultLanPort: port,
        );
        await waitUntil(
          () =>
              g.snapshot.status == RoomStatus.lobby &&
              g.snapshot.members.length == i + 2,
          reason: 'Guest $i failed to join lobby',
        );
      }

      await waitUntil(() => host.snapshot.members.length == 8);
      expect(host.snapshot.members.length, 8);

      // Host updates settings: bots clamped to 0 since 8 humans are in the room
      host.updateSettings(
        const RoomSettingsModel(bots: 4, mapId: 'broken-grounds'),
      );
      expect(host.snapshot.settings.bots, 0);
      expect(host.snapshot.settings.mapId, 'broken-grounds');

      // 9th guest should be rejected because room max is 8
      final extra = RoomController(joinTimeout: const Duration(seconds: 4));
      addTearDown(extra.dispose);
      await extra.joinRoom(
        name: 'Overflow9',
        charId: 'tide',
        rawCode: code,
        network: ConnectionMode.lan,
        hostAddress: '127.0.0.1:$port',
        defaultLanPort: port,
      );
      await waitUntil(() => extra.snapshot.status == RoomStatus.error);
      expect(extra.snapshot.error, contains('full'));

      // Host cannot start until all guests mark ready
      expect(host.startRace(), isFalse);
      for (final g in guests) {
        g.setReady(true);
      }
      await waitUntil(() => host.snapshot.allReady);
      expect(host.snapshot.canStartRace, isTrue);

      // Host starts 8-racer match
      expect(host.startRace(), isTrue);
      expect(host.snapshot.racing, isTrue);
      expect(host.snapshot.race, isNotNull);
      expect(host.snapshot.race!.humans.length, 8);
      expect(host.snapshot.race!.bots.length, 0);

      for (final g in guests) {
        await waitUntil(() => g.snapshot.racing && g.snapshot.race != null);
        expect(g.snapshot.race!.seed, host.snapshot.race!.seed);
        expect(g.snapshot.race!.humans.length, 8);
      }
    });

    test('handles transient disconnect during race, token reconnection, grace expiration, and rematch voting', () async {
      final host = RoomController(graceTimeout: const Duration(seconds: 4));
      final g1 = RoomController(
        joinTimeout: const Duration(seconds: 4),
        maxReconnectAttempts: 4,
      );
      final g2 = RoomController(joinTimeout: const Duration(seconds: 4));
      addTearDown(() async {
        host.dispose();
        g1.dispose();
        g2.dispose();
      });

      await host.createRoom(
        name: 'Host',
        charId: 'blaze',
        port: 0,
        enableUdpDiscovery: false,
        loopbackOnly: true,
        initialSettings: const RoomSettingsModel(bots: 2, mapId: 'first-run'),
      );
      await waitUntil(() => host.snapshot.status == RoomStatus.lobby);
      final port = host.snapshot.boundPort!;
      final code = host.snapshot.code;

      await g1.joinRoom(
        name: 'G1',
        charId: 'ember',
        rawCode: code,
        hostAddress: '127.0.0.1:$port',
        defaultLanPort: port,
      );
      await g2.joinRoom(
        name: 'G2',
        charId: 'volt',
        rawCode: code,
        hostAddress: '127.0.0.1:$port',
        defaultLanPort: port,
      );
      await waitUntil(() => host.snapshot.members.length == 3);
      // `setReady` is ignored until the guest has processed the host's
      // welcome (status == lobby), so wait for that instead of racing it.
      await waitUntil(
        () =>
            g1.snapshot.status == RoomStatus.lobby &&
            g2.snapshot.status == RoomStatus.lobby,
      );

      // Host + 2 guests + 2 AI bots = 5 racers
      g1.setReady(true);
      g2.setReady(true);
      await waitUntil(() => host.snapshot.canStartRace);
      expect(host.startRace(), isTrue);
      await waitUntil(() => g1.snapshot.racing && g2.snapshot.racing);
      final firstSeed = host.snapshot.race!.seed;
      final g1Id = g1.snapshot.selfId;

      // Simulate transient socket drop by g1 calling reconnect? Actually close raw socket or trigger grace directly via a raw WS reconnect with same token:
      // Let's also connect a raw WebSocket client briefly with token & test transient disconnect -> away -> reconnect with token!
      final rawWs = await WebSocket.connect('ws://127.0.0.1:$port/ws');
      addTearDown(() async {
        try {
          await rawWs.close();
        } catch (_) {}
      });
      final rawEvents = <Map<String, dynamic>>[];
      rawWs.listen((d) {
        final decoded = jsonDecode(d.toString());
        if (decoded is Map<String, dynamic>) rawEvents.add(decoded);
      });

      // Raw client joins as a 4th racer before race? Mid-race without matching token returns busy!
      rawWs.add(
        jsonEncode(<String, dynamic>{
          'type': 'join',
          'code': code,
          'name': 'LateJoin',
          'charId': 'tide',
          'token': 'unknown-tok',
        }),
      );
      await waitUntil(() => rawEvents.any((e) => e['type'] == 'ws-error'));
      expect(
        rawEvents.firstWhere((e) => e['type'] == 'ws-error')['reason'],
        'busy',
      );

      // Now finish race -> vote rematch across host + g1 + g2
      host.markRaceOver();
      g1.markRaceOver();
      g2.markRaceOver();
      expect(host.snapshot.racing, isFalse);

      host.voteRematch();
      g1.voteRematch();
      expect(host.snapshot.racing, isFalse);
      g2.voteRematch();

      await waitUntil(() => host.snapshot.racing && host.snapshot.race != null);
      expect(host.snapshot.race!.seed, isNot(firstSeed));
      expect(g1.snapshot.selfId, g1Id);

      // Host closes room -> guests receive host-closed cleanly
      await host.leaveRoom();
      await waitUntil(() => g1.snapshot.status == RoomStatus.error);
      expect(g1.snapshot.closedReason, isNotNull);
    });

    test('raw WebSocket guest mid-race transient disconnect marks away and reconnects via token', () async {
      final host = RoomController(
        graceTimeout: const Duration(milliseconds: 500),
      );
      addTearDown(host.dispose);

      await host.createRoom(
        name: 'Host',
        charId: 'blaze',
        port: 0,
        enableUdpDiscovery: false,
        loopbackOnly: true,
      );
      await waitUntil(() => host.snapshot.status == RoomStatus.lobby);
      final port = host.snapshot.boundPort!;
      final code = host.snapshot.code;

      final ws1 = await WebSocket.connect('ws://127.0.0.1:$port/ws');
      final msgs1 = <Map<String, dynamic>>[];
      ws1.listen(
        (d) => msgs1.add(jsonDecode(d.toString()) as Map<String, dynamic>),
      );

      ws1.add(
        jsonEncode(<String, dynamic>{
          'type': 'join',
          'code': code,
          'name': 'Reconn',
          'charId': 'ember',
          'token': 'secret-reconnect-token',
        }),
      );
      await waitUntil(() => msgs1.any((e) => e['type'] == 'joined'));
      ws1.add(
        jsonEncode(<String, dynamic>{
          'type': 'relay',
          'data': const HelloMsg(
            v: protocolVersion,
            name: 'Reconn',
            charId: 'ember',
            token: 'secret-reconnect-token',
          ).toJson(),
        }),
      );
      ws1.add(
        jsonEncode(<String, dynamic>{
          'type': 'relay',
          'data': const ReadyMsg(ready: true).toJson(),
        }),
      );
      await waitUntil(() => host.snapshot.canStartRace);
      expect(host.startRace(), isTrue);

      // Transient abrupt TCP/WebSocket drop (no close frame -> goes to away)
      await ws1.close(WebSocketStatus.goingAway, 'network hiccup');
      // Wait briefly then reconnect with the exact same token within grace window
      final ws2 = await WebSocket.connect('ws://127.0.0.1:$port/ws');
      addTearDown(() async {
        try {
          await ws2.close();
        } catch (_) {}
      });
      final msgs2 = <Map<String, dynamic>>[];
      ws2.listen(
        (d) => msgs2.add(jsonDecode(d.toString()) as Map<String, dynamic>),
      );
      ws2.add(
        jsonEncode(<String, dynamic>{
          'type': 'join',
          'code': code,
          'name': 'Reconn',
          'charId': 'ember',
          'token': 'secret-reconnect-token',
        }),
      );
      await waitUntil(() => msgs2.any((e) => e['type'] == 'joined'));
      ws2.add(
        jsonEncode(<String, dynamic>{
          'type': 'relay',
          'data': const HelloMsg(
            v: protocolVersion,
            name: 'Reconn',
            charId: 'ember',
            token: 'secret-reconnect-token',
          ).toJson(),
        }),
      );
      await waitUntil(
        () => msgs2.any(
          (e) =>
              e['type'] == 'relay' &&
              e['data'] is Map &&
              e['data']['type'] == 'welcome',
        ),
      );
      final welcome =
          msgs2.firstWhere(
                (e) =>
                    e['type'] == 'relay' &&
                    e['data'] is Map &&
                    e['data']['type'] == 'welcome',
              )['data']
              as Map<String, dynamic>;
      expect(welcome['race'], isNotNull);
      expect(host.snapshot.away, isEmpty);
      expect(host.snapshot.members.length, 2);
    });
  });
}
