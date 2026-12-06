import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/core/theme.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_ui_models.dart';
import 'package:lutangai/providers/app_providers.dart';
import 'package:lutangai/screens/leaderboards_screen.dart';
import 'package:lutangai/services/storage_service.dart';
import 'package:lutangai/utilities/formatters.dart';
import 'package:shared_preferences/shared_preferences.dart';

RaceSummary _finish({
  required GameMode mode,
  required String mapId,
  required String charId,
  required String name,
  required double time,
  required int position,
  RaceLength length = RaceLength.standard,
  TrackLevel track = TrackLevel.normal,
  bool finished = true,
}) {
  return RaceSummary(
    standings: <StandingRow>[
      StandingRow(
        id: 'p1',
        name: name,
        charId: charId,
        isPlayer: true,
        isAi: false,
        position: position,
        finished: finished,
        finishTime: finished ? time : null,
        eliminated: !finished,
        distance: finished ? 2400 : 800,
        switches: 12,
        deaths: finished ? 0 : 2,
        perfects: finished ? 5 : 0,
      ),
      const StandingRow(
        id: 'ai1',
        name: 'Bot',
        charId: 'ember',
        isPlayer: false,
        isAi: true,
        position: 2,
        finished: true,
        finishTime: 99.0,
        eliminated: false,
        distance: 2400,
        switches: 8,
        deaths: 1,
        perfects: 2,
      ),
    ],
    mapId: mapId,
    mode: mode,
    time: time,
    seed: 11,
    length: length,
    track: track,
    rules: RuleSet.classic,
    perfects: finished ? 5 : 0,
  );
}

