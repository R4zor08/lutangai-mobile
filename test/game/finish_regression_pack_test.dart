import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/game/race_engine.dart';
import 'package:lutangai/maps/level.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';

RaceEngine _engine(RaceConfig cfg, {int seed = 1001}) {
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
  r.body.y = GameConstants.floorY - GameConstants.runnerH;
  r.body.grounded = true;
  r.body.dead = false;
  r.eliminated = false;
  for (var i = 0; i < 16; i++) {
    e.step();
    if (r.finished) return;
  }
}

void _parkBehind(RaceEngine e, Racer r, double behind) {
  r.body.x = e.level.finishX! - behind;
  r.body.y = GameConstants.floorY - GameConstants.runnerH;
  r.body.grounded = true;
  r.body.dead = false;
  r.protect = 2.0;
  r.bestX = r.body.x;
}

void main() {
  group('Finish regression pack — tick continuity & independent finishes', () {
    for (final field in <int>[2, 4, 6, 8]) {
      test('$field racers: ticks advance after first finish; all can finish', () {
        final e = _engine(
          RaceConfig(
            mapId: 'first-run',
            length: RaceLength.short,
            aiCount: field - 1,
            difficulty: Difficulty.easy,
          ),
          seed: 2000 + field,
        );
        e.running = true;
        expect(e.racers.length, field);
        expect(e.matchState, RaceMatchState.running);

        final order = List<Racer>.from(e.racers);
        // Stagger: force one-by-one while parking others far back.
        final stepUs = <double>[];
        for (var i = 0; i < order.length; i++) {
          for (final other in e.racers) {
            if (other.finished || other.eliminated) continue;
            if (other == order[i]) continue;
            _parkBehind(e, other, 600 + e.racers.indexOf(other) * 30.0);
          }
          final beforeTick = e.tick;
          final sw = Stopwatch()..start();
          _forceFinish(e, order[i]);
          for (var s = 0; s < 20; s++) {
            e.step();
          }
          sw.stop();
          stepUs.add(sw.elapsedMicroseconds / 21.0);

          expect(order[i].finished, isTrue);
          expect(order[i].lifecycle, RacerLifecycle.finished);
          expect(e.finishOrder.length, i + 1);
          expect(e.tick, greaterThan(beforeTick));
          if (i < order.length - 1) {
            expect(e.over, isFalse);
            expect(e.running, isTrue);
            expect(e.matchState, RaceMatchState.running);
            expect(e.activeRacerCount, greaterThan(0));
          }
        }
        expect(e.over, isTrue);
        expect(e.matchState, RaceMatchState.completed);
        expect(e.finishOrder.length, field);
        expect(stepUs.reduce(math.max), lessThan(5000));
      });
    }

    test('local first / mid / last / KO across modes', () {
      for (final mode in <GameMode>[
        GameMode.solo,
        GameMode.tournament,
        GameMode.tutorial,
      ]) {
        // First
        final first = _engine(
          RaceConfig(
            mode: mode,
            mapId: 'first-run',
            length: RaceLength.short,
            aiCount: mode == GameMode.tutorial ? 1 : 3,
          ),
        );
        first.running = true;
        for (final r in first.racers.where((r) => !r.isPlayer)) {
          _parkBehind(first, r, 400);
        }
        _forceFinish(first, first.player);
        expect(first.over, isFalse);
        expect(first.player.lifecycle, RacerLifecycle.finished);
        expect(first.activeRacerCount, greaterThan(0));
        final tick0 = first.tick;
        for (var i = 0; i < 90; i++) {
          first.step();
        }
        expect(first.tick, greaterThan(tick0));
        expect(first.over, isFalse);

        // Mid
        final mid = _engine(
          RaceConfig(
            mode: mode,
            mapId: 'first-run',
            length: RaceLength.short,
            aiCount: mode == GameMode.tutorial ? 1 : 3,
          ),
          seed: 33,
        );
        mid.running = true;
        final rivals = mid.racers.where((r) => !r.isPlayer).toList();
        _forceFinish(mid, rivals.first);
        expect(mid.over, isFalse);
        _forceFinish(mid, mid.player);
        if (rivals.length > 1) {
          expect(mid.over, isFalse);
        }

        // Last (only player left unfinished)
        final last = _engine(
          RaceConfig(
            mode: mode,
            mapId: 'first-run',
            length: RaceLength.short,
            aiCount: 1,
          ),
          seed: 44,
        );
        last.running = true;
        _forceFinish(last, last.racers[1]);
        expect(last.over, isFalse);
        _forceFinish(last, last.player);
        expect(last.over, isTrue);
        expect(last.standings().firstWhere((s) => s.isPlayer).position, 2);
      }

      // KO then rival finishes
      final ko = _engine(
        const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
        ),
      );
      ko.running = true;
      for (var d = 0; d < 3; d++) {
        ko.player.protect = 0;
        ko.player.body.y = GameConstants.killBottom + 20;
        ko.player.body.grounded = false;
        ko.player.body.dead = false;
        for (var i = 0; i < 120; i++) {
          ko.step();
          if (ko.player.eliminated) break;
        }
      }
      expect(ko.player.lifecycle, RacerLifecycle.eliminated);
      expect(ko.over, isFalse);
      _forceFinish(ko, ko.racers[1]);
      expect(ko.over, isTrue);
      expect(ko.standings().firstWhere((s) => s.isPlayer).eliminated, isTrue);
    });

    test('RaceController: finish ≠ over; auto Final Standings once; no spike', () {
      var overCalls = 0;
      RaceSummary? summary;
      final logs = <String>[];
      final c = RaceController(
        config: const RaceConfig(
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 3,
          difficulty: Difficulty.easy,
        ),
        seed: 777,
        quality: Quality.medium,
        initialPhaseOverride: RacePhase.racing,
        initialLightsOverride: 4,
        onOver: (s) {
          overCalls++;
          summary = s;
        },
      );
      c.race.debugFinishLog = logs.add;
      c.started = true;
      c.race.running = true;
      c.lights = 4;

      final finish = c.level.finishX!;
      // AI #1 finishes first.
      final ai = c.race.racers[1];
      ai.body.x = finish - 1;
      ai.body.y = GameConstants.floorY - GameConstants.runnerH;
      ai.body.grounded = true;
      for (final r in c.race.racers) {
        if (r == ai) continue;
        r.body.x = finish - 400 - c.race.racers.indexOf(r) * 20;
        r.body.y = GameConstants.floorY - GameConstants.runnerH;
        r.body.grounded = true;
        r.protect = 2;
      }

      final us = <double>[];
      for (var i = 0; i < 50; i++) {
        final sw = Stopwatch()..start();
        c.update(GameConstants.dt);
        sw.stop();
        us.add(sw.elapsedMicroseconds.toDouble());
      }
      expect(ai.finished, isTrue);
      expect(c.race.over, isFalse);
      expect(overCalls, 0);
      expect(logs.any((l) => l.startsWith('FINISH')), isTrue);

      // Remaining finish.
      for (final r in c.race.racers) {
        if (r.finished || r.eliminated) continue;
        r.body.x = finish - 1;
      }
      for (var i = 0; i < 200; i++) {
        final sw = Stopwatch()..start();
        c.update(GameConstants.dt);
        sw.stop();
        us.add(sw.elapsedMicroseconds.toDouble());
        if (overCalls > 0) break;
      }
      expect(c.race.over, isTrue);
      expect(overCalls, 1);
      expect(summary, isNotNull);
      expect(summary!.standings.length, 4);
      expect(
        summary!.standings.every((s) => s.finished || s.eliminated),
        isTrue,
      );
      final maxUs = us.reduce(math.max);
      // Headless first-frame JIT can spike; flag only pathological stalls (>50ms).
      expect(maxUs, lessThan(50000), reason: 'frame spike ${maxUs}µs');

      c.dispose();
    });
  });
}
