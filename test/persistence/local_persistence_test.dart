import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/core/app_lifecycle.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/profile_model.dart';
import 'package:lutangai/models/race_ui_models.dart';
import 'package:lutangai/providers/app_providers.dart';
import 'package:lutangai/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

RaceSummary _summary({
  int position = 1,
  bool finished = true,
  double time = 61.5,
  GameMode mode = GameMode.solo,
  List<GhostSample>? samples,
  int perfects = 8,
}) {
  return RaceSummary(
    standings: <StandingRow>[
      StandingRow(
        id: 'p',
        name: 'Zed',
        charId: 'wave',
        isPlayer: true,
        isAi: false,
        position: position,
        finished: finished,
        finishTime: finished ? time : null,
        eliminated: false,
        distance: 1500,
        switches: 42,
        deaths: 0,
        perfects: perfects,
      ),
      const StandingRow(
        id: 'b',
        name: 'Bot',
        charId: 'dash',
        isPlayer: false,
        isAi: true,
        position: 2,
        finished: true,
        finishTime: 70.0,
        eliminated: false,
        distance: 1500,
        switches: 30,
        deaths: 1,
      ),
    ],
    mapId: 'first-run',
    mode: mode,
    time: time,
    seed: 99,
    length: RaceLength.short,
    track: TrackLevel.normal,
    rules: RuleSet.classic,
    perfects: perfects,
    samples: samples,
  );
}

/// Simulates killing and relaunching the app: the in-memory prefs singleton is
/// dropped and re-seeded from what was persisted.
Future<StorageService> _coldRestart() async {
  final prefs = await SharedPreferences.getInstance();
  final snapshot = <String, Object>{
    for (final k in prefs.getKeys()) k: prefs.get(k)!,
  };
  SharedPreferences.resetStatic();
  SharedPreferences.setMockInitialValues(snapshot);
  return StorageService.create();
}

