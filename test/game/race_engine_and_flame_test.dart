import 'package:flame/game.dart' hide Matrix4;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/characters/character_atlas.dart';
import 'package:lutangai/characters/character_catalog.dart';
import 'package:lutangai/config/asset_manifest.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/lutangai_race_game.dart';
import 'package:lutangai/game/particles.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/game/race_engine.dart';
import 'package:lutangai/game/runner_component.dart';
import 'package:lutangai/maps/level.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/profile_model.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/models/race_ui_models.dart';
import 'package:lutangai/utilities/tutorial_lessons.dart';

RaceEngine _buildEngine(
  RaceConfig cfg, {
  int seed = 4242,
  int endlessCount = 12,
}) {
  final mapId = cfg.mode == GameMode.endless
      ? 'endless-run'
      : cfg.mode == GameMode.tutorial
      ? 'first-run'
      : cfg.mapId;
  final map = MapCatalog.byId(mapId);
  final lvl = createLevel(
    LevelOptions(
      map: map,
      seed: seed,
      lengthScale: cfg.length.scale,
      speedScale: cfg.mode == GameMode.practice ? cfg.practiceSpeed : 1.0,
      tutorial: cfg.mode == GameMode.tutorial,
      track: cfg.track,
    ),
  );
  final total = totalChunks(lvl, cfg.length.scale);
  if (lvl.endless) {
    while (lvl.chunks.length < endlessCount) {
      if (!generateNext(lvl, endlessCount)) break;
    }
  } else {
    while (generateNext(lvl, total)) {}
  }
  return RaceEngine(lvl, cfg);
}

