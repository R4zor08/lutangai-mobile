import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/core/theme.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/models/race_ui_models.dart';
import 'package:lutangai/providers/app_providers.dart';
import 'package:lutangai/screens/race_screen.dart';
import 'package:lutangai/services/storage_service.dart';
import 'package:lutangai/widgets/live_race_tracker.dart';
import 'package:lutangai/widgets/race_progress_bar.dart';

void main() {
  Widget wrap(Widget child, {Size size = const Size(1280, 720)}) {
    return ProviderScope(
      overrides: [storageServiceProvider.overrideWithValue(StorageService())],
      child: MaterialApp(
        theme: buildLutangaiTheme(),
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: Scaffold(body: Center(child: child)),
        ),
      ),
    );
  }

  group('RaceProgressBar (ProgressTrack) & LiveRaceTracker (LiveTracker)', () {
    testWidgets(
      'displays start line, finish flag, human/AI markers, YOU badge, actual race ranks, and finished/eliminated states',
      (tester) async {
        // Note: ranking order differs intentionally from raw progress:
        // - peer-1 finished first (rank 1)
        // - you are active at 0.42 (rank 2)
        // - ai-1 is behind you at 0.31 (rank 3)
        // - ai-out was eliminated at 0.78, so sits ranked 4th behind active runners!
        const field = <HudRacer>[
          HudRacer(
            id: 'peer-1',
            name: 'Kira',
            charId: 'wave',
            color: Color(0xFF06B6D4),
            isPlayer: false,
            isHuman: true,
            progress: 1.0,
            gapMeters: 42,
            finished: true,
            finishTime: 78.4,
          ),
          HudRacer(
            id: 'you',
            name: 'Ryan',
            charId: 'ember',
            color: Color(0xFFEF4444),
            isPlayer: true,
            isHuman: true,
            progress: 0.42,
            gapMeters: 0,
          ),
          HudRacer(
            id: 'ai-1',
            name: 'Tala',
            charId: 'dash',
            color: Color(0xFF3B82F6),
            isPlayer: false,
            isHuman: false,
            progress: 0.31,
            gapMeters: -18,
          ),
          HudRacer(
            id: 'ai-out',
            name: 'Bolt',
            charId: 'spark',
            color: Color(0xFFF59E0B),
            isPlayer: false,
            isHuman: false,
            progress: 0.78,
            gapMeters: 25,
            eliminated: true,
          ),
        ];

        const hud = HudState(
          phase: RacePhase.racing,
          lights: 4,
          time: 40.5,
          position: 2,
          racers: 4,
          progress: 0.42,
          distance: 210,
          kmh: 52,
          field: field,
        );

        await tester.pumpWidget(
          wrap(
            const SizedBox(
              width: 560,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  LiveRaceTracker(hud: hud, compact: false),
                  SizedBox(height: 24),
                  RaceProgressBar(hud: hud),
                ],
              ),
            ),
          ),
        );

        // Start line, finish flag, YOU indicator
        expect(
          find.byKey(const ValueKey<String>('progress-start-line')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('progress-finish-flag')),
          findsOneWidget,
        );
        expect(find.text('YOU'), findsOneWidget);

        // Human vs AI semantics and exact rank numbers (not raw progress order)
        expect(find.bySemanticsLabel('Human Kira rank 1'), findsOneWidget);
        expect(find.bySemanticsLabel('You Ryan rank 2'), findsOneWidget);
        expect(find.bySemanticsLabel('AI Tala rank 3'), findsOneWidget);
        expect(find.bySemanticsLabel('AI Bolt eliminated'), findsOneWidget);

        // Eliminated marker shows × at its 0.78 progress even though ranked 4th
        final outMarker = find.byKey(
          const ValueKey<String>('progress-marker-ai-out'),
        );
        expect(
          find.descendant(of: outMarker, matching: find.text('×')),
          findsOneWidget,
        );
        final outOpacity = tester.widget<Opacity>(
          find.descendant(of: outMarker, matching: find.byType(Opacity)).first,
        );
        expect(outOpacity.opacity, 0.5);

        // LiveRaceTracker rows & gap readouts
        expect(find.text('Kira'), findsOneWidget);
        expect(find.text('You'), findsOneWidget);
        expect(find.text('Tala'), findsOneWidget);
        expect(find.text('Bolt'), findsOneWidget);
        expect(find.text('FIN'), findsOneWidget);
        expect(find.text('—'), findsOneWidget);
        expect(find.text('−18 m'), findsOneWidget);
        expect(find.text('OUT'), findsOneWidget);
      },
    );

    testWidgets(
      'smoothly interpolates small live progress steps and snaps immediately on large checkpoint respawn jumps',
      (tester) async {
        LiveTick makeTick(double pYou, double pAi) => LiveTick(
          time: 10.0,
          kmh: 50,
          progress: pYou,
          distance: (pYou * 400).round(),
          position: pYou >= pAi ? 1 : 2,
          racers: 2,
          endless: false,
          field: <LiveRunner>[
            if (pYou >= pAi) ...<LiveRunner>[
              LiveRunner(
                id: 'you',
                name: 'You',
                charId: 'ember',
                color: LutangaiColors.danger,
                isPlayer: true,
                isHuman: true,
                progress: pYou,
                gapMeters: 0,
                finished: false,
                eliminated: false,
                dead: false,
              ),
              LiveRunner(
                id: 'ai-0',
                name: 'Tala',
                charId: 'dash',
                color: LutangaiColors.shield,
                isPlayer: false,
                isHuman: false,
                progress: pAi,
                gapMeters: ((pAi - pYou) * 400).round(),
                finished: false,
                eliminated: false,
                dead: false,
              ),
            ] else ...<LiveRunner>[
              LiveRunner(
                id: 'ai-0',
                name: 'Tala',
                charId: 'dash',
                color: LutangaiColors.shield,
                isPlayer: false,
                isHuman: false,
                progress: pAi,
                gapMeters: ((pAi - pYou) * 400).round(),
                finished: false,
                eliminated: false,
                dead: false,
              ),
              LiveRunner(
                id: 'you',
                name: 'You',
                charId: 'ember',
                color: LutangaiColors.danger,
                isPlayer: true,
                isHuman: true,
                progress: pYou,
                gapMeters: 0,
                finished: false,
                eliminated: false,
                dead: false,
              ),
            ],
          ],
        );

        final tickNotifier = ValueNotifier<LiveTick>(makeTick(0.20, 0.25));
        addTearDown(tickNotifier.dispose);

        const baseHud = HudState(
          phase: RacePhase.racing,
          lights: 4,
          time: 10.0,
          position: 2,
          racers: 2,
          progress: 0.20,
          distance: 80,
          kmh: 50,
          field: <HudRacer>[],
        );

        await tester.pumpWidget(
          wrap(
            SizedBox(
              width: 560,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  LiveRaceTracker(
                    hud: baseHud,
                    liveTickListenable: tickNotifier,
                    compact: false,
                  ),
                  const SizedBox(height: 16),
                  RaceProgressBar(
                    hud: baseHud,
                    liveTickListenable: tickNotifier,
                  ),
                ],
              ),
            ),
          ),
        );

        double markerLeft(String id) {
          final pos = tester.widget<Positioned>(
            find.byKey(ValueKey<String>('progress-marker-$id')),
          );
          return pos.left!;
        }

        final startX = markerLeft('you');

        // Small live delta (+0.05 <= 0.08): should interpolate smoothly rather than jump all the way in 1 frame
        tickNotifier.value = makeTick(0.25, 0.24);
        await tester.pump();
        final beforeTickX = markerLeft('you');
        expect(beforeTickX, closeTo(startX, 1e-6));

        await tester.pump(const Duration(milliseconds: 16));
        final midX = markerLeft('you');
        // After 16ms at dt*14 (~22.4% of delta), marker has moved partway toward 0.25
        expect(midX, greaterThan(startX));

        await tester.pumpAndSettle();
        final settledX = markerLeft('you');
        expect(settledX, greaterThan(midX));

        // Large jump (> 0.08, e.g., checkpoint respawn back by 0.14): snaps immediately!
        tickNotifier.value = makeTick(0.11, 0.30);
        await tester.pump();
        final snappedX = markerLeft('you');
        expect(snappedX, lessThan(startX));

        // Rankings also swapped in LiveRaceTracker: Tala now 1st with positive gap
        expect(find.text('+76 m'), findsOneWidget);
      },
    );

    testWidgets(
      'LiveRaceTracker compact mode shows only You and immediate neighbors',
      (tester) async {
        const field = <HudRacer>[
          HudRacer(
            id: 'r0',
            name: 'Lead',
            charId: 'wave',
            color: Colors.cyan,
            isPlayer: false,
            isHuman: false,
            progress: 0.80,
            gapMeters: 40,
          ),
          HudRacer(
            id: 'r1',
            name: 'Ahead',
            charId: 'dash',
            color: Colors.blue,
            isPlayer: false,
            isHuman: false,
            progress: 0.65,
            gapMeters: 15,
          ),
          HudRacer(
            id: 'you',
            name: 'You',
            charId: 'ember',
            color: Colors.red,
            isPlayer: true,
            isHuman: true,
            progress: 0.55,
            gapMeters: 0,
          ),
          HudRacer(
            id: 'r3',
            name: 'Behind',
            charId: 'leaf',
            color: Colors.green,
            isPlayer: false,
            isHuman: false,
            progress: 0.45,
            gapMeters: -12,
          ),
          HudRacer(
            id: 'r4',
            name: 'Tail',
            charId: 'mist',
            color: Colors.purple,
            isPlayer: false,
            isHuman: false,
            progress: 0.20,
            gapMeters: -50,
          ),
        ];

        const hud = HudState(
          phase: RacePhase.racing,
          lights: 4,
          time: 22.0,
          position: 3,
          racers: 5,
          progress: 0.55,
          distance: 220,
          kmh: 54,
          field: field,
        );

        await tester.pumpWidget(
          wrap(const LiveRaceTracker(hud: hud, compact: true)),
        );

        expect(find.text('Lead'), findsNothing);
        expect(find.text('Ahead'), findsOneWidget);
        expect(find.text('You'), findsOneWidget);
        expect(find.text('Behind'), findsOneWidget);
        expect(find.text('Tail'), findsNothing);
      },
    );

    test('RaceController never uses simulated progress values and updates LiveTick from real physics', () {
      const cfg = RaceConfig(
        mode: GameMode.solo,
        mapId: 'first-run',
        length: RaceLength.short,
        aiCount: 3,
      );
      final ctrl = RaceController(
        config: cfg,
        seed: 4242,
        initialPhaseOverride: RacePhase.racing,
      );
      addTearDown(ctrl.dispose);

      // Initially at start line -> zero progress, real player marked isHuman: true
      final initial = ctrl.liveTickNotifier.value;
      expect(initial.progress, 0.0);
      expect(initial.distance, 0);
      expect(initial.field.firstWhere((r) => r.isPlayer).isHuman, isTrue);
      expect(
        initial.field.where((r) => !r.isPlayer).every((r) => !r.isHuman),
        isTrue,
      );

      // Step simulation forward -> progress advances solely from real RaceEngine position
      for (var i = 0; i < 60; i++) {
        ctrl.update(1 / 60);
      }
      final after1s = ctrl.liveTickNotifier.value;
      expect(after1s.progress, greaterThan(0.0));
      expect(
        after1s.progress,
        closeTo(ctrl.race.progressOf(ctrl.race.player), 1e-9),
      );
      expect(after1s.distance, greaterThan(0));

      // Pausing halts progress completely
      ctrl.setPaused(true);
      final pausedProg = ctrl.liveTickNotifier.value.progress;
      for (var i = 0; i < 30; i++) {
        ctrl.update(1 / 60);
      }
      expect(ctrl.liveTickNotifier.value.progress, closeTo(pausedProg, 1e-12));
    });

    test('Daily Run restart keeps daily seed while normal restart gets a fresh non-repeating seed', () {
      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(StorageService())],
      );
      addTearDown(container.dispose);

      final notifier = container.read(raceSessionProvider.notifier);

      // Normal race restart produces a new seed
      notifier.startConfiguredRace(const RaceConfig(mapId: 'the-crossing'));
      final seed1 = container.read(raceSessionProvider).seed;
      notifier.restartCurrentRace();
      final seed2 = container.read(raceSessionProvider).seed;
      expect(seed2, isNot(seed1));

      // Daily Run restart preserves the daily fixed seed
      notifier.startDaily();
      final dailySeed = container.read(raceSessionProvider).seed;
      expect(container.read(raceSessionProvider).isDaily, isTrue);
      notifier.restartCurrentRace();
      expect(container.read(raceSessionProvider).isDaily, isTrue);
      expect(container.read(raceSessionProvider).seed, dailySeed);
    });

    testWidgets(
      'RaceScreen mounts RaceProgressBar and LiveRaceTracker together with zero overflow on phone & desktop',
      (tester) async {
        for (final size in const <Size>[Size(667, 375), Size(1280, 720)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            ProviderScope(
              key: UniqueKey(),
              overrides: [
                storageServiceProvider.overrideWithValue(StorageService()),
              ],
              child: MaterialApp(
                theme: buildLutangaiTheme(),
                home: const RaceScreen(
                  initialStage: AppScreen.raceHud,
                  enableFlameCanvas: false,
                ),
              ),
            ),
          );

          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }

          expect(
            tester.takeException(),
            isNull,
            reason: 'No exception at $size',
          );
          expect(find.byType(RaceProgressBar), findsOneWidget);
          expect(find.byType(LiveRaceTracker), findsOneWidget);
          expect(find.text('YOU'), findsOneWidget);
          expect(find.text('You'), findsOneWidget);
        }

        tester.view.reset();
      },
    );
  });
}
