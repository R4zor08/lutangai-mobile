import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/game/race_engine.dart';
import 'package:lutangai/maps/level.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';

RaceEngine _engine(
  RaceConfig cfg, {
  int seed = 4242,
}) {
  final mapId = cfg.mode == GameMode.tutorial ? 'first-run' : cfg.mapId;
  final lvl = createLevel(
    LevelOptions(
      map: MapCatalog.byId(mapId),
      seed: seed,
      lengthScale: cfg.length.scale,
      tutorial: cfg.mode == GameMode.tutorial,
      track: cfg.track,
    ),
  );
  final total = totalChunks(lvl, cfg.length.scale);
  while (generateNext(lvl, total)) {}
  return RaceEngine(lvl, cfg);
}

void _forceFinish(RaceEngine e, Racer r) {
  final finish = e.level.finishX!;
  r.body.x = finish - 0.5;
  r.body.dead = false;
  r.eliminated = false;
  for (var i = 0; i < 12; i++) {
    e.step();
    if (r.finished) return;
  }
}

void main() {
  group('Finish lifecycle — individual finish ≠ race over', () {
    test('rival finishes first: race keeps running; local finishes 2nd; one FinishEvent each', () {
      final e = _engine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
          rules: RuleSet.classic,
        ),
      );
      e.running = true;
      final finish = e.level.finishX!;
      final ai = e.racers[1];
      final me = e.player;

      // Preserve finish geometry while race is live.
      expect(e.level.finishX, isNotNull);
      expect(
        e.level.chunks.whereType<Chunk>().any((c) => c.kind == ChunkKind.finish),
        isTrue,
      );

      _forceFinish(e, ai);
      expect(ai.finished, isTrue);
      expect(ai.finishTime, isNotNull);
      expect(ai.body.x, finish);
      expect(me.finished, isFalse);
      expect(e.over, isFalse);
      expect(e.running, isTrue);
      expect(e.finishOrder.length, 1);

      // Active local still simulates (x advances) without ending the race.
      me.protect = 2.0;
      me.body.dead = false;
      me.body.x = GameConstants.startX + 80;
      me.body.y = GameConstants.floorY - GameConstants.runnerH;
      me.body.grounded = true;
      me.body.vy = 0;
      final x0 = me.body.x;
      for (var i = 0; i < 45; i++) {
        e.step();
      }
      expect(me.finished, isFalse);
      expect(me.eliminated, isFalse);
      expect(me.body.x, greaterThan(x0));
      expect(e.over, isFalse);

      _forceFinish(e, me);
      expect(me.finished, isTrue);
      expect(e.finishOrder.length, 2);
      expect(e.finishOrder.first.id, ai.id);
      expect(e.finishOrder.last.isPlayer, isTrue);
      expect(e.standings().firstWhere((s) => s.isPlayer).position, 2);
      expect(e.over, isTrue);

      // Duplicate finish attempts do nothing (race already over → step is a no-op).
      final t0 = me.finishTime;
      final orderIds = e.finishOrder.map((r) => r.id).toList();
      me.body.x = finish + 50;
      for (var i = 0; i < 10; i++) {
        e.step();
      }
      expect(me.finishTime, t0);
      expect(e.finishOrder.length, 2);
      expect(e.finishOrder.map((r) => r.id).toList(), orderIds);
      expect(me.finished, isTrue);
    });

    test('player finishes first: race stays open until rival finishes', () {
      final e = _engine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
        ),
      );
      e.running = true;
      final ai = e.racers[1];
      ai.body.x = GameConstants.startX + 40;

      _forceFinish(e, e.player);
      expect(e.player.finished, isTrue);
      expect(e.playerDoneAt, isNotNull);
      expect(e.over, isFalse);
      expect(e.running, isTrue);
      expect(ai.finished, isFalse);

      // AI still gets physics/AI steps.
      final ax0 = ai.body.x;
      for (var i = 0; i < 60; i++) {
        e.step();
      }
      expect(ai.body.x, greaterThan(ax0));
      expect(e.over, isFalse);

      _forceFinish(e, ai);
      expect(e.finishOrder.length, 2);
      expect(e.over, isTrue);
      expect(e.standings().first.isPlayer, isTrue);
    });

    test('8-racer pack: finishes 1st / mid / last without ending early; step cost stable', () {
      final e = _engine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 7,
          difficulty: Difficulty.easy,
          rules: RuleSet.classic,
        ),
      );
      e.running = true;
      expect(e.racers.length, 8);
      final finish = e.level.finishX!;

      // Warmup steps for baseline timing.
      e.player.body.x = finish - 400;
      for (final r in e.racers) {
        if (!r.isPlayer) r.body.x = finish - 500 - e.racers.indexOf(r) * 20;
      }
      final warm = Stopwatch()..start();
      for (var i = 0; i < 120; i++) {
        e.step();
      }
      warm.stop();
      final beforeMs = warm.elapsedMicroseconds / 120.0;

      // Stagger finishes: park everyone far back so only the forced racer crosses.
      final order = <Racer>[
        e.racers[3],
        e.racers[5],
        e.racers[2],
        e.player,
        e.racers[1],
        e.racers[4],
        e.racers[6],
        e.racers[7],
      ];

      final during = <double>[];
      for (var i = 0; i < order.length; i++) {
        for (final other in e.racers) {
          if (other.finished || other.eliminated) continue;
          other.body.x = GameConstants.startX + 30.0 + e.racers.indexOf(other);
          other.body.y = GameConstants.floorY - GameConstants.runnerH;
          other.body.grounded = true;
          other.body.dead = false;
        }
        final r = order[i];
        final sw = Stopwatch()..start();
        _forceFinish(e, r);
        // A few steps while others remain well behind the line.
        for (var s = 0; s < 12; s++) {
          e.step();
        }
        sw.stop();
        during.add(sw.elapsedMicroseconds / 13.0);

        expect(r.finished, isTrue);
        expect(e.finishOrder.length, i + 1);
        expect(e.finishOrder.where((x) => x.id == r.id).length, 1);
        if (i < order.length - 1) {
          expect(e.over, isFalse, reason: 'race must stay open after finish #${i + 1}');
          expect(e.running, isTrue);
        }
      }

      expect(e.over, isTrue);
      expect(e.finishOrder.length, 8);
      expect(e.player.finished, isTrue);
      final playerPos =
          e.standings().firstWhere((s) => s.isPlayer).position;
      expect(playerPos, 4);

      final after = Stopwatch()..start();
      for (var i = 0; i < 60; i++) {
        e.step(); // no-op once over
      }
      after.stop();
      final afterMs = after.elapsedMicroseconds / 60.0;

      final duringMean =
          during.reduce((a, b) => a + b) / during.length;
      // Values are microseconds/step (headless). 16.67ms frame = 16670 µs.
      expect(beforeMs, lessThan(2000));
      expect(duringMean, lessThan(2000));
      expect(afterMs, lessThan(1000));
      // Crossing the line must not blow up step cost vs pre-finish baseline.
      expect(duringMean, lessThan(math.max(50.0, beforeMs * 10)));

      // ignore: avoid_print
      print(
        'Finish perf µs/step: before=${beforeMs.toStringAsFixed(1)} '
        'during=${duringMean.toStringAsFixed(1)} '
        'after=${afterMs.toStringAsFixed(1)}',
      );
    });

    test('Tournament + Tutorial modes keep race open after first finish', () {
      for (final mode in <GameMode>[GameMode.tournament, GameMode.tutorial]) {
        final e = _engine(
          RaceConfig(
            mode: mode,
            mapId: 'first-run',
            length: RaceLength.short,
            aiCount: mode == GameMode.tutorial ? 1 : 3,
            rules: RuleSet.classic,
          ),
        );
        e.running = true;
        _forceFinish(e, e.racers.firstWhere((r) => !r.isPlayer));
        expect(e.over, isFalse);
        expect(e.running, isTrue);
        expect(e.player.finished, isFalse);
        _forceFinish(e, e.player);
        // May still have unfinished AI in tournament.
        if (e.racers.any((r) => !r.finished && !r.eliminated)) {
          expect(e.over, isFalse);
        }
      }
    });

    test('3-life KO preserved alongside finish separation', () {
      final e = _engine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
          rules: RuleSet.classic,
        ),
      );
      e.running = true;
      expect(e.livesLeft(e.player), 3);
      for (var d = 0; d < 2; d++) {
        e.player.protect = 0;
        e.player.body.y = GameConstants.killBottom + 20;
        e.player.body.grounded = false;
        for (var i = 0; i < 100; i++) {
          e.step();
        }
      }
      expect(e.player.deaths, 2);
      expect(e.player.eliminated, isFalse);
      expect(e.livesLeft(e.player), 1);
      expect(e.over, isFalse);
    });

    test('RaceController does not fire onOver until race.over', () {
      var overCalls = 0;
      RaceSummary? last;
      final c = RaceController(
        config: const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
        ),
        seed: 99,
        quality: Quality.medium,
        initialPhaseOverride: RacePhase.racing,
        initialLightsOverride: 4,
        onOver: (s) {
          overCalls++;
          last = s;
        },
      );
      expect(c.level.finishX, isNotNull);

      c.started = true;
      c.race.running = true;
      c.lights = 4;

      final finish = c.level.finishX!;
      final ai = c.race.racers[1];
      ai.body.x = finish - 1;
      ai.body.y = GameConstants.floorY - GameConstants.runnerH;
      ai.body.grounded = true;
      c.race.player.body.x = finish - 400;
      c.race.player.body.y = GameConstants.floorY - GameConstants.runnerH;
      c.race.player.body.grounded = true;

      for (var i = 0; i < 90; i++) {
        c.update(GameConstants.dt);
      }
      expect(ai.finished, isTrue);
      expect(c.race.player.finished, isFalse);
      expect(c.race.over, isFalse);
      expect(overCalls, 0);

      c.race.player.body.x = finish - 1;
      for (var i = 0; i < 120; i++) {
        c.update(GameConstants.dt);
      }
      expect(c.race.player.finished, isTrue);
      expect(c.race.over, isTrue);
      // Auto Final Standings within ~0.12s — no button.
      for (var i = 0; i < 20; i++) {
        c.update(GameConstants.dt);
      }
      expect(overCalls, 1);
      expect(last, isNotNull);
      expect(last!.standings.length, 2);
      expect(last!.standings.every((s) => s.name.isNotEmpty), isTrue);

      c.dispose();
    });

    test('hitstop never freezes remaining racers after a finish', () {
      var overCalls = 0;
      final c = RaceController(
        config: const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
        ),
        seed: 77,
        quality: Quality.medium,
        initialPhaseOverride: RacePhase.racing,
        initialLightsOverride: 4,
        onOver: (_) => overCalls++,
      );
      c.started = true;
      c.race.running = true;
      c.lights = 4;
      final finish = c.level.finishX!;
      final ai = c.race.racers[1];
      final me = c.race.player;

      // AI finishes first.
      ai.body.x = finish - 1;
      ai.body.y = GameConstants.floorY - GameConstants.runnerH;
      ai.body.grounded = true;
      me.body.x = finish - 350;
      me.body.y = GameConstants.floorY - GameConstants.runnerH;
      me.body.grounded = true;
      me.protect = 2.0;

      for (var i = 0; i < 40; i++) {
        c.update(GameConstants.dt);
      }
      expect(ai.finished, isTrue);
      expect(c.race.over, isFalse);

      // Inject hitstop (knock juice) — sim must keep advancing the local.
      c.debugSetHitstop(0.5);
      final x0 = me.body.x;
      for (var i = 0; i < 90; i++) {
        c.update(GameConstants.dt);
      }
      expect(me.body.x, greaterThan(x0));
      expect(c.race.over, isFalse);
      expect(overCalls, 0);

      c.dispose();
    });

    test('stuck-progress detection DNFs frozen rivals; progressing rivals keep racing past 4s', () {
      final e = _engine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
        ),
      );
      e.running = true;
      _forceFinish(e, e.player);
      expect(e.over, isFalse);
      final ai = e.racers[1];
      ai.brain = null;

      // Progressing rival far behind: race must stay open past the old 4s cut.
      ai.body.x = e.level.finishX! - 1400;
      ai.body.y = GameConstants.floorY - GameConstants.runnerH;
      ai.body.grounded = true;
      ai.bestX = ai.body.x;
      final pastOldGrace = (5.0 / GameConstants.dt).ceil();
      for (var i = 0; i < pastOldGrace; i++) {
        e.step();
      }
      expect(ai.finished, isFalse);
      expect(e.over, isFalse, reason: 'progressing AI must not be DNFd at 4s');

      // Freeze progress → stall detector closes the race.
      final stallX = GameConstants.startX + 12.0;
      final stallSteps = (RaceEngine.postDoneStallLimit / GameConstants.dt).ceil() + 10;
      for (var i = 0; i < stallSteps; i++) {
        ai.body.x = stallX;
        ai.bestX = stallX;
        ai.body.y = GameConstants.floorY - GameConstants.runnerH;
        ai.body.grounded = true;
        ai.body.dead = false;
        e.step();
        if (e.over) break;
      }
      expect(e.over, isTrue);
      expect(ai.eliminated || ai.finished, isTrue);
      expect(e.standings().firstWhere((s) => s.isPlayer).finished, isTrue);
      expect(e.standings().firstWhere((s) => s.isPlayer).position, 1);
    });

    test('player KO spectates; race ends when rival finishes', () {
      final e = _engine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
        ),
      );
      e.running = true;
      // Triple-death KO the player.
      for (var d = 0; d < 3; d++) {
        e.player.protect = 0;
        e.player.body.y = GameConstants.killBottom + 20;
        e.player.body.grounded = false;
        e.player.body.dead = false;
        e.player.eliminated = false;
        for (var i = 0; i < 120; i++) {
          e.step();
          if (e.player.eliminated) break;
        }
      }
      expect(e.player.eliminated, isTrue);
      expect(e.playerDoneAt, isNotNull);
      expect(e.over, isFalse);
      final ai = e.racers[1];
      _forceFinish(e, ai);
      expect(ai.finished, isTrue);
      expect(e.over, isTrue);
      final meRow = e.standings().firstWhere((s) => s.isPlayer);
      expect(meRow.eliminated, isTrue);
      expect(e.standings().first.finished, isTrue);
    });
  });
}