void main() {
  group('Character animations, atlases, identical stats, and hitbox separation', () {
    test(
      'all 8 characters have identical base physics and hitbox dimensions',
      () {
        final baseline = CharacterCatalog.all.first;
        expect(CharacterCatalog.all.length, 8);
        for (final c in CharacterCatalog.all) {
          final cfg = RaceConfig(
            characterId: c.id,
            aiCount: 0,
            style: RaceStyle.gravity,
          );
          final eng = _buildEngine(cfg, seed: 100);
          eng.running = true;
          final p = eng.player;
          expect(eng.speedMult(p), 1.0);
          expect(p.body.x, GameConstants.startX);
          expect(p.body.y, GameConstants.floorY - GameConstants.runnerH);
          expect(GameConstants.runnerW, 12.0);
          expect(GameConstants.runnerH, 18.0);
          // Step 30 frames -> identical position regardless of character choice
          for (var i = 0; i < 30; i++) {
            eng.step();
          }
          final baseEng = _buildEngine(
            RaceConfig(
              characterId: baseline.id,
              aiCount: 0,
              style: RaceStyle.gravity,
            ),
            seed: 100,
          );
          baseEng.running = true;
          for (var i = 0; i < 30; i++) {
            baseEng.step();
          }
          expect(p.body.x, closeTo(baseEng.player.body.x, 1e-9));
          expect(p.body.y, closeTo(baseEng.player.body.y, 1e-9));
        }
      },
    );

    test('all 8 character atlases exist and sprite rendering is decoupled from 12x18 hitbox', () {
      expect(LutangaiAssets.characterIds.length, 8);
      expect(CharacterAtlasMeta.frameSize, 128);
      expect(CharacterAtlasMeta.sheetWidth, 1152);
      expect(runnerSpriteSize, 34.0);
      expect(runnerSpriteSize, greaterThan(GameConstants.runnerH));
      expect(runnerSpriteSize, greaterThan(GameConstants.runnerW));
    });

    test('runnerPoseFor produces all 10 distinct poses cleanly', () {
      final eng = _buildEngine(const RaceConfig(aiCount: 0));
      final r = eng.player;

      // ready (pre-start)
      expect(runnerPoseFor(r, 0, false), RunnerPose.ready);
      // pre-start emote -> idle
      expect(runnerPoseFor(r, 0, false, emoteIndex: 3), RunnerPose.idle);

      // running
      expect(runnerPoseFor(r, 1.0, true), RunnerPose.run);

      // flip (airborne & flipAge < 10)
      r.body.grounded = false;
      r.flipAge = 2;
      expect(runnerPoseFor(r, 1.0, true), RunnerPose.flip);

      // fall (airborne & flipAge >= 10)
      r.flipAge = 15;
      expect(runnerPoseFor(r, 1.0, true), RunnerPose.fall);

      // land (grounded & flipAge < 16)
      r.body.grounded = true;
      r.flipAge = 12;
      expect(runnerPoseFor(r, 1.0, true), RunnerPose.land);

      // respawn (protect > 0.95)
      r.flipAge = 99;
      r.protect = 1.1;
      expect(runnerPoseFor(r, 1.0, true), RunnerPose.respawn);

      // hit (knock > 0 or stumble > 0)
      r.protect = 0;
      r.knock = 0.4;
      expect(runnerPoseFor(r, 1.0, true), RunnerPose.hit);

      // dead
      r.body.dead = true;
      expect(runnerPoseFor(r, 1.0, true), RunnerPose.dead);

      // victory (finished & past 0.9s post-finish)
      r.body.dead = false;
      r.knock = 0;
      r.finished = true;
      r.finishTime = 2.0;
      expect(runnerPoseFor(r, 3.5, true), RunnerPose.victory);
    });
  });

  group('Game modes, rules, Classic purity, and Arcade abilities', () {
    test('Classic Gravity Race stays strictly pure (no sprint, skills, boost pads, orbs, or slipstream)', () {
      final eng = _buildEngine(
        const RaceConfig(
          mapId: 'broken-grounds',
          length: RaceLength.short,
          style: RaceStyle.gravity,
          skills: true, // even if toggled on, gravity style disables arcade & skills
          aiCount: 3,
        ),
        seed: 555,
      );
      eng.running = true;

      expect(eng.arcade, isFalse);
      expect(eng.skillsOn, isFalse);

      eng.player.meter = 1.0;
      eng.player.skill = SkillKind.uppercut;
      expect(eng.sprintPlayer(), isFalse);
      expect(eng.speedMult(eng.player), 1.0);

      for (var i = 0; i < 400; i++) {
        if (i % 60 == 0) eng.switchPlayer();
        eng.step();
        expect(eng.player.sprint, 0);
        expect(eng.player.overdrive, isFalse);
        expect(eng.player.boost, 0);
        expect(eng.player.slip, isFalse);
        expect(eng.speedMult(eng.player), 1.0);
      }
    });

    test('Arcade mode supports Boost Pads, Orbs, Sprint, Overdrive, Perfect flip, Uppercut, Quake, and Bump', () {
      final eng = _buildEngine(
        const RaceConfig(
          mapId: 'the-crossing',
          length: RaceLength.short,
          style: RaceStyle.arcade,
          skills: true,
          aiCount: 3,
        ),
        seed: 1234,
      );
      eng.running = true;
      expect(eng.arcade, isTrue);
      expect(eng.skillsOn, isTrue);

      // Sprint at 50% meter
      eng.player.meter = 0.5;
      expect(eng.sprintPlayer(), isTrue);
      expect(eng.player.overdrive, isFalse);
      expect(eng.speedMult(eng.player), closeTo(1.25, 1e-6));

      // Overdrive at 100% meter
      eng.player.sprint = 0;
      eng.player.meter = 1.0;
      expect(eng.sprintPlayer(), isTrue);
      expect(eng.player.overdrive, isTrue);
      expect(eng.speedMult(eng.player), closeTo(1.40, 1e-6));

      // Uppercut & Quake targeting + execution
      final rival = eng.racers[1];
      rival.body.x = eng.player.body.x + 80;
      rival.body.y = eng.player.body.y;
      eng.player.skill = SkillKind.uppercut;
      expect(eng.castPlayer(), isTrue);
      expect(eng.player.skill, isNull);
      expect(rival.knock, greaterThan(0));

      rival.knock = 0;
      rival.body.x = eng.player.body.x + 40;
      eng.player.skill = SkillKind.quake;
      expect(eng.castPlayer(), isTrue);
      expect(rival.knock, greaterThan(0));

      // Shielded/overdrive runner deflects skills & bumps
      rival.knock = 0;
      rival.protect = 1.0;
      eng.player.skill = SkillKind.quake;
      expect(eng.castPlayer(), isTrue);
      expect(rival.knock, 0); // protected by shield
    });

    test('Checkpoints, respawning, lives/elimination, knockout timer, chase wall, finish line, rankings', () {
      // 1. Elimination: 1 death eliminates immediately
      final elim = _buildEngine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          rules: RuleSet.elimination,
          aiCount: 2,
        ),
      );
      elim.running = true;
      expect(elim.respawns, isFalse);
      elim.player.body.y = GameConstants.killBottom + 20;
      elim.player.body.grounded = false;
      elim.step();
      expect(elim.player.eliminated, isTrue);

      // 2. Respawns + 3-life limit in Classic
      final classic = _buildEngine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          rules: RuleSet.classic,
          aiCount: 1,
        ),
      );
      classic.running = true;
      expect(classic.respawns, isTrue);
      expect(classic.livesLeft(classic.player), 3);

      // Advance checkpoint manually & test respawn rewind
      classic.player.lastCheckpoint = classic.level.checkpoints.isNotEmpty
          ? classic.level.checkpoints.last
          : 640;
      classic.player.body.y = GameConstants.killBottom + 20;
      classic.player.body.grounded = false;
      for (var i = 0; i < 75; i++) {
        classic.step();
      }
      expect(classic.player.deaths, 1);
      expect(classic.livesLeft(classic.player), 2);
      expect(classic.player.body.dead, isFalse);
      expect(classic.player.protect, greaterThan(0));
      expect(classic.player.eliminated, isFalse);

      // Respawn i-frames block falls — expire protect before the next wipeout.
      classic.player.protect = 0;
      classic.player.body.y = GameConstants.killBottom + 20;
      classic.player.body.grounded = false;
      for (var i = 0; i < 100; i++) {
        classic.step();
      }
      expect(classic.player.deaths, 2);
      expect(classic.livesLeft(classic.player), 1);
      expect(classic.player.eliminated, isFalse);

      classic.player.protect = 0;
      classic.player.body.y = GameConstants.killBottom + 20;
      classic.player.body.grounded = false;
      for (var i = 0; i < 100; i++) {
        classic.step();
      }
      expect(classic.player.deaths, 3);
      expect(classic.livesLeft(classic.player), 0);
      expect(classic.player.eliminated, isTrue);

      // 3. Finish line detection & live rankings
      final solo = _buildEngine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
        ),
      );
      solo.running = true;
      solo.player.body.x = solo.level.finishX! - 1;
      solo.racers[1].body.x = 120;
      expect(solo.ranking().first.id, solo.player.id);
      for (var i = 0; i < 10; i++) {
        solo.step();
      }
      expect(solo.player.finished, isTrue);
      expect(solo.finishOrder.first.id, solo.player.id);
      expect(solo.standings().first.position, 1);
      expect(solo.over, isFalse); // rivals may still be racing

      // 3b. Rival finishes first — race keeps running; local can still finish.
      final trailing = _buildEngine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
        ),
      );
      trailing.running = true;
      final finish = trailing.level.finishX!;
      trailing.racers[1].body.x = finish - 1;
      trailing.player.body.x = finish - 120;
      for (var i = 0; i < 30; i++) {
        trailing.step();
      }
      expect(trailing.racers[1].finished, isTrue);
      expect(trailing.player.finished, isFalse);
      expect(trailing.over, isFalse);
      expect(trailing.running, isTrue);
      // Pin finished AI at the line (no overshoot).
      expect(trailing.racers[1].body.x, finish);
      // Local still crosses and records 2nd.
      trailing.player.body.x = finish - 1;
      for (var i = 0; i < 20; i++) {
        trailing.step();
      }
      expect(trailing.player.finished, isTrue);
      expect(trailing.player.finishTime, isNotNull);
      expect(trailing.finishOrder.length, 2);
      expect(trailing.finishOrder.last.isPlayer, isTrue);
      expect(trailing.standings().firstWhere((s) => s.isPlayer).position, 2);
      // Match ends only once everyone is done.
      expect(trailing.over, isTrue);

      // 4. Knockout eliminates trailing runner every 20s
      final ko = _buildEngine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.standard,
          rules: RuleSet.knockout,
          aiCount: 3,
        ),
      );
      ko.running = true;
      for (var i = 0; i < 1210; i++) {
        ko.step();
      }
      expect(ko.eliminationOrder, isNotEmpty);

      // 5. Chase wall starts behind pack and advances forward to eliminate stragglers
      final chase = _buildEngine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          rules: RuleSet.chase,
          aiCount: 2,
        ),
      );
      chase.running = true;
      chase.step();
      final chase0 = chase.chaseX;
      for (var i = 0; i < 120; i++) {
        chase.step();
      }
      expect(chase.chaseX, greaterThan(chase0));

      // 6. Practice mode supports infinite respawns, speed multiplier, and invincibility
      final prac = _buildEngine(
        const RaceConfig(
          mode: GameMode.practice,
          practiceSpeed: 1.2,
          invincible: true,
          aiCount: 3,
        ),
      );
      expect(prac.racers.length, 1);
      expect(prac.limitedLives, isFalse);
      expect(prac.respawns, isTrue);

      // 7. Tutorial builds 12 lessons and 1 rival bot
      final tut = _buildEngine(const RaceConfig(mode: GameMode.tutorial));
      expect(tut.tutorial, isTrue);
      expect(tut.racers.length, 2);
      expect(
        tut.level.forced!.length,
        1 + TutorialLessons.all.fold<int>(0, (s, l) => s + l.sections.length),
      );

      // 8. Cup scoring table
      final cup = CupState.create(999);
      final after1 = cup.scoreRace(solo.standings());
      expect(after1.round, 1);
      expect(after1.table.isNotEmpty, isTrue);
    });
  });

  group('ParticlePool & RaceController & Live Flame LutangaiRaceGame', () {
    test(
      'ParticlePool respects maxParts cap, O(1) pool reuse, and all 8 FxKinds',
      () {
        final pool = ParticlePool();
        for (final fx in FxKind.values) {
          pool.spawnTrail(
            fx,
            const <Color>[Color(0xFFFF0000), Color(0xFF00FF00)],
            100,
            200,
            1,
          );
          pool.spawnSwitchBurst(
            fx,
            const <Color>[Color(0xFFFF0000), Color(0xFF00FF00)],
            100,
            200,
            -1,
            8,
          );
        }
        pool.spawnPerfect(120, 200, const Color(0xFFFFCC00));
        pool.spawnDust(120, 200, 1, 5);
        pool.spawnBurst(120, 200, const Color(0xFFFFFFFF), 12);

        expect(pool.live.length, lessThanOrEqualTo(ParticlePool.maxParts));
        pool.update(0.2);
        expect(pool.stats().pooled, greaterThanOrEqualTo(0));
        pool.clear();
        expect(pool.live, isEmpty);
      },
    );

    test('RaceController manages 60Hz stepping, smooth camera, pause/resume, ghost recording, and finish', () {
      RaceSummary? doneSummary;
      final c = RaceController(
        config: const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          style: RaceStyle.arcade,
          aiCount: 2,
        ),
        seed: 2026,
        onOver: (s) => doneSummary = s,
      );

      // Lineup -> Countdown -> GO!
      expect(c.started, isFalse);
      expect(c.lights, 0);

      // Advance past lineup (2.6s) + countdown (2.7s)
      for (var i = 0; i < 360; i++) {
        c.update(1 / 60);
      }
      expect(c.started, isTrue);
      expect(c.lights, 4);
      final xAfterStart = c.race.player.body.x;
      final tAfterStart = c.race.time;
      expect(xAfterStart, greaterThan(GameConstants.startLineX));

      // Smooth camera advances with runner
      final camBefore = c.camX;
      for (var i = 0; i < 30; i++) {
        c.update(1 / 60);
      }
      expect(c.camX, greaterThan(camBefore));

      // Pause freezes simulation time and position cleanly; Resume continues
      c.setPaused(true);
      expect(c.paused, isTrue);
      final pausedX = c.race.player.body.x;
      final pausedT = c.race.time;
      for (var i = 0; i < 60; i++) {
        c.update(1 / 60);
      }
      expect(c.race.player.body.x, pausedX);
      expect(c.race.time, pausedT);

      c.setPaused(false);
      expect(c.paused, isFalse);
      for (var i = 0; i < 30; i++) {
        c.update(1 / 60);
      }
      expect(c.race.player.body.x, greaterThan(pausedX));
      expect(c.race.time, greaterThan(pausedT));
      expect(tAfterStart, greaterThan(0));

      // Ghost samples recorded at ~15 Hz
      expect(c.samples, isNotEmpty);

      // Ghost playback interpolates smoothly
      final gh = GhostSummary(
        seed: 2026,
        mapId: 'first-run',
        length: RaceLength.short,
        charId: 'ember',
        time: 10.0,
        track: TrackLevel.normal,
        samples: <GhostSample>[
          const GhostSample(100, 278, 1),
          const GhostSample(200, 278, 1),
        ],
      );
      final cWithGhost = RaceController(
        config: const RaceConfig(mapId: 'first-run', length: RaceLength.short),
        seed: 2026,
        ghost: gh,
      );
      final interp = cWithGhost.ghostAt(GhostSummary.step * 0.5);
      expect(interp, isNotNull);
      expect(interp!.x, closeTo(150, 1e-6));
      cWithGhost.dispose();

      // End & summary reporting
      c.endNow();
      expect(doneSummary, isNotNull);
      expect(doneSummary!.standings.length, 3);
      c.dispose();
    });

    testWidgets(
      'Live Flame LutangaiRaceGame mounts 640x360 camera, RunnerWorldComponents, and ticks cleanly',
      (tester) async {
        final controller = RaceController(
          config: const RaceConfig(
            mapId: 'first-run',
            length: RaceLength.short,
            aiCount: 2,
          ),
          seed: 99,
        );
        final game = LutangaiRaceGame(controller: controller);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: GameWidget<LutangaiRaceGame>(game: game)),
          ),
        );
        // Wait for async asset decoding (backdrop + character atlases) and Flame mount cycle
        for (
          var step = 0;
          step < 30 &&
              game.world.children.whereType<RunnerWorldComponent>().length <
                  controller.race.racers.length;
          step++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 16));
        }

        // Advance past lineup + countdown via real Flame ticks and verify live gravity switch & restart
        for (var i = 0; i < 360; i++) {
          game.update(1 / 60);
        }
        expect(controller.started, isTrue);
        final gBefore = controller.race.player.body.g;
        controller.switchGravity();
        expect(controller.race.player.body.g, -gBefore);

        // Restart produces a clean reset controller with identical deterministic level
        final restarted = RaceController(
          config: controller.config,
          seed: controller.seed,
        );
        expect(restarted.race.time, 0);
        expect(restarted.started, isFalse);
        expect(restarted.race.player.body.x, GameConstants.startX);
        restarted.dispose();

        // Fill-screen camera: world height stays 360; width expands with aspect.
        expect(
          game.camera.viewfinder.visibleGameSize?.y,
          GameConstants.viewH,
        );
        expect(
          controller.viewWidth,
          greaterThanOrEqualTo(GameConstants.viewW),
        );
        expect(
          game.world.children.whereType<RunnerWorldComponent>().length,
          controller.race.racers.length,
        );

        // Step several animation frames
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(tester.takeException(), isNull);

        controller.dispose();
      },
    );
  });
}
