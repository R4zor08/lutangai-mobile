import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/game/race_engine.dart';
import 'package:lutangai/maps/level.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';

/// Instrumented probe: reproduces finish-line lifecycle and prints evidence.
RaceEngine _fullEngine(RaceConfig cfg, {int seed = 4242}) {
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

void _park(Racer r, double x) {
  r.body.x = x;
  r.body.y = GameConstants.floorY - GameConstants.runnerH;
  r.body.grounded = true;
  r.body.dead = false;
  r.eliminated = false;
  r.finished = false;
  r.finishTime = null;
  r.protect = 2.0;
}

void main() {
  group('Finish root-cause probe', () {
    test('EVIDENCE: player finishes 1st — does race stay open long enough for rivals?', () {
      final e = _fullEngine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 3,
          difficulty: Difficulty.easy,
        ),
      );
      e.running = true;
      final finish = e.level.finishX!;
      final me = e.player;
      final rivals = e.racers.where((r) => !r.isPlayer).toList();

      // Player at the line; rivals ~400px behind (several seconds of racing).
      _park(me, finish - 1);
      for (var i = 0; i < rivals.length; i++) {
        _park(rivals[i], finish - 400.0 - i * 40);
      }

      final log = <String>[];
      void snap(String tag) {
        final active = e.racers.where((r) => !r.finished && !r.eliminated).length;
        log.add(
          '[$tag] tick=${e.tick} t=${e.time.toStringAsFixed(3)} '
          'over=${e.over} running=${e.running} active=$active '
          'fin=${e.finishOrder.map((r) => r.name).join(',')} '
          'playerDoneAt=${e.playerDoneAt}',
        );
      }

      // Cross the line.
      for (var i = 0; i < 20 && !me.finished; i++) {
        e.step();
      }
      expect(me.finished, isTrue);
      snap('after_player_finish');

      final tickAtFinish = e.tick;
      final times = <double>[];
      var firstPrematureEndAt = -1.0;

      // Simulate ~8s of post-finish racing and watch for premature end.
      final steps = (8.0 / GameConstants.dt).ceil();
      for (var i = 0; i < steps; i++) {
        final sw = Stopwatch()..start();
        e.step();
        sw.stop();
        times.add(sw.elapsedMicroseconds.toDouble());
        if (e.over && firstPrematureEndAt < 0) {
          firstPrematureEndAt = e.time;
          snap('RACE_ENDED');
          break;
        }
        if (i % 60 == 0) snap('t+${(i * GameConstants.dt).toStringAsFixed(2)}');
      }

      final ticksAdvanced = e.tick - tickAtFinish;
      final rivalsFinished = rivals.where((r) => r.finished).length;
      final rivalsElim = rivals.where((r) => r.eliminated).length;

      // ignore: avoid_print
      print('=== PROBE player-first ===');
      for (final line in log) {
        // ignore: avoid_print
        print(line);
      }
      // ignore: avoid_print
      print(
        'ticksAdvanced=$ticksAdvanced rivalsFinished=$rivalsFinished '
        'rivalsElim=$rivalsElim endAt=$firstPrematureEndAt '
        'meanStepUs=${(times.reduce((a, b) => a + b) / times.length).toStringAsFixed(1)} '
        'maxStepUs=${times.reduce(math.max).toStringAsFixed(1)}',
      );

      // Continuity: ticks must keep advancing after first finish.
      expect(ticksAdvanced, greaterThan(10));

      // ROOT CAUSE CHECK: if race ends before any rival finishes while they
      // still had a clear path, completion is premature.
      if (e.over && rivalsFinished == 0 && rivalsElim == rivals.length) {
        // ignore: avoid_print
        print(
          'ROOT_CAUSE_CONFIRMED: premature DNF of all rivals at '
          't=${firstPrematureEndAt.toStringAsFixed(3)} '
          '(playerDoneAt=${e.playerDoneAt}) — rivals never reached finish.',
        );
      }
    });

    test('EVIDENCE: AI finishes 1st — local continues; ticks advance; no over', () {
      final e = _fullEngine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
        ),
      );
      e.running = true;
      final finish = e.level.finishX!;
      final ai = e.racers[1];
      final me = e.player;
      _park(ai, finish - 1);
      _park(me, finish - 500);

      for (var i = 0; i < 30 && !ai.finished; i++) {
        e.step();
      }
      expect(ai.finished, isTrue);
      expect(e.over, isFalse);

      final tick0 = e.tick;
      final x0 = me.body.x;
      final stepUs = <double>[];
      for (var i = 0; i < 120; i++) {
        final sw = Stopwatch()..start();
        e.step();
        sw.stop();
        stepUs.add(sw.elapsedMicroseconds.toDouble());
      }

      // ignore: avoid_print
      print(
        '=== PROBE ai-first === tickΔ=${e.tick - tick0} '
        'meΔx=${(me.body.x - x0).toStringAsFixed(1)} over=${e.over} '
        'meanUs=${(stepUs.reduce((a, b) => a + b) / stepUs.length).toStringAsFixed(1)} '
        'maxUs=${stepUs.reduce(math.max).toStringAsFixed(1)}',
      );

      expect(e.tick, greaterThan(tick0));
      expect(me.body.x, greaterThan(x0));
      expect(e.over, isFalse);
      expect(me.finished, isFalse);
    });

    test('EVIDENCE: RaceController onOver only after race.over; sim continues post-finish', () {
      var overCalls = 0;
      final finishLogs = <String>[];
      final c = RaceController(
        config: const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 2,
          difficulty: Difficulty.easy,
        ),
        seed: 2026,
        quality: Quality.medium,
        initialPhaseOverride: RacePhase.racing,
        initialLightsOverride: 4,
        onOver: (_) => overCalls++,
      );
      c.started = true;
      c.race.running = true;
      c.lights = 4;
      c.race.debugFinishLog = (msg) => finishLogs.add(msg);

      final finish = c.level.finishX!;
      final ai = c.race.racers[1];
      _park(ai, finish - 1);
      _park(c.race.player, finish - 350);
      for (final r in c.race.racers) {
        if (!r.isPlayer && r != ai) _park(r, finish - 450);
      }

      final tickBefore = c.race.tick;
      for (var i = 0; i < 40; i++) {
        c.update(GameConstants.dt);
      }
      expect(ai.finished, isTrue);
      expect(c.race.over, isFalse);
      expect(overCalls, 0);

      final tickMid = c.race.tick;
      expect(tickMid, greaterThan(tickBefore));

      // Local still advances under hitstop juice.
      c.debugSetHitstop(0.4);
      final x0 = c.race.player.body.x;
      for (var i = 0; i < 60; i++) {
        c.update(GameConstants.dt);
      }
      expect(c.race.player.body.x, greaterThan(x0));
      expect(c.race.over, isFalse);
      expect(overCalls, 0);

      // ignore: avoid_print
      print('=== PROBE controller === logs=${finishLogs.length} tickΔ=${tickMid - tickBefore}');
      for (final l in finishLogs.take(8)) {
        // ignore: avoid_print
        print(l);
      }

      c.dispose();
    });
  });
}