ProviderContainer _container(StorageService storage) {
  final c = ProviderContainer(
    overrides: [storageServiceProvider.overrideWithValue(storage)],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('state is saved and restored across an app restart', () {
    test(
      'nickname, character, outfit, settings, sound and graphics prefs',
      () async {
        final first = _container(await StorageService.create());
        final profile = first.read(profileProvider.notifier);
        profile.setNickname('Zed');
        profile.selectCharacter('wave');
        profile.selectOutfit('wave', 'classic');
        final settings = first.read(settingsProvider.notifier);
        settings.setSoundEnabled(false);
        settings.setMusic(0.35);
        settings.setSfx(0.6);
        settings.setQuality(Quality.low);
        settings.setHaptics(false);
        settings.setLeftHanded(true);
        settings.setColourAssist(true);
        settings.bindKey(ControlAction.flip, 'KeyJ');
        settings.bindKey(ControlAction.sprint, 'KeyK');

        final second = _container(await _coldRestart());
        final p = second.read(profileProvider);
        expect(p.nickname, 'Zed');
        expect(p.charId, 'wave');
        expect(p.outfits['wave'], 'classic');

        final s = second.read(settingsProvider);
        expect(s.soundEnabled, isFalse);
        expect(s.music, closeTo(0.35, 1e-9));
        expect(s.sfx, closeTo(0.6, 1e-9));
        expect(s.quality, Quality.low);
        expect(s.haptics, isFalse);
        expect(s.leftHanded, isTrue);
        expect(s.colourAssist, isTrue);
        expect(s.effectiveCode(ControlAction.flip), 'KeyJ');
        expect(s.effectiveCode(ControlAction.sprint), 'KeyK');
        expect(s.actionForCode('KeyJ'), ControlAction.flip);
      },
    );

    test('personal records, local leaderboard, ghost data and stats', () async {
      final first = _container(await StorageService.create());
      await first.read(profileProvider.notifier).recordMatchResult(
            _summary(
              samples: const <GhostSample>[
                GhostSample(100.0, 200.0, 1),
                GhostSample(112.34, 188.76, -1),
                GhostSample(130.05, 150.0, 1),
              ],
            ),
            isDaily: false,
            cupWon: false,
          );
      // A slower second run must not overwrite the personal best.
      await first.read(profileProvider.notifier).recordMatchResult(
            _summary(
              time: 75.0,
              samples: const <GhostSample>[GhostSample(1, 2, 1)],
            ),
            isDaily: false,
            cupWon: false,
          );

      final second = _container(await _coldRestart());
      final p = second.read(profileProvider);

      expect(p.stats.races, 2);
      expect(p.stats.wins, 2);
      expect(p.stats.perfects, 16);
      expect(p.stats.switches, 84);
      expect(p.bestTimes['first-run:short:normal'], closeTo(61.5, 1e-9));
      final pb = p.personalBestFor(
        'first-run',
        RaceLength.short,
        TrackLevel.normal,
      );
      expect(pb, isNotNull, reason: 'personal best must survive restart');
      expect(pb!.time, closeTo(61.5, 1e-9));
      expect(pb.charId, 'wave');

      final g = p.ghostFor('first-run', RaceLength.short, TrackLevel.normal);
      expect(g, isNotNull, reason: 'ghost-racing data must survive restart');
      expect(g!.time, closeTo(61.5, 1e-9));
      expect(g.charId, 'wave');
      expect(g.seed, 99);
      expect(g.samples.length, 3);
      // Positions are stored to 0.1 px.
      expect(g.samples[1].x, closeTo(112.3, 1e-9));
      expect(g.samples[1].y, closeTo(188.8, 1e-9));
      expect(g.samples[1].g, -1);
    });

    test('daily record and tutorial progress persist', () async {
      final first = _container(await StorageService.create());
      first.read(profileProvider.notifier).markTutorialDone();
      await first
          .read(profileProvider.notifier)
          .recordMatchResult(_summary(), isDaily: true, cupWon: false);
      final second = _container(await _coldRestart());
      final p = second.read(profileProvider);
      expect(p.tutorialDone, isTrue);
      expect(p.hasSeen('first-run'), isTrue);
      expect(p.daily.date, ProfileCatalog.todayIso());
      expect(p.daily.best, closeTo(61.5, 1e-9));
    });

    test(
      'the loaded ghost drives a RaceController again after restart',
      () async {
        final first = _container(await StorageService.create());
        await first.read(profileProvider.notifier).recordMatchResult(
              _summary(
                samples: <GhostSample>[
                  for (var i = 0; i < 30; i++)
                    GhostSample(100.0 + i * 3, 200, 1),
                ],
              ),
              isDaily: false,
              cupWon: false,
            );
        final second = _container(await _coldRestart());
        final g = second
            .read(profileProvider)
            .ghostFor('first-run', RaceLength.short, TrackLevel.normal)!;
        final c = RaceController(
          config: second
              .read(raceSessionProvider)
              .config
              .copyWith(mapId: 'first-run', length: RaceLength.short),
          seed: g.seed,
          ghost: g,
        );
        addTearDown(c.dispose);
        expect(c.ghostAt(GhostSummary.step * 2), isNotNull);
      },
    );
  });

  group('achievement progress', () {
    test('unlocks are stamped once and survive restart', () async {
      final first = _container(await StorageService.create());
      final notifier = first.read(profileProvider.notifier);
      expect(first.read(profileProvider).achievements, isEmpty);

      notifier.markTutorialDone();
      expect(
        first.read(profileProvider).achievements.keys,
        contains('first-steps'),
      );

      await notifier.recordMatchResult(
        _summary(samples: const <GhostSample>[GhostSample(1, 2, 1)]),
        isDaily: false,
        cupWon: false,
      );
      final afterRace = first.read(profileProvider).achievements;
      expect(
        afterRace.keys,
        containsAll(<String>['first-race', 'first-win', 'ghost-hunter']),
      );
      final stamp = afterRace['first-race'];

      // Another race never re-stamps an earlier unlock.
      await notifier.recordMatchResult(
        _summary(),
        isDaily: false,
        cupWon: false,
      );
      expect(first.read(profileProvider).achievements['first-race'], stamp);

      final second = _container(await _coldRestart());
      final p = second.read(profileProvider);
      expect(p.achievements.keys, containsAll(afterRace.keys));
      expect(p.achievements['first-race'], stamp);
    });

    test('progress is derived from stats and is monotonic', () {
      const p = PlayerProfile(stats: PlayerStats(races: 4, perfects: 20));
      final regular = AchievementCatalog.byId('regular')!;
      expect(regular.progressFor(p), 4);
      expect(regular.isMet(p), isFalse);
      final perf = AchievementCatalog.byId('perfectionist')!;
      expect(perf.progressFor(p), 20);
      expect(AchievementCatalog.newlyUnlocked(p), contains('first-race'));
      expect(AchievementCatalog.newlyUnlocked(p), isNot(contains('regular')));
      // ids are unique
      final ids = AchievementCatalog.all.map((a) => a.id).toList();
      expect(ids.toSet().length, ids.length);
    });
  });

  group('corrupt or partial data never loses the whole profile', () {
    test('garbage JSON falls back to defaults', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageKeys.profile: '{not json',
        StorageKeys.settings: '[1,2,3]',
      });
      final storage = await StorageService.create();
      expect(storage.loadProfile().nickname, 'Runner');
      expect(storage.loadSettings().soundEnabled, isTrue);
    });

    test('one corrupt ghost is skipped, everything else is kept', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageKeys.profile: jsonEncode(<String, dynamic>{
          'nickname': 'Keeper',
          'charId': 'leaf',
          'stats': <String, dynamic>{'races': 7, 'wins': 3},
          'bestTimes': <String, dynamic>{'a': 12.5, 'b': 'oops'},
          'ghosts': <String, dynamic>{
            'bad': <String, dynamic>{
              'samples': <dynamic>[
                <dynamic>['x', 'y', 'z'],
              ],
            },
            'worse': 42,
            'good': <String, dynamic>{
              'seed': 5,
              'mapId': 'first-run',
              'time': 50.0,
              'samples': <dynamic>[
                <dynamic>[1.0, 2.0, 1],
              ],
            },
          },
        }),
      });
      final p = (await StorageService.create()).loadProfile();
      expect(p.nickname, 'Keeper');
      expect(p.charId, 'leaf');
      expect(p.stats.races, 7);
      expect(p.bestTimes, <String, double>{'a': 12.5});
      // Non-map entries are dropped; corrupt samples are skipped but the ghost
      // shell is kept so personal-best / time metadata still loads.
      expect(p.ghosts.containsKey('worse'), isFalse);
      expect(p.ghosts.containsKey('good'), isTrue);
      expect(p.ghosts['good']!.samples, hasLength(1));
      expect(p.ghosts['bad']!.samples, isEmpty);
    });

    test('wrongly typed settings fields fall back individually', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageKeys.settings: jsonEncode(<String, dynamic>{
          'soundEnabled': 'yes', // wrong type -> default true
          'music': 7.5, // out of range -> clamped
          'sfx': 'loud', // wrong type -> default
          'quality': 'ultra', // unknown -> default high
          'leftHanded': true, // valid, must be kept
          'keys': 'nope',
        }),
      });
      final s = (await StorageService.create()).loadSettings();
      expect(s.soundEnabled, isTrue);
      expect(s.music, 1.0);
      expect(s.sfx, 1.0);
      expect(s.quality, Quality.high);
      expect(s.leftHanded, isTrue);
      expect(s.hasCustomKeys, isFalse);
    });

    test('works with no SharedPreferences at all (in-memory fallback)', () {
      final storage = StorageService();
      expect(storage.loadProfile().nickname, 'Runner');
      storage.saveProfile(const PlayerProfile(nickname: 'Mem'));
      expect(storage.loadProfile().nickname, 'Mem');
    });
  });

  group('storage size', () {
    test('a maximum-length ghost stays within a sane preference size', () {
      final samples = <GhostSample>[
        for (var i = 0; i < GhostSummary.maxSamples; i++)
          GhostSample(
            1234.5678 + i * 7.123456,
            187.654321 + (i % 9),
            i.isEven ? 1 : -1,
          ),
      ];
      final ghost = GhostSummary(
        seed: 1,
        mapId: 'first-run',
        length: RaceLength.long,
        charId: 'ember',
        time: 120.0,
        samples: samples,
      );
      final bytes = utf8.encode(jsonEncode(ghost.toJson())).length;
      expect(bytes, lessThan(260 * 1024));
      // And it still round-trips.
      final back = GhostSummary.fromJson(
        jsonDecode(jsonEncode(ghost.toJson())) as Map<String, dynamic>,
      );
      expect(back.samples.length, samples.length);
    });
  });

  group('lifecycle flush', () {
    testWidgets('backgrounding re-writes profile and settings to storage', (
      tester,
    ) async {
      final storage = await StorageService.create();
      final container = _container(storage);
      container.read(profileProvider.notifier).setNickname('Flush');
      container.read(settingsProvider.notifier).setMusic(0.2);

      // Simulate a lost write (e.g. interrupted before the platform flushed).
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(StorageKeys.profile);
      await prefs.remove(StorageKeys.settings);
      expect(prefs.getString(StorageKeys.profile), isNull);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: AppLifecycleScope(child: SizedBox.shrink()),
          ),
        ),
      );
      final b = tester.binding;
      b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      b.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      // The in-memory fallback inside StorageService is read first, so verify
      // through the underlying prefs, which is what survives a process kill.
      final raw = prefs.getString(StorageKeys.profile);
      expect(raw, isNotNull);
      expect(jsonDecode(raw!)['nickname'], 'Flush');
      expect(
        (jsonDecode(prefs.getString(StorageKeys.settings)!)['music'] as num)
            .toDouble(),
        closeTo(0.2, 1e-9),
      );
    });

    test('lifecycle policy classifies states correctly', () {
      expect(AppLifecyclePolicy.isBackground(AppLifecycleState.paused), isTrue);
      expect(AppLifecyclePolicy.isBackground(AppLifecycleState.hidden), isTrue);
      expect(
        AppLifecyclePolicy.isBackground(AppLifecycleState.inactive),
        isFalse,
      );
      expect(
        AppLifecyclePolicy.isBackground(AppLifecycleState.resumed),
        isFalse,
      );
      expect(
        AppLifecyclePolicy.interruptsRace(AppLifecycleState.inactive),
        isTrue,
      );
      expect(
        AppLifecyclePolicy.interruptsRace(AppLifecycleState.resumed),
        isFalse,
      );
      expect(
        AppLifecyclePolicy.shouldFlushState(AppLifecycleState.paused),
        isTrue,
      );
    });
  });
}

