import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lutangai/core/app.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/networking/room_controller.dart';
import 'package:lutangai/providers/app_providers.dart';
import 'package:lutangai/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 15),
  String? reason,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!predicate()) {
    if (DateTime.now().isAfter(deadline)) {
      fail(reason ?? 'Timed out waiting for widget condition');
    }
    await tester.pump(const Duration(milliseconds: 50));
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'End-to-end app startup, asset loading, tutorial skip, Practice Spikes/Setup, Flame race, and persistence',
    (tester) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      addTearDown(() async => prefs.clear());

      final storage = await StorageService.create();
      final container = ProviderContainer(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const LutangaiApp(
            enableFlameCanvas: true,
            autoAdvanceSplashAndLoading: true,
          ),
        ),
      );

      // 1. Splash (1.45s) -> Loading (sprite/map preloads) -> Title
      await _pumpUntil(
        tester,
        () => find.textContaining('TO START').evaluate().isNotEmpty,
        timeout: const Duration(seconds: 20),
        reason: 'Title screen did not appear after Splash & Loading',
      );
      expect(find.textContaining('TO START'), findsOneWidget);

      // 2. First-run routes into live Flame Tutorial -> pause & quit marks first-run seen cleanly
      await tester.tap(find.textContaining('TO START'));
      await _pumpUntil(
        tester,
        () =>
            find.textContaining('L1/12').evaluate().isNotEmpty ||
            find.textContaining('LESSON 1 / 12').evaluate().isNotEmpty,
        reason: 'Tutorial screen did not open for first-run player',
      );

      await tester.tap(find.byIcon(Icons.pause));
      await _pumpUntil(
        tester,
        () => find.text('PAUSED').evaluate().isNotEmpty,
        reason: 'Pause menu did not open',
      );
      await tester.tap(find.text('QUIT TO MENU'));
      await _pumpUntil(
        tester,
        () => find.text('RACE').evaluate().isNotEmpty,
        reason: 'Main menu did not open after quitting tutorial',
      );

      expect(container.read(profileProvider).hasSeen('first-run'), isTrue);

      // 3. Navigate to Practice Setup -> configure Harmless Spikes & 80% speed -> Start live Flame race
      await tester.tap(find.text('RACE'));
      await _pumpUntil(
        tester,
        () => find.text('PRACTICE').evaluate().isNotEmpty,
        reason: 'Race submenu did not show PRACTICE',
      );
      await tester.tap(find.text('PRACTICE'));
      await _pumpUntil(
        tester,
        () => find.text('SPIKES').evaluate().isNotEmpty,
        reason: 'Practice setup did not open',
      );

      expect(find.text('PRACTICE SPEED'), findsOneWidget);
      await tester.tap(find.text('80%'));
      await tester.pump();
      await tester.tap(find.text('Harmless'));
      await tester.pump();

      final setupCfg = container.read(raceSessionProvider).config;
      expect(setupCfg.practiceSpeed, 0.8);
      expect(setupCfg.invincible, isTrue);

      await tester.tap(find.text('START PRACTICE'));
      // Wait through Lineup + Countdown until live Flame racing shows FLIP control
      await _pumpUntil(
        tester,
        () => find.text('FLIP').evaluate().isNotEmpty,
        timeout: const Duration(seconds: 15),
        reason: 'Live Flame Practice race never reached racing phase',
      );

      // Trigger mobile touch FLIP control during live Flame gameplay
      await tester.tap(find.text('FLIP'));
      await tester.pump(const Duration(milliseconds: 50));
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);

      // Pause -> Quit back to menu
      await tester.tap(find.byIcon(Icons.pause));
      await _pumpUntil(
        tester,
        () => find.text('QUIT TO MENU').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('QUIT TO MENU'));
      await _pumpUntil(
        tester,
        () => find.text('RACE').evaluate().isNotEmpty,
      );

      // 4. Verify real disk persistence in StorageService
      final reloaded = (await StorageService.create()).loadProfile();
      expect(reloaded.hasSeen('first-run'), isTrue);
      expect(reloaded.last?.mode, GameMode.practice);

      // Let short click SFX AudioPlayer & BGM FramePositionUpdater stop cleanly
      await container.read(audioServiceProvider).stopAllAsync();
      await tester.pumpWidget(const SizedBox.shrink());
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await tester.pump();
    },
  );

  testWidgets(
    'End-to-end loopback LAN room creation & guest join flow via RoomController',
    (tester) async {
      final host = RoomController();
      final guest = RoomController();
      addTearDown(() {
        host.dispose();
        guest.dispose();
      });

      await host.createRoom(
        name: 'HostE2E',
        charId: 'ember',
        network: ConnectionMode.lan,
        port: 0,
        enableUdpDiscovery: false,
        loopbackOnly: true,
      );
      for (var i = 0; i < 60 && host.snapshot.status != RoomStatus.lobby; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(host.snapshot.status, RoomStatus.lobby);
      final port = host.snapshot.boundPort!;
      final code = host.snapshot.code;

      await guest.joinRoom(
        name: 'GuestE2E',
        charId: 'wave',
        rawCode: code,
        network: ConnectionMode.lan,
        hostAddress: '127.0.0.1:$port',
        defaultLanPort: port,
      );
      for (
        var i = 0;
        i < 60 && guest.snapshot.status != RoomStatus.lobby;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(guest.snapshot.status, RoomStatus.lobby);
      expect(host.snapshot.members.length, 2);
    },
  );
}
