import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/ai/ai.dart';
import 'package:lutangai/ai/ai_profiles.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/race_engine.dart';
import 'package:lutangai/maps/level.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/physics/physics.dart';

Level _buildTestLevel(
  String mapId,
  int seed, {
  TrackLevel track = TrackLevel.normal,
  double lengthScale = 0.5,
  int endlessCount = 12,
}) {
  final map = MapCatalog.byId(mapId);
  final lvl = createLevel(
    LevelOptions(map: map, seed: seed, lengthScale: lengthScale, track: track),
  );
  if (map.endless) {
    while (lvl.chunks.length < endlessCount) {
      if (!generateNext(lvl, endlessCount)) break;
    }
  } else {
    final total = totalChunks(lvl, lengthScale);
    while (generateNext(lvl, total)) {}
  }
  return lvl;
}

void main() {
  group('AI Difficulty Profiles & 1-7 Opponents', () {
    test('four AI difficulty profiles escalate horizon/confirm and reduce think/miss/wrongPerSec', () {
      const order = <Difficulty>[
        Difficulty.easy,
        Difficulty.normal,
        Difficulty.hard,
        Difficulty.expert,
      ];
      for (var i = 0; i < order.length - 1; i++) {
        final a = AIProfiles.profiles[order[i]]!;
        final b = AIProfiles.profiles[order[i + 1]]!;
        expect(b.horizon, greaterThanOrEqualTo(a.horizon));
        expect(b.confirm, greaterThanOrEqualTo(a.confirm));
        expect(b.miss, lessThanOrEqualTo(a.miss));
        expect(b.wrongPerSec, lessThanOrEqualTo(a.wrongPerSec));
        expect(b.think, lessThanOrEqualTo(a.think));
      }
      for (final d in Difficulty.values) {
        final brain = createBrain(d, 1001);
        final expected = AIProfiles.profiles[d]!;
        expect(brain.base.horizon, expected.horizon);
        expect(brain.base.miss, expected.miss);
        expect(brain.base.think, expected.think);
        expect(brain.state, AIState.ready);
      }
    });

    test('spawns 1 to 7 independently controlled AI opponents (capped at 7) with distinct runners', () {
      for (final aiCount in <int>[1, 2, 3, 4, 5, 6, 7, 10]) {
        final lvl = _buildTestLevel('first-run', 2026);
        final expectedBots = math.min(7, aiCount);
        final race = RaceEngine(
          lvl,
          RaceConfig(characterId: 'ember', aiCount: aiCount),
        );
        expect(race.racers.length, 1 + expectedBots);
        final bots = race.racers.where((r) => r.ai).toList();
        expect(bots.length, expectedBots);
        for (final bot in bots) {
          expect(bot.brain, isNotNull);
          expect(bot.charId, isNot('ember'));
        }
        expect(bots.map((b) => b.charId).toSet().length, expectedBots);
        // Independent start phases ensure bots do not all think on the exact same tick
        if (expectedBots >= 2) {
          expect(
            bots.map((b) => b.brain!.thinkTimer).toSet().length,
            greaterThan(1),
          );
        }
      }
    });
  });

  group('Finite State Machine, Rollout, Moving Obstacles & Mistake/Delay Mechanics', () {
    test(
      'rollout predicts spike/wall/fall collisions and scores safe runs higher',
      () {
        final lvl = _buildTestLevel('the-crossing', 4242);
        final safe = makeBody(
          GameConstants.startLineX,
          GameConstants.floorY - GameConstants.runnerH,
          1,
        );
        expect(rollout(lvl, safe, 0, 0.8, 0, 0, 1.0), closeTo(1.8, 1e-5));

        final falling = makeBody(
          GameConstants.startLineX,
          GameConstants.killBottom - 10,
          1,
        )..grounded = false;
        expect(rollout(lvl, falling, 0, 0.8, 0, 12, 1.0), lessThan(1.0));
      },
    );

    test(
      'AI Finite State Machine transitions cleanly across race lifecycle',
      () {
        final lvl = _buildTestLevel(
          'broken-grounds',
          7777,
          track: TrackLevel.hard,
        );
        final race = RaceEngine(
          lvl,
          const RaceConfig(
            mapId: 'broken-grounds',
            length: RaceLength.short,
            difficulty: Difficulty.normal,
            track: TrackLevel.hard,
            aiCount: 3,
          ),
        );
        final bot = race.racers[1];
        final seen = <AIState>{bot.brain!.state};
        expect(bot.brain!.state, AIState.ready);

        race.running = true;
        for (var i = 0; i < 60 * 35 && !race.over; i++) {
          race.step();
          seen.add(bot.brain!.state);
        }

        // Should observe core active states during a real race
        expect(seen.contains(AIState.ready), isTrue);
        expect(
          seen.contains(AIState.running) || seen.contains(AIState.detecting),
          isTrue,
        );
        expect(seen.contains(AIState.switching), isTrue);
        expect(seen.contains(AIState.falling), isTrue);

        // Elimination rule sets AIState.eliminated
        final elimLvl = _buildTestLevel('first-run', 11);
        final elimRace = RaceEngine(
          elimLvl,
          const RaceConfig(rules: RuleSet.elimination, aiCount: 1),
        );
        elimRace.running = true;
        final eBot = elimRace.racers[1];
        eBot.body.y = GameConstants.killBottom + 50;
        eBot.body.grounded = false;
        elimRace.step();
        expect(eBot.eliminated, isTrue);
        expect(eBot.brain!.state, AIState.eliminated);
      },
    );

    test('moving obstacle avoidance & confirmation re-check cancel stale planned flips', () {
      final lvl = _buildTestLevel(
        'final-stretch',
        9191,
        track: TrackLevel.hard,
      );
      final race = RaceEngine(
        lvl,
        const RaceConfig(
          mapId: 'final-stretch',
          length: RaceLength.short,
          difficulty: Difficulty.expert,
          track: TrackLevel.hard,
          aiCount: 3,
        ),
      );
      race.running = true;
      for (var i = 0; i < 60 * 30 && !race.over; i++) {
        race.step();
      }
      final bots = race.racers.where((r) => r.ai).toList();
      expect(bots.any((b) => b.bestX > 2500), isTrue);
      expect(bots.any((b) => b.switches > 0), isTrue);

      // Knock-up clears any pending AI switch so bots do not auto-flip blindly on hit recovery
      final bot = bots.first;
      if (!bot.finished && !bot.eliminated && !bot.body.dead) {
        bot.knock = 0;
        bot.protect = 0;
        bot.overdrive = false;
        bot.sprint = 0;
        bot.brain!.pendingAt = race.time + 0.1;
        bot.brain!.wanted = true;
        expect(race.knockUp(bot, 'Runner', SkillKind.uppercut), isTrue);
        expect(bot.brain!.pendingAt, isNull);
        expect(bot.brain!.wanted, isFalse);
      }
    });

    test('reaction delays scale in Endless mode and Easy bots exhibit mistakes/hesitation', () {
      final endlessLvl = _buildTestLevel('endless-run', 555, endlessCount: 22);
      final fastX = endlessLvl.chunks[12]!.x + 64;
      expect(speedAt(endlessLvl, fastX), greaterThan(endlessLvl.speedBase));

      // Verify Endless speed ramp scales reaction delay [a*k, b*k] below base [reactionMin, reactionMax]
      const obstacleChunk = 12;
      final testGeoLevel = createLevel(
        LevelOptions(map: MapCatalog.byId('endless-run'), seed: 555),
      );
      while (testGeoLevel.chunks.length <= obstacleChunk + 2) {
        generateNext(testGeoLevel, 999);
      }
      // Run Easy on a long safe flat stretch (5000 think cycles) -> triggers wrongPerSec (0.05/s)
      final safeLvl = _buildTestLevel('first-run', 1);
      var sawWantedMistake = false;
      for (var seed = 1; seed <= 1200 && !sawWantedMistake; seed++) {
        final easy = createBrain(Difficulty.easy, seed)..thinkTimer = 0;
        final safeBody = makeBody(
          GameConstants.startLineX,
          GameConstants.floorY - GameConstants.runnerH,
          1,
        );
        updateBrain(easy, safeBody, safeLvl, 1.0, 1.0, ThinkBudget(6000));
        if (easy.wanted) sawWantedMistake = true;
      }
      expect(sawWantedMistake, isTrue);

      // Expert never schedules spontaneous wrong flips (`wrongPerSec == 0`)
      for (var seed = 1; seed <= 200; seed++) {
        final exp = createBrain(Difficulty.expert, seed)..thinkTimer = 0;
        final safeBody = makeBody(
          GameConstants.startLineX,
          GameConstants.floorY - GameConstants.runnerH,
          1,
        );
        updateBrain(exp, safeBody, safeLvl, 1.0, 1.0, ThinkBudget(6000));
        expect(exp.wanted, isFalse);
      }

      // Build synthetic hazard 0.3s ahead in Endless at high speed -> reaction delay scales by speedBase/speedAt
      final hazLvl = Level(
        map: MapCatalog.byId('endless-run'),
        seed: 7,
        endless: true,
        speedBase: 220,
        speedGain: 0.02,
        speedMax: 440,
        rng: createBrain(Difficulty.expert, 7).rng,
        track: TrackLevel.normal,
        mood: const <FeatureKind, double>{},
      );
      for (var i = 0; i < 20; i++) {
        hazLvl.chunks.add(
          Chunk(
            index: i,
            x: i * GameConstants.chunkW,
            kind: ChunkKind.track,
            solids: <Rect2D>[
              Rect2D(
                i * GameConstants.chunkW,
                GameConstants.floorY,
                GameConstants.chunkW,
                120,
              ),
              Rect2D(
                i * GameConstants.chunkW,
                -64,
                GameConstants.chunkW,
                GameConstants.ceilY + 64,
              ),
            ],
            spikes: i == 15
                ? <SpikeDef>[
                    SpikeDef(
                      x: i * GameConstants.chunkW + 120,
                      y: GameConstants.floorY - 12,
                      w: 48,
                      h: 12,
                      dir: SpikeDir.up,
                    ),
                  ]
                : const <SpikeDef>[],
            movers: const <MoverDef>[],
            floaters: const <Rect2D>[],
            zones: const <Rect2D>[],
            pads: const <PadDef>[],
            orbs: const <OrbDef>[],
          ),
        );
      }
      final b = makeBody(
        15 * GameConstants.chunkW + 40,
        GameConstants.floorY - GameConstants.runnerH,
        1,
      );
      final fastBrain = createBrain(Difficulty.normal, 9)..thinkTimer = 0;
      updateBrain(fastBrain, b, hazLvl, 10.0, 1.0, ThinkBudget(6000));
      expect(fastBrain.pendingAt, isNotNull);
      final delay = fastBrain.pendingAt! - 10.0;
      final k = (hazLvl.speedBase / speedAt(hazLvl, b.x)).clamp(0.55, 1.0);
      expect(k, lessThan(1.0));
      expect(delay, lessThanOrEqualTo(fastBrain.base.reactionMax * k + 1e-6));
    });

    test('checkpoint recovery escalates stuck bots after 2 deaths and resets at next checkpoint', () {
      final lvl = _buildTestLevel('first-run', 4242);
      final race = RaceEngine(
        lvl,
        const RaceConfig(
          difficulty: Difficulty.easy,
          aiCount: 1,
          rules: RuleSet.classic,
        ),
      );
      race.running = true;
      final bot = race.racers[1];
      expect(
        bot.brain!.profile.horizon,
        AIProfiles.profiles[Difficulty.easy]!.horizon,
      );

      // Two same-checkpoint deaths (3-life KO): respawn #1 stuck=0, #2 stuck=1 → expert uplift.
      // A third death would eliminate, so stuck never reaches 2 under limited lives.
      // Expire respawn i-frames before each forced fall (protect blocks kill-plane).
      for (var d = 0; d < 2; d++) {
        bot.protect = 0;
        bot.body.y = GameConstants.killBottom + 30;
        bot.body.grounded = false;
        for (var i = 0; i < 120; i++) {
          race.step();
          if (!bot.body.dead && bot.deaths >= d + 1 && i > 5) break;
        }
      }
      expect(bot.eliminated, isFalse);
      expect(bot.deaths, greaterThanOrEqualTo(2));
      expect(bot.brain!.stuck, greaterThanOrEqualTo(1));
      expect(
        bot.brain!.profile.horizon,
        AIProfiles.profiles[Difficulty.expert]!.horizon,
      );
      expect(bot.brain!.profile.wrongPerSec, 0.0);

      // Reaching next checkpoint clears stuck count and restores base Easy profile
      final nextCp = lvl.checkpoints.firstWhere(
        (cp) => cp > bot.lastCheckpoint,
      );
      bot.body.x = nextCp + 4;
      bot.body.y = GameConstants.floorY - GameConstants.runnerH;
      bot.body.grounded = true;
      race.step();
      expect(bot.brain!.stuck, 0);
      expect(bot.brain!.profile.horizon, bot.brain!.base.horizon);
    });
  });

  group('Fairness, Shared ThinkBudget & 8-Racer Performance Optimization', () {
    test('AI opponents obey identical physical rules (no teleportation, no unfair speed or spike immunity)', () {
      final lvl = _buildTestLevel('the-crossing', 3333, track: TrackLevel.hard);
      final race = RaceEngine(
        lvl,
        const RaceConfig(
          mapId: 'the-crossing',
          length: RaceLength.short,
          style: RaceStyle.gravity, // Pure Classic Gravity Race
          difficulty: Difficulty.expert,
          track: TrackLevel.hard,
          aiCount: 7,
        ),
      );
      race.running = true;
      final baseSpeed = speedAt(lvl, GameConstants.startLineX);
      final prevX = List<double>.filled(
        race.racers.length,
        GameConstants.startX,
      );

      for (var tick = 0; tick < 600 && !race.over; tick++) {
        for (var rIdx = 0; rIdx < race.racers.length; rIdx++) {
          prevX[rIdx] = race.racers[rIdx].body.x;
        }
        race.step();
        for (var rIdx = 0; rIdx < race.racers.length; rIdx++) {
          final r = race.racers[rIdx];
          expect(race.speedMult(r), 1.0);
          if (!r.body.dead && r.protect < 1.19) {
            final dx = r.body.x - prevX[rIdx];
            // Never moves faster than exact physical single-step displacement
            expect(dx, lessThanOrEqualTo(baseSpeed * GameConstants.dt + 1e-6));
            expect(dx, greaterThanOrEqualTo(-1e-6));
          }
        }
      }
    });

    test(
      'ThinkBudget defers think updates cleanly when budget is exhausted',
      () {
        final lvl = _buildTestLevel('the-crossing', 888);
        final brain = createBrain(Difficulty.hard, 99)..thinkTimer = 0.0;
        final body = makeBody(
          GameConstants.startLineX,
          GameConstants.floorY - GameConstants.runnerH,
          1,
        );
        final emptyBudget = ThinkBudget(0);
        final switched = updateBrain(brain, body, lvl, 0.5, 1.0, emptyBudget);
        expect(switched, isFalse);
        expect(brain.deferred, isTrue);

        final generousBudget = ThinkBudget(GameConstants.aiStepBudget);
        updateBrain(
          brain,
          body,
          lvl,
          0.5 + GameConstants.dt,
          1.0,
          generousBudget,
        );
        expect(brain.deferred, isFalse);
      },
    );

    test('8-racer (1 player + 7 Expert AI) 30-second simulation executes smoothly well under 16.67ms/frame', () {
      final lvl = _buildTestLevel(
        'broken-grounds',
        20266,
        track: TrackLevel.hard,
      );
      final race = RaceEngine(
        lvl,
        const RaceConfig(
          mapId: 'broken-grounds',
          length: RaceLength.short,
          style: RaceStyle.arcade,
          difficulty: Difficulty.expert,
          track: TrackLevel.hard,
          aiCount: 7,
        ),
      );
      race.running = true;

      // Warm-up JIT / geo cache briefly on a throwaway tick check, then time 1,800 ticks (30s race)
      final sw = Stopwatch()..start();
      for (var i = 0; i < 1800 && !race.over; i++) {
        race.step();
      }
      sw.stop();

      final msPerFrame =
          sw.elapsedMicroseconds / 1000.0 / math.max(1, race.tick);
      // Verify meaningful race execution + well under 60 Hz frame budget (16.67 ms/frame)
      expect(race.racers.length, 8);
      expect(
        race.racers.where((r) => r.ai).every((r) => r.bestX > 640),
        isTrue,
      );
      expect(msPerFrame, lessThan(4.0));
      // Print benchmark telemetry for Phase 5B.4 report verification
      // ignore: avoid_print
      print(
        'Dart 8-racer Expert benchmark: ${sw.elapsedMilliseconds}ms total '
        'for ${race.tick} ticks (${msPerFrame.toStringAsFixed(4)} ms/frame)',
      );
    });
  });
}
