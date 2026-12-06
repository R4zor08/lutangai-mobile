import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/models/race_ui_models.dart';
import 'package:lutangai/networking/lan_network_info.dart';
import 'package:lutangai/networking/protocol.dart';
import 'package:lutangai/networking/room_controller.dart';

Future<void> _waitUntil(
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 8),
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
  group('Authoritative simulation sync over Native LAN WebSocket', () {
    test('synchronizes countdown, race clock, inputs, prediction/reconciliation, interpolation, progress tracker, and rankings', () async {
      final hostRoom = RoomController();
      final guestRoom = RoomController();
      addTearDown(() {
        hostRoom.dispose();
        guestRoom.dispose();
      });

      await hostRoom.createRoom(
        name: 'HostRacer',
        charId: 'blaze',
        network: ConnectionMode.lan,
        port: 0,
        enableUdpDiscovery: false,
        loopbackOnly: true,
        initialSettings: const RoomSettingsModel(
          mode: GameMode.solo,
          mapId: 'first-run',
          length: RaceLength.short,
          bots: 1,
          difficulty: Difficulty.easy,
          track: TrackLevel.easy,
          skills: true,
          style: RaceStyle.arcade,
        ),
      );
      await _waitUntil(() => hostRoom.snapshot.status == RoomStatus.lobby);
      final port = hostRoom.snapshot.boundPort!;
      final code = hostRoom.snapshot.code;

      await guestRoom.joinRoom(
        name: 'GuestRacer',
        charId: 'ember',
        rawCode: code,
        network: ConnectionMode.lan,
        hostAddress: '127.0.0.1:$port',
        defaultLanPort: port,
      );
      await _waitUntil(() => guestRoom.snapshot.status == RoomStatus.lobby);
      guestRoom.setReady(true);
      await _waitUntil(() => hostRoom.snapshot.canStartRace);

      expect(hostRoom.startRace(), isTrue);
      await _waitUntil(
        () => guestRoom.snapshot.racing && guestRoom.snapshot.race != null,
      );

      final hostRace = hostRoom.snapshot.race!;
      final guestRace = guestRoom.snapshot.race!;
      expect(guestRace.seed, hostRace.seed);
      expect(hostRace.humans.length, 2);
      expect(hostRace.bots.length, 1);

      final hostCfg = RaceConfig(
        mode: hostRace.settings.mode,
        mapId: hostRace.settings.mapId,
        length: hostRace.settings.length,
        track: hostRace.settings.track,
        difficulty: hostRace.settings.difficulty,
        style: hostRace.settings.style,
        skills: hostRace.settings.skills,
        isOnline: true,
        online: OnlineLineup(
          localId: hostRoom.snapshot.selfId,
          isHost: true,
          humans: hostRace.humans,
          bots: hostRace.bots,
          startAt: hostRace.startAt,
          genVersion: hostRace.genVersion,
        ),
      );
      final guestCfg = RaceConfig(
        mode: guestRace.settings.mode,
        mapId: guestRace.settings.mapId,
        length: guestRace.settings.length,
        track: guestRace.settings.track,
        difficulty: guestRace.settings.difficulty,
        style: guestRace.settings.style,
        skills: guestRace.settings.skills,
        isOnline: true,
        online: OnlineLineup(
          localId: guestRoom.snapshot.selfId,
          isHost: false,
          humans: guestRace.humans,
          bots: guestRace.bots,
          startAt: guestRace.startAt,
          genVersion: guestRace.genVersion,
        ),
      );

      final hostCtrl = RaceController(
        config: hostCfg,
        seed: hostRace.seed,
        room: hostRoom,
      );
      final guestCtrl = RaceController(
        config: guestCfg,
        seed: guestRace.seed,
        room: guestRoom,
      );
      addTearDown(() {
        hostCtrl.dispose();
        guestCtrl.dispose();
      });

      // Verify both start in synced lineup -> countdown -> racing
      expect(hostCtrl.hudNotifier.value.phase, RacePhase.lineup);
      expect(guestCtrl.hudNotifier.value.phase, RacePhase.lineup);

      // Step enough wall time until synced countdown reaches RacePhase.racing
      var guard = 0;
      while (hostCtrl.hudNotifier.value.phase != RacePhase.racing &&
          guard < 400) {
        hostCtrl.update(GameConstants.dt);
        guestCtrl.update(GameConstants.dt);
        await Future<void>.delayed(const Duration(milliseconds: 16));
        guard++;
      }
      expect(hostCtrl.hudNotifier.value.phase, RacePhase.racing);
      expect(guestCtrl.hudNotifier.value.phase, RacePhase.racing);

      // Step into race, guest triggers gravity flip (predicted + sent via InputMsg)
      for (var i = 0; i < 15; i++) {
        hostCtrl.update(GameConstants.dt);
        guestCtrl.update(GameConstants.dt);
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      guestCtrl.switchGravity();

      // Pump simulation ticks and socket delivery so host receives guest input & sends snapshots back
      for (var i = 0; i < 65; i++) {
        hostCtrl.update(GameConstants.dt);
        guestCtrl.update(GameConstants.dt);
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      // Verify Progress Tracker LiveTick & synced positions across host and guest
      final hostTick = hostCtrl.liveTickNotifier.value;
      final guestTick = guestCtrl.liveTickNotifier.value;
      expect(hostTick.field.length, 3);
      expect(guestTick.field.length, 3);

      // 2 human racers + 1 AI bot in live tracker
      expect(hostTick.field.where((r) => r.isHuman).length, 2);
      expect(guestTick.field.where((r) => r.isHuman).length, 2);

      final hostRacerOnHost = hostCtrl.race.racers.firstWhere(
        (r) => r.id == hostRoom.snapshot.selfId,
      );
      final guestRacerOnHost = hostCtrl.race.racers.firstWhere(
        (r) => r.id == guestRoom.snapshot.selfId,
      );
      final hostRacerOnGuest = guestCtrl.race.racers.firstWhere(
        (r) => r.id == hostRoom.snapshot.selfId,
      );
      final guestRacerOnGuest = guestCtrl.race.racers.firstWhere(
        (r) => r.id == guestRoom.snapshot.selfId,
      );

      // Guest gravity switch was processed authoritatively on host
      expect(guestRacerOnHost.switches, greaterThanOrEqualTo(1));
      // Host and guest track progressed well past startX
      expect(hostRacerOnHost.body.x, greaterThan(GameConstants.startX + 100));
      // Guest remote interpolation & local reconciliation track close to host positions
      expect(
        (hostRacerOnGuest.body.x - hostRacerOnHost.body.x).abs(),
        lessThan(180),
      );
      expect(
        (guestRacerOnGuest.body.x - guestRacerOnHost.body.x).abs(),
        lessThan(80),
      );
    });
  });

  group('Node.js server/index.mjs /ws interoperability', () {
    test(
      'Flutter LanNetworkInfo & RoomController interoperate cleanly with existing Node.js /ws backend',
      timeout: const Timeout(Duration(minutes: 2)),
      () async {
        final serverFile = File(
          r'c:\Users\Admin\System Apps\lutangai\server\index.mjs',
        );
        if (!serverFile.existsSync()) {
          markTestSkipped(
            'Reference Node.js server not found at ${serverFile.path}',
          );
          return;
        }

        // Pick a free loopback port
        final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final nodePort = probe.port;
        await probe.close();

        final proc = await Process.start(
          'node',
          <String>[serverFile.path],
          workingDirectory: r'c:\Users\Admin\System Apps\lutangai',
          environment: <String, String>{
            'PORT': '$nodePort',
            'HOST': '127.0.0.1',
            'STUN_URLS': '',
          },
        );
        proc.stdout.listen((_) {});
        proc.stderr.listen((_) {});
        addTearDown(() {
          proc.kill();
        });
        await Future<void>.delayed(const Duration(milliseconds: 300));

        final health = await (() async {
          for (var i = 0; i < 40; i++) {
            final h = await LanNetworkInfo.checkServerHealth(
              ServerConfigModel(signal: '127.0.0.1:$nodePort'),
              isLan: true,
              defaultPort: nodePort,
            );
            if (h.ok) return h;
            await Future<void>.delayed(const Duration(milliseconds: 150));
          }
          return const ServerHealthModel(
            ok: false,
            message: 'Node server never became healthy',
          );
        })();

      expect(health.ok, isTrue, reason: health.message);
      expect(health.message, contains('/ws'));

      final host = RoomController();
      final guest = RoomController();
      addTearDown(() {
        host.dispose();
        guest.dispose();
      });

      // Use Node.js relay as external relay server
      await host.createRoom(
        name: 'FlutterHost',
        charId: 'blaze',
        network: ConnectionMode.lan,
        externalRelayAddress: '127.0.0.1:$nodePort',
        useExternalRelay: true,
        port: nodePort,
      );
      await _waitUntil(() => host.snapshot.status == RoomStatus.lobby);

      await guest.joinRoom(
        name: 'FlutterGuest',
        charId: 'ember',
        rawCode: host.snapshot.code,
        network: ConnectionMode.lan,
        hostAddress: '127.0.0.1:$nodePort',
        defaultLanPort: nodePort,
      );
      await _waitUntil(
        () =>
            guest.snapshot.status == RoomStatus.lobby &&
            host.snapshot.members.length == 2,
      );

      guest.setReady(true);
      await _waitUntil(() => host.snapshot.canStartRace);
      expect(host.startRace(), isTrue);
      await _waitUntil(
        () => guest.snapshot.racing && guest.snapshot.race != null,
      );
      expect(guest.snapshot.race!.seed, host.snapshot.race!.seed);
      },
    );

    test(
      'Flutter LanNetworkInfo & RoomController interoperate cleanly with self-contained Phase 8 server/index.mjs',
      timeout: const Timeout(Duration(minutes: 2)),
      () async {
        final serverFile = File('server/index.mjs');
        expect(serverFile.existsSync(), isTrue);

        final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final nodePort = probe.port;
        await probe.close();

        final proc = await Process.start(
          'node',
          <String>[serverFile.absolute.path, '--signalling-only', '--quiet'],
          workingDirectory: Directory('server').absolute.path,
          environment: <String, String>{
            'PORT': '$nodePort',
            'HOST': '127.0.0.1',
          },
        );
        proc.stdout.listen((_) {});
        proc.stderr.listen((_) {});
        addTearDown(() {
          proc.kill();
        });

        final health = await (() async {
          for (var i = 0; i < 40; i++) {
            final h = await LanNetworkInfo.checkServerHealth(
              ServerConfigModel(signal: '127.0.0.1:$nodePort'),
              isLan: true,
              defaultPort: nodePort,
            );
            if (h.ok) return h;
            await Future<void>.delayed(const Duration(milliseconds: 150));
          }
          return const ServerHealthModel(
            ok: false,
            message: 'Phase 8 server/index.mjs never became healthy',
          );
        })();

        expect(health.ok, isTrue, reason: health.message);
        expect(health.message, contains('/ws'));

        final host = RoomController();
        final guest = RoomController();
        addTearDown(() {
          host.dispose();
          guest.dispose();
        });

        await host.createRoom(
          name: 'ReleaseHost',
          charId: 'blaze',
          network: ConnectionMode.lan,
          externalRelayAddress: '127.0.0.1:$nodePort',
          useExternalRelay: true,
          port: nodePort,
        );
        await _waitUntil(() => host.snapshot.status == RoomStatus.lobby);

        await guest.joinRoom(
          name: 'ReleaseGuest',
          charId: 'ember',
          rawCode: host.snapshot.code,
          network: ConnectionMode.lan,
          hostAddress: '127.0.0.1:$nodePort',
          defaultLanPort: nodePort,
        );
        await _waitUntil(
          () =>
              guest.snapshot.status == RoomStatus.lobby &&
              host.snapshot.members.length == 2,
        );

        guest.setReady(true);
        await _waitUntil(() => host.snapshot.canStartRace);
        expect(host.startRace(), isTrue);
        await _waitUntil(
          () => guest.snapshot.racing && guest.snapshot.race != null,
        );
        expect(guest.snapshot.race!.seed, host.snapshot.race!.seed);
      },
    );
  });

  group('Compatible Browser Client & Geometry Fallback Interop', () {
    test('Native LAN Host interoperates with React/TS browser v3 client & streams GeometryMsg on genVersion mismatch', () async {
      final hostRoom = RoomController();
      addTearDown(hostRoom.dispose);

      await hostRoom.createRoom(
        name: 'NativeWinHost',
        charId: 'blaze',
        network: ConnectionMode.lan,
        port: 0,
        enableUdpDiscovery: false,
        loopbackOnly: true,
        initialSettings: const RoomSettingsModel(
          mode: GameMode.solo,
          mapId: 'first-run',
          length: RaceLength.short,
          bots: 0,
          track: TrackLevel.easy,
        ),
      );
      await _waitUntil(() => hostRoom.snapshot.status == RoomStatus.lobby);
      final port = hostRoom.snapshot.boundPort!;
      final code = hostRoom.snapshot.code;

      // Connect a simulated compatible browser client using the exact lutangai/src/shared/net/protocol.ts v3 format
      final browserWs = await WebSocket.connect('ws://127.0.0.1:$port/ws');
      addTearDown(() async {
        try {
          await browserWs.close();
        } catch (_) {}
      });
      final browserMsgs = <Map<String, dynamic>>[];
      browserWs.listen((raw) {
        final decoded = jsonDecode(raw.toString());
        if (decoded is Map<String, dynamic>) browserMsgs.add(decoded);
      });

      browserWs.add(
        jsonEncode(<String, dynamic>{
          'type': 'join',
          'code': code,
          'token': 'web-browser-tok',
        }),
      );
      await _waitUntil(() => browserMsgs.any((m) => m['type'] == 'joined'));

      // Browser sends hello with mismatched generator version ('g4')
      browserWs.add(
        jsonEncode(<String, dynamic>{
          'type': 'relay',
          'data': <String, dynamic>{
            'type': 'hello',
            'v': 3,
            'name': 'WebClient',
            'charId': 'ember',
            'token': 'web-browser-tok',
            'genVersion': 'g4',
          },
        }),
      );
      browserWs.add(
        jsonEncode(<String, dynamic>{
          'type': 'relay',
          'data': <String, dynamic>{'type': 'ready', 'ready': true},
        }),
      );

      await _waitUntil(
        () =>
            hostRoom.snapshot.canStartRace &&
            hostRoom.snapshot.anyGuestGenMismatch,
        reason: 'Host should detect guest genVersion mismatch',
      );
      expect(hostRoom.startRace(), isTrue);

      final race = hostRoom.snapshot.race!;
      final hostCtrl = RaceController(
        config: RaceConfig(
          mode: race.settings.mode,
          mapId: race.settings.mapId,
          length: race.settings.length,
          track: race.settings.track,
          difficulty: race.settings.difficulty,
          style: race.settings.style,
          skills: race.settings.skills,
          isOnline: true,
          online: OnlineLineup(
            localId: hostRoom.snapshot.selfId,
            isHost: true,
            humans: race.humans,
            bots: race.bots,
            startAt: race.startAt,
            genVersion: race.genVersion,
          ),
        ),
        seed: race.seed,
        room: hostRoom,
      );
      addTearDown(hostCtrl.dispose);

      // Host RaceController should immediately stream GeometryMsg & snapshots for mismatched client
      for (var i = 0; i < 10; i++) {
        hostCtrl.update(GameConstants.dt);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      await _waitUntil(
        () => browserMsgs.any(
          (m) =>
              m['type'] == 'relay' &&
              m['data'] is Map &&
              m['data']['type'] == 'start',
        ),
      );
      await _waitUntil(
        () => browserMsgs.any(
          (m) =>
              m['type'] == 'relay' &&
              m['data'] is Map &&
              m['data']['type'] == 'geometry',
        ),
      );
      await _waitUntil(
        () => browserMsgs.any(
          (m) =>
              m['type'] == 'relay' &&
              m['data'] is Map &&
              m['data']['type'] == 'snapshot',
        ),
      );

      final snapData =
          browserMsgs.firstWhere(
                (m) =>
                    m['type'] == 'relay' &&
                    m['data'] is Map &&
                    m['data']['type'] == 'snapshot',
              )['data']
              as Map<String, dynamic>;
      final parsedSnap = NetMsg.parse(snapData);
      expect(parsedSnap, isA<SnapshotMsg>());
    });
  });
}
