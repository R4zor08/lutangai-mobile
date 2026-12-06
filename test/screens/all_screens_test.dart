import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/core/app.dart';
import 'package:lutangai/core/theme.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/models/race_ui_models.dart';
import 'package:lutangai/providers/app_providers.dart';
import 'package:lutangai/services/storage_service.dart';
import 'package:lutangai/services/system_ui_service.dart';
import 'package:lutangai/widgets/start_sequence.dart';

void main() {
  tearDown(() {
    SystemUi.debugForceHandheld = null;
  });

  Widget mountScreen(AppScreen screen) {
    return ProviderScope(
      key: UniqueKey(),
      overrides: [
        storageServiceProvider.overrideWithValue(StorageService()),
        navigationProvider.overrideWith(() => NavigationNotifier(screen)),
      ],
      child: MaterialApp(
        theme: buildLutangaiTheme(),
        home: const LutangaiShell(
          enableFlameCanvas: false,
          autoAdvanceSplashAndLoading: false,
        ),
      ),
    );
  }

  testWidgets(
    'Every Phase 5B.2 screen renders without layout overflow on smartphone, tablet, and desktop landscape',
    (tester) async {
      final viewports = <Size>[
        const Size(800, 380), // smartphone landscape (short)
        const Size(1024, 768), // tablet landscape
        const Size(1280, 720), // desktop landscape
      ];

      for (final screen in AppScreen.values) {
        for (final size in viewports) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(mountScreen(screen));
          await tester.pump(const Duration(milliseconds: 50));

          final dynamic err = tester.takeException();
          expect(
            err,
            isNull,
            reason: 'Unexpected layout/runtime exception on $screen at $size',
          );
        }
      }

      tester.view.reset();
    },
  );

  testWidgets(
    'Full Title -> Main Menu -> Race submenu -> Solo Setup -> Race -> Victory flow',
    (tester) async {
      // Desktop/web menu assertions (ONLINE / LAN). Mobile uses a separate rail.
      SystemUi.debugForceHandheld = false;
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(mountScreen(AppScreen.title));
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.textContaining('TO START'), findsOneWidget);

      // First run routes into Tutorial; mark tutorial done first or verify Tutorial renders
      await tester.tap(find.textContaining('TO START'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.textContaining('L1/12').evaluate().isNotEmpty ||
            find.textContaining('LESSON 1 / 12').evaluate().isNotEmpty,
        isTrue,
      );

      // Jump straight from Main Menu into Race -> Solo Setup -> Race Intro -> Countdown -> HUD -> Victory
      await tester.pumpWidget(mountScreen(AppScreen.mainMenu));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('RACE'), findsOneWidget);
      expect(find.text('ONLINE / LAN'), findsOneWidget);
      expect(find.text('5B.4 NET'), findsNothing);

      // Open Profile Drawer & switch character to Wave
      await tester.tap(find.text('CHANGE RUNNER & OUTFIT'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('YOUR RUNNER'), findsOneWidget);
      await tester.tap(find.text('WAVE'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byTooltip('Close'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('WAVE · Classic'), findsOneWidget);

      // Open Race submenu & enter Solo Setup
      await tester.tap(find.text('RACE'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('SOLO RACE'), findsOneWidget);
      await tester.tap(find.text('SOLO RACE'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('START RACE'), findsOneWidget);
      expect(find.text('5B.3 ENGINE'), findsNothing);

      await tester.tap(find.text('START RACE'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Live Race Intro (Lineup)
      expect(find.text('P1'), findsOneWidget);
      expect(find.text('5B.3 ENGINE'), findsNothing);

      // Mount Countdown, HUD, Pause, Spectator, and Victory states cleanly
      await tester.pumpWidget(mountScreen(AppScreen.raceCountdown));
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.descendant(
          of: find.byType(StartSequenceOverlay),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(mountScreen(AppScreen.raceHud));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('FLIP'), findsOneWidget);

      // Pause -> Resume -> Pause -> Restart
      await tester.tap(find.byIcon(Icons.pause));
      await tester.pump();
      expect(find.text('PAUSED'), findsOneWidget);
      expect(find.text('RESUME'), findsOneWidget);
      await tester.tap(find.text('RESUME'));
      await tester.pump();
      expect(find.text('PAUSED'), findsNothing);

      await tester.pumpWidget(mountScreen(AppScreen.spectator));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('KNOCKED OUT'), findsOneWidget);

      await tester.pumpWidget(mountScreen(AppScreen.victory));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('VICTORY'), findsOneWidget);
      expect(find.text('FINAL STANDINGS'), findsOneWidget);

      tester.view.reset();
    },
  );

  testWidgets(
    'Multiplayer menu, Host, Join, Server Settings, and Connection Error work cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(mountScreen(AppScreen.multiplayerMenu));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('MULTIPLAYER'), findsOneWidget);
      expect(find.text('5B.4 NET'), findsNothing);

      // Toggle Online WSS vs LAN · Wi-Fi / Hotspot IP
      await tester.tap(find.text('Online · WSS'));
      await tester.pump();
      expect(find.text('Configure'), findsOneWidget);

      await tester.tap(find.text('LAN · Wi-Fi / Hotspot IP'));
      await tester.pump();

      // Open Host Game -> Native LAN host port 8080 & 2-8 racer settings
      await tester.tap(find.text('HOST GAME'));
      await tester.pump();
      expect(find.text('ROOM CONFIGURATION'), findsOneWidget);
      expect(find.text('OPEN LAN ROOM (PORT 8080)'), findsOneWidget);

      // Open Server Settings overlay
      await tester.tap(find.text('Server settings'));
      await tester.pump();
      expect(find.text('SERVER SETTINGS'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();

      // Navigate back -> Join Game -> Manual IP/Port & UDP discovery panel
      await tester.tap(find.text('Multiplayer'));
      await tester.pump();
      await tester.tap(find.text('JOIN GAME'));
      await tester.pump();
      expect(find.text('ENTER 5-CHARACTER ROOM CODE'), findsOneWidget);
      expect(find.text('Manual Host IP Address'), findsOneWidget);
      expect(find.text('JOIN LAN ROOM'), findsOneWidget);

      // Also ensure Connection Error screen renders cleanly
      await tester.pumpWidget(mountScreen(AppScreen.connectionError));
      await tester.pump();
      expect(find.text('CANNOT REACH ROOM'), findsOneWidget);

      tester.view.reset();
    },
  );

  testWidgets(
    'Settings key rebinding, Leaderboards tabs, and Credits cast display cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(mountScreen(AppScreen.leaderboards));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('LEADERBOARDS'), findsOneWidget);
      expect(find.text('FIRST RUN'), findsOneWidget);

      await tester.tap(find.text('Sample'));
      await tester.pump();
      expect(find.textContaining('4 of 5 maps have a time'), findsOneWidget);

      await tester.pumpWidget(mountScreen(AppScreen.credits));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('THE RUNNERS'), findsOneWidget);
      expect(find.text('THANKS FOR RUNNING'), findsOneWidget);
      expect(find.text('v1.0.0'), findsOneWidget);

      await tester.pumpWidget(mountScreen(AppScreen.settings));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('SETTINGS'), findsOneWidget);
      expect(find.text('Flip gravity'), findsOneWidget);

      tester.view.reset();
    },
  );

  testWidgets(
    'Compact phone landscape (667x375), Character/Map Select, Tournament Cup, and Tutorial lessons work cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(667, 375);
      tester.view.devicePixelRatio = 1.0;

      for (final s in <AppScreen>[
        AppScreen.title,
        AppScreen.mainMenu,
        AppScreen.characterSelect,
        AppScreen.mapSelect,
        AppScreen.soloSetup,
        AppScreen.raceHud,
        AppScreen.victory,
        AppScreen.multiplayerMenu,
        AppScreen.connectionError,
      ]) {
        await tester.pumpWidget(mountScreen(s));
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull, reason: 'Failed 667x375 on $s');
      }

      // Verify compact Host and Join views on 667x375 without overflow
      await tester.pumpWidget(mountScreen(AppScreen.multiplayerMenu));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.ensureVisible(find.text('HOST GAME'));
      await tester.tap(find.text('HOST GAME'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Multiplayer'));
      await tester.pump();
      await tester.ensureVisible(find.text('JOIN GAME'));
      await tester.tap(find.text('JOIN GAME'));
      await tester.pump();
      expect(tester.takeException(), isNull);

      // Desktop size interactive checks for Character Select -> Solo Setup & Map Select
      tester.view.physicalSize = const Size(1280, 720);

      await tester.pumpWidget(mountScreen(AppScreen.characterSelect));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('MIST'));
      await tester.pump();
      expect(find.text('CONFIRM RUNNER'), findsOneWidget);
      await tester.tap(find.text('CONFIRM RUNNER'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('START RACE'), findsOneWidget);

      await tester.pumpWidget(mountScreen(AppScreen.mapSelect));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('BROKEN GROUNDS'));
      await tester.pump();
      expect(find.text('RACE ON BROKEN GROUNDS'), findsOneWidget);

      await tester.pumpWidget(mountScreen(AppScreen.tournamentSetup));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('CUP RUNNING ORDER'), findsOneWidget);
      await tester.tap(find.text('START 4-RACE CUP'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('P1'), findsOneWidget);

      await tester.pumpWidget(mountScreen(AppScreen.tutorial));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('L1/12'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pump();
      expect(find.textContaining('L2/12'), findsOneWidget);

      tester.view.reset();
    },
  );

  testWidgets(
    'Phase 5B.8 regression: Practice Spikes/speed, Multiplayer AI Skill & Orbs, Results routing & Tutorial goals, Online spectator & first-run quit',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // 1. Practice Setup includes Spikes (Deadly/Harmless) and 60%/80%/Full speeds
      await tester.pumpWidget(mountScreen(AppScreen.practiceSetup));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('SPIKES'), findsOneWidget);
      expect(find.text('Deadly'), findsOneWidget);
      expect(find.text('Harmless'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
      expect(find.text('80%'), findsOneWidget);
      expect(find.text('Full'), findsOneWidget);

      // 2. Multiplayer Host screen exposes AI Skill & Orbs on / Clean racing controls
      await tester.pumpWidget(mountScreen(AppScreen.hostGame));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('AI SKILL'), findsOneWidget);
      expect(find.text('Expert'), findsOneWidget);
      expect(find.text('Orbs on'), findsOneWidget);
      expect(find.text('Clean racing'), findsOneWidget);

      // 3. ResultsScreen: Practice "Change setup" routes to Practice Setup,
      // and Tutorial Results renders missed/completed lesson goals
      final container = ProviderContainer(
        overrides: [
          storageServiceProvider.overrideWithValue(StorageService()),
          navigationProvider.overrideWith(
            () => NavigationNotifier(AppScreen.results),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(raceSessionProvider.notifier).updateConfig(
            const RaceConfig(mode: GameMode.practice),
          );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildLutangaiTheme(),
            home: const LutangaiShell(
              enableFlameCanvas: false,
              autoAdvanceSplashAndLoading: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Change setup'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('SPIKES'), findsOneWidget);

      // Now verify Tutorial lessons summary in ResultsScreen
      container.read(raceSessionProvider.notifier).startTutorial();
      await container.read(raceSessionProvider.notifier).recordRaceSummary(
            const RaceSummary(
              standings: <StandingRow>[
                StandingRow(
                  id: 'p1',
                  name: 'Runner',
                  charId: 'ember',
                  isPlayer: true,
                  isAi: false,
                  position: 1,
                  finished: true,
                  finishTime: 42.1,
                  eliminated: false,
                  distance: 2400,
                  switches: 18,
                  deaths: 0,
                  perfects: 5,
                ),
              ],
              mapId: 'first-run',
              mode: GameMode.tutorial,
              time: 42.1,
              seed: 1,
              length: RaceLength.standard,
              track: TrackLevel.normal,
              rules: RuleSet.classic,
              perfects: 5,
              lessons: (done: 10, total: 12, missed: <String>['Sprint', 'Quake']),
            ),
          );
      container.read(navigationProvider.notifier).goTo(AppScreen.results);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('10 of 12 lesson goals done'), findsOneWidget);
      expect(find.textContaining('Worth another go: Sprint, Quake'), findsOneWidget);

      // 4. Online Spectator hides "See results" button
      container.read(raceSessionProvider.notifier).updateConfig(
            const RaceConfig(
              mode: GameMode.solo,
              isOnline: true,
              online: OnlineLineup(
                localId: 'p1',
                isHost: false,
                humans: <OnlineRunner>[
                  OnlineRunner(id: 'p1', name: 'A', charId: 'ember'),
                  OnlineRunner(id: 'p2', name: 'B', charId: 'wave'),
                ],
                bots: <OnlineRunner>[],
              ),
            ),
          );
      container.read(navigationProvider.notifier).goTo(AppScreen.spectator);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('KNOCKED OUT'), findsOneWidget);
      expect(find.text('SEE RESULTS'), findsNothing);

      // 5. First-run Tutorial quit via Pause marks 'first-run' seen
      container.read(raceSessionProvider.notifier).startTutorial();
      container.read(navigationProvider.notifier).goTo(AppScreen.tutorial);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.pause));
      await tester.pump();
      await tester.tap(find.text('QUIT TO MENU'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(container.read(profileProvider).hasSeen('first-run'), isTrue);
      expect(
        container.read(navigationProvider).screen,
        AppScreen.mainMenu,
      );
    },
  );

  testWidgets(
    'Phase 8 SPA application routing handles query links, trailing slashes, and unknown paths',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final route in <String>[
        '/',
        '/multiplayer/join?room=AB34K&net=online',
        '/solo/',
        '/unknown/deep/link',
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              storageServiceProvider.overrideWithValue(StorageService()),
              navigationProvider.overrideWith(
                () => NavigationNotifier(AppScreen.title),
              ),
            ],
            child: const LutangaiApp(
              enableFlameCanvas: false,
              autoAdvanceSplashAndLoading: false,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(app.onGenerateRoute, isNotNull);
        expect(app.onUnknownRoute, isNotNull);
        final generated = app.onGenerateRoute!(RouteSettings(name: route));
        expect(generated, isA<PageRoute<void>>());
        expect(tester.takeException(), isNull, reason: 'Failed route $route');
      }
    },
  );
}