Future<StorageService> _coldRestart(StorageService hot) async {
  final raw = hot.getString(StorageKeys.profile);
  expect(raw, isNotNull, reason: 'profile must be written before restart');
  SharedPreferences.setMockInitialValues(<String, Object>{
    StorageKeys.profile: raw!,
  });
  return StorageService.create();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Leaderboard recording validation (no sample data)', () {
    test('3–6: solo finish saves identity fields; multi-race keeps one PB key',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final storage = await StorageService.create();
      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      // Set nickname used by PersonalBest recording.
      container.read(profileProvider.notifier).setNickname('RyanSolo');

      final notifier = container.read(profileProvider.notifier);
      await notifier.recordMatchResult(
        _finish(
          mode: GameMode.solo,
          mapId: 'first-run',
          charId: 'wave',
          name: 'RyanSolo',
          time: 61.25,
          position: 1,
        ),
        isDaily: false,
        cupWon: false,
      );
      // Slower rematch — must not create a second key or overwrite.
      await notifier.recordMatchResult(
        _finish(
          mode: GameMode.solo,
          mapId: 'first-run',
          charId: 'wave',
          name: 'RyanSolo',
          time: 70.0,
          position: 2,
        ),
        isDaily: false,
        cupWon: false,
      );
      // Second map — separate key.
      await notifier.recordMatchResult(
        _finish(
          mode: GameMode.solo,
          mapId: 'the-crossing',
          charId: 'mist',
          name: 'RyanSolo',
          time: 88.4,
          position: 1,
        ),
        isDaily: false,
        cupWon: false,
      );

      final p = container.read(profileProvider);
      expect(p.stats.races, 3);
      expect(p.personalBests.length, 2, reason: 'one PB per map:length:track');
      final first = p.personalBestFor(
        'first-run',
        RaceLength.standard,
        TrackLevel.normal,
      );
      expect(first, isNotNull);
      expect(first!.time, closeTo(61.25, 1e-9));
      expect(first.charId, 'wave');
      expect(first.nickname, 'RyanSolo');
      expect(first.position, 1);
      expect(first.mode, GameMode.solo.name);
      expect(first.recordedAt, isNotEmpty);

      final cross = p.personalBestFor(
        'the-crossing',
        RaceLength.standard,
        TrackLevel.normal,
      );
      expect(cross!.time, closeTo(88.4, 1e-9));
      expect(cross.charId, 'mist');
    });

    test('5: personal bests survive cold app restart', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final hotStorage = await StorageService.create();
      final hot = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(hotStorage)],
      );
      addTearDown(hot.dispose);
      hot.read(profileProvider.notifier).setNickname('PersistMe');
      await hot.read(profileProvider.notifier).recordMatchResult(
            _finish(
              mode: GameMode.solo,
              mapId: 'split-passage',
              charId: 'dash',
              name: 'PersistMe',
              time: 102.05,
              position: 1,
              length: RaceLength.short,
              track: TrackLevel.hard,
            ),
            isDaily: false,
            cupWon: false,
          );

      final coldStorage = await _coldRestart(hotStorage);
      final cold = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(coldStorage)],
      );
      addTearDown(cold.dispose);
      final pb = cold.read(profileProvider).personalBestFor(
            'split-passage',
            RaceLength.short,
            TrackLevel.hard,
          );
      expect(pb, isNotNull);
      expect(pb!.time, closeTo(102.05, 1e-9));
      expect(pb.charId, 'dash');
      expect(pb.nickname, 'PersistMe');
      expect(pb.mode, GameMode.solo.name);
      expect(pb.position, 1);
    });

    test('7: tournament + online finishes record; practice/tutorial do not',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final storage = await StorageService.create();
      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);
      container.read(profileProvider.notifier).setNickname('CupHost');
      final n = container.read(profileProvider.notifier);

      await n.recordMatchResult(
        _finish(
          mode: GameMode.tournament,
          mapId: 'broken-grounds',
          charId: 'leaf',
          name: 'CupHost',
          time: 120.0,
          position: 1,
        ),
        isDaily: false,
        cupWon: false,
      );
      await n.recordMatchResult(
        _finish(
          mode: GameMode.online,
          mapId: 'first-run',
          charId: 'ember',
          name: 'CupHost',
          time: 55.5,
          position: 3,
        ),
        isDaily: false,
        cupWon: false,
      );
      await n.recordMatchResult(
        _finish(
          mode: GameMode.practice,
          mapId: 'the-crossing',
          charId: 'wave',
          name: 'CupHost',
          time: 40.0,
          position: 1,
        ),
        isDaily: false,
        cupWon: false,
      );
      await n.recordMatchResult(
        _finish(
          mode: GameMode.tutorial,
          mapId: 'first-run',
          charId: 'ember',
          name: 'CupHost',
          time: 50.0,
          position: 1,
        ),
        isDaily: false,
        cupWon: false,
      );

      final p = container.read(profileProvider);
      expect(
        p.personalBestFor(
          'broken-grounds',
          RaceLength.standard,
          TrackLevel.normal,
        )?.mode,
        GameMode.tournament.name,
      );
      expect(
        p.personalBestFor(
          'first-run',
          RaceLength.standard,
          TrackLevel.normal,
        )?.mode,
        GameMode.online.name,
      );
      expect(
        p.personalBestFor(
          'the-crossing',
          RaceLength.standard,
          TrackLevel.normal,
        ),
        isNull,
        reason: 'practice must not write leaderboard rows',
      );
      // Tutorial finished first-run would collide with online PB key — ensure
      // tutorial did not overwrite the online 55.5 with 50.0.
      expect(
        p
            .personalBestFor(
              'first-run',
              RaceLength.standard,
              TrackLevel.normal,
            )!
            .time,
        closeTo(55.5, 1e-9),
      );
    });

    testWidgets(
      '8: LeaderboardsScreen shows saved PB time/character (Device mode, not Sample)',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final storage = await StorageService.create();
        final container = ProviderContainer(
          overrides: [storageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);

        container.read(profileProvider.notifier).setNickname('BoardCheck');
        await container.read(profileProvider.notifier).recordMatchResult(
              _finish(
                mode: GameMode.solo,
                mapId: 'first-run',
                charId: 'wave',
                name: 'BoardCheck',
                time: 61.25,
                position: 1,
              ),
              isDaily: false,
              cupWon: false,
            );

        // Desktop-sized viewport so character name is shown beside the sprite.
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildLutangaiTheme(),
              home: const LeaderboardsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Default is Device mode (_sampleMode = false). Sample button label
        // means "tap to show Sample" — i.e. currently showing Device data.
        expect(find.text('Sample'), findsOneWidget);
        expect(find.text('Device'), findsNothing);

        final expectedTime = formatRaceTime(61.25);
        expect(
          find.text(expectedTime),
          findsWidgets,
          reason: 'saved personal best must appear on the board',
        );
        expect(find.text('WAVE'), findsOneWidget);

        // Sample first-run time is 52.41 — must not appear while in Device mode.
        expect(find.text(formatRaceTime(52.41)), findsNothing);

        // Toggle Sample, then back to Device — saved time returns.
        await tester.tap(find.text('Sample'));
        await tester.pumpAndSettle();
        expect(find.text(formatRaceTime(52.41)), findsOneWidget);
        await tester.tap(find.text('Device'));
        await tester.pumpAndSettle();
        expect(find.text(expectedTime), findsWidgets);
        expect(find.text(formatRaceTime(52.41)), findsNothing);
      },
    );
  });
}
