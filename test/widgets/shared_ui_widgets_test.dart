import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/core/theme.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_ui_models.dart';
import 'package:lutangai/providers/app_providers.dart';
import 'package:lutangai/services/storage_service.dart';
import 'package:lutangai/widgets/arcade_widgets.dart';
import 'package:lutangai/widgets/difficulty_graph.dart';
import 'package:lutangai/widgets/final_standings_widget.dart';
import 'package:lutangai/widgets/lutangai_logo.dart';
import 'package:lutangai/widgets/map_thumb.dart';
import 'package:lutangai/widgets/race_progress_bar.dart';
import 'package:lutangai/widgets/rotate_prompt.dart';
import 'package:lutangai/widgets/runner_picker_grid.dart';
import 'package:lutangai/widgets/runner_sprite.dart';
import 'package:lutangai/widgets/start_sequence.dart';

void main() {
  Widget wrap(Widget child, {Size size = const Size(1280, 720)}) {
    return ProviderScope(
      overrides: [storageServiceProvider.overrideWithValue(StorageService())],
      child: MaterialApp(
        theme: buildLutangaiTheme(),
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: Scaffold(body: child),
        ),
      ),
    );
  }

  testWidgets(
    'LutangaiLogo, ArcadeButton, StepCounter, and SegmentedBar render & respond',
    (tester) async {
      var tapped = false;
      var stepValue = 3;
      var segValue = TrackLevel.normal;

      await tester.pumpWidget(
        wrap(
          StatefulBuilder(
            builder: (context, setState) {
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const LutangaiLogo(size: LogoSize.lg, showTagline: true),
                    ArcadeButton(
                      label: 'Start Race',
                      variant: ArcadeButtonVariant.primary,
                      pendingTag: '5B.3 ENGINE',
                      onPressed: () => tapped = true,
                    ),
                    StepCounter(
                      value: stepValue,
                      min: 1,
                      max: 7,
                      onChanged: (v) => setState(() => stepValue = v),
                    ),
                    SegmentedBar<TrackLevel>(
                      value: segValue,
                      options: const <({TrackLevel value, String label})>[
                        (value: TrackLevel.easy, label: 'Easy'),
                        (value: TrackLevel.normal, label: 'Normal'),
                        (value: TrackLevel.hard, label: 'Hard'),
                        (value: TrackLevel.insane, label: 'Insane'),
                      ],
                      onChanged: (v) => setState(() => segValue = v),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );

      expect(find.text('Flip. Run. Survive. Win.'), findsOneWidget);
      expect(find.text('5B.3 ENGINE'), findsOneWidget);

      await tester.tap(find.text('START RACE'));
      await tester.pump();
      expect(tapped, isTrue);

      await tester.tap(find.bySemanticsLabel('Increase'));
      await tester.pump();
      expect(find.text('4'), findsOneWidget);

      await tester.tap(find.text('Insane'));
      await tester.pump();
      expect(segValue, TrackLevel.insane);
    },
  );

  testWidgets(
    'RunnerSprite, RunnerPickerGrid, MapThumb, and DifficultyGraph render cleanly',
    (tester) async {
      var picked = 'ember';
      await tester.pumpWidget(
        wrap(
          SingleChildScrollView(
            child: Column(
              children: <Widget>[
                const RunnerSprite(
                  charId: 'ember',
                  pose: RunnerPose.run,
                  scale: 2.5,
                  animate: false,
                ),
                SizedBox(width: 320, child: MapThumb(mapId: 'the-crossing')),
                DifficultyGraph(
                  map: MapCatalog.byId('the-crossing'),
                  track: TrackLevel.hard,
                ),
                RunnerPickerGrid(
                  selectedId: picked,
                  onSelect: (id) => picked = id,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('EMBER'), findsOneWidget);
      expect(find.text('WAVE'), findsOneWidget);
      await tester.tap(find.text('DASH'));
      await tester.pump();
      expect(picked, 'dash');
    },
  );

  testWidgets(
    'StartSequenceOverlay, RaceProgressBar, and FinalStandingsWidget render all racers',
    (tester) async {
      const field = <HudRacer>[
        HudRacer(
          id: 'you',
          name: 'Ryan',
          charId: 'ember',
          color: LutangaiColors.accent,
          isPlayer: true,
          isHuman: true,
          progress: 0.62,
        ),
        HudRacer(
          id: 'ai-1',
          name: 'Tala',
          charId: 'dash',
          color: Color(0xFF00E5FF),
          isPlayer: false,
          isHuman: false,
          progress: 0.55,
        ),
      ];
      const hud = HudState(
        phase: RacePhase.lineup,
        lights: 2,
        time: 45.2,
        position: 1,
        racers: 2,
        progress: 0.62,
        distance: 420,
        kmh: 44,
        field: field,
      );
      const standings = <StandingRow>[
        StandingRow(
          id: 'you',
          name: 'Ryan',
          charId: 'ember',
          isPlayer: true,
          isAi: false,
          position: 1,
          finished: true,
          finishTime: 81.37,
          eliminated: false,
          distance: 497,
          switches: 64,
          deaths: 0,
        ),
        StandingRow(
          id: 'ai-1',
          name: 'Tala',
          charId: 'dash',
          isPlayer: false,
          isAi: true,
          position: 2,
          finished: true,
          finishTime: 84.62,
          eliminated: false,
          distance: 497,
          switches: 69,
          deaths: 1,
        ),
      ];

      await tester.pumpWidget(
        wrap(
          const SingleChildScrollView(
            child: Column(
              children: <Widget>[
                StartSequenceOverlay(hud: hud),
                SizedBox(height: 16),
                RaceProgressBar(hud: hud),
                SizedBox(height: 16),
                FinalStandingsWidget(
                  standings: standings,
                  endless: false,
                  title: 'Final standings',
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('YOU'), findsWidgets);
      expect(find.text('Ryan'), findsOneWidget);
      expect(find.text('Tala'), findsOneWidget);
      expect(find.text('+3.25s'), findsOneWidget);
    },
  );

  testWidgets(
    'LandscapeGuard shows RotatePromptOverlay on narrow upright phones',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        wrap(
          const LandscapeGuard(child: Center(child: Text('LANDSCAPE CONTENT'))),
          size: const Size(390, 844),
        ),
      );

      expect(find.text('LANDSCAPE CONTENT'), findsOneWidget);
      expect(
        find.textContaining('SCREEN SIDEWAYS', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('LOCK LANDSCAPE'), findsOneWidget);

      tester.view.reset();
    },
  );
}
