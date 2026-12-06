import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/race_engine.dart';
import 'package:lutangai/maps/level.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/physics/physics.dart';
import 'package:lutangai/utilities/difficulty_curve.dart';
import 'package:lutangai/utilities/rng.dart';

Difficulty _diffFrom(String s) => Difficulty.values.byName(s);
TrackLevel _trackFrom(String s) => TrackLevel.values.byName(s);
RaceLength _lenFrom(String s) => switch (s) {
  'short' => RaceLength.short,
  'long' => RaceLength.long,
  _ => RaceLength.standard,
};
RuleSet _ruleFrom(String s) => RuleSet.values.byName(s);
RaceStyle _styleFrom(String s) =>
    s == 'gravity' ? RaceStyle.gravity : RaceStyle.arcade;
GameMode _modeFrom(String s) => GameMode.values.byName(s);

String _causeStr(DeathCause c) => c == DeathCause.none ? '' : c.name;

void _expectBodyClose(
  BodyState actual,
  Map<String, dynamic> expected, {
  String label = '',
}) {
  expect(
    actual.x,
    closeTo((expected['x'] as num).toDouble(), 1e-6),
    reason: '$label x',
  );
  expect(
    actual.y,
    closeTo((expected['y'] as num).toDouble(), 1e-6),
    reason: '$label y',
  );
  expect(
    actual.vy,
    closeTo((expected['vy'] as num).toDouble(), 1e-6),
    reason: '$label vy',
  );
  expect(actual.g, expected['g'] as int, reason: '$label g');
  expect(
    actual.grounded,
    expected['grounded'] as bool,
    reason: '$label grounded',
  );
  expect(
    actual.airSwitch,
    expected['airSwitch'] as bool,
    reason: '$label airSwitch',
  );
  expect(actual.blocked, expected['blocked'] as bool, reason: '$label blocked');
  expect(
    actual.blockedTime,
    closeTo((expected['blockedTime'] as num).toDouble(), 1e-6),
    reason: '$label blockedTime',
  );
  expect(actual.dead, expected['dead'] as bool, reason: '$label dead');
  expect(
    _causeStr(actual.cause),
    expected['cause'] as String,
    reason: '$label cause',
  );
  expect(actual.landed, expected['landed'] as bool, reason: '$label landed');
  expect(
    actual.zoneX,
    closeTo((expected['zoneX'] as num).toDouble(), 1e-6),
    reason: '$label zoneX',
  );
  expect(actual.zoned, expected['zoned'] as bool, reason: '$label zoned');
}

void main() {
  final file = File('test/parity/ts_golden_vectors.json');
  final golden = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;

  group('TypeScript Parity — Physics (physics.ts)', () {
    final phys = golden['physics'] as Map<String, dynamic>;

    test('moverY and spikeCycle match TypeScript outputs', () {
      const m = MoverDef(
        x: 200,
        w: 48,
        h: 16,
        baseY: 120,
        amp: 44,
        period: 2.2,
        phase: 0.7,
      );
      final tsMover = phys['moverSamples'] as List<dynamic>;
      const times = <double>[0, 0.25, 0.75, 1.5];
      for (var i = 0; i < times.length; i++) {
        expect(
          moverY(m, times[i]),
          closeTo((tsMover[i] as num).toDouble(), 1e-9),
        );
      }

      const sp = SpikeDef(
        x: 300,
        y: GameConstants.floorY - 12,
        w: 32,
        h: 12,
        dir: SpikeDir.up,
        period: 2.6,
        phase: 0.4,
      );
      final tsSpikes = phys['spikeSamples'] as List<dynamic>;
      const sTimes = <double>[0, 0.5, 1.3, 2.0, 2.7];
      for (var i = 0; i < sTimes.length; i++) {
        final got = spikeCycle(sp, sTimes[i]);
        final exp = tsSpikes[i] as Map<String, dynamic>;
        expect(got.u, closeTo((exp['u'] as num).toDouble(), 1e-9));
        expect(got.out, exp['out'] as bool);
      }
    });

    test('floor -> ceiling -> mid-air -> floor switching matches TypeScript step-for-step', () {
      const flatGeo = Geo(
        solids: <Rect2D>[
          Rect2D(0, GameConstants.floorY, 2000, 120),
          Rect2D(0, -64, 2000, GameConstants.ceilY + 64),
        ],
        spikes: <SpikeDef>[],
        movers: <MoverDef>[],
      );
      final b = makeBody(100, GameConstants.floorY - GameConstants.runnerH, 1);
      final trace = phys['switchTrace'] as List<dynamic>;
      final wantSteps = {
        for (final row in trace)
          (row as Map<String, dynamic>)['step'] as int: row,
      };
      for (var i = 0; i < 60; i++) {
        if (i == 5 || i == 15 || i == 35) doSwitch(b);
        stepBody(b, flatGeo, i * GameConstants.dt, 240, false);
        if (wantSteps.containsKey(i)) {
          _expectBodyClose(b, wantSteps[i]!, label: 'switch step $i');
        }
      }
    });

    test('spike, fall, wall-trap, and mover-ride match TypeScript', () {
      const spikeGeo = Geo(
        solids: <Rect2D>[Rect2D(0, GameConstants.floorY, 2000, 120)],
        spikes: <SpikeDef>[
          SpikeDef(
            x: 180,
            y: GameConstants.floorY - 12,
            w: 32,
            h: 12,
            dir: SpikeDir.up,
          ),
        ],
        movers: <MoverDef>[],
      );
      final bSpike = makeBody(
        100,
        GameConstants.floorY - GameConstants.runnerH,
        1,
      );
      var spikeKillStep = -1;
      for (var i = 0; i < 120; i++) {
        stepBody(bSpike, spikeGeo, i * GameConstants.dt, 240, false);
        if (bSpike.dead && spikeKillStep < 0) {
          spikeKillStep = i;
          break;
        }
      }
      expect(spikeKillStep, phys['spikeKillStep'] as int);
      _expectBodyClose(
        bSpike,
        phys['spikeKillBody'] as Map<String, dynamic>,
        label: 'spikeKill',
      );

      const fallGeo = Geo(
        solids: <Rect2D>[],
        spikes: <SpikeDef>[],
        movers: <MoverDef>[],
      );
      final bFall = makeBody(
        100,
        GameConstants.floorY - GameConstants.runnerH,
        1,
      );
      var fallKillStep = -1;
      for (var i = 0; i < 120; i++) {
        stepBody(bFall, fallGeo, i * GameConstants.dt, 240, false);
        if (bFall.dead && fallKillStep < 0) {
          fallKillStep = i;
          break;
        }
      }
      expect(fallKillStep, phys['fallKillStep'] as int);
      _expectBodyClose(
        bFall,
        phys['fallKillBody'] as Map<String, dynamic>,
        label: 'fallKill',
      );

      const wallGeo = Geo(
        solids: <Rect2D>[
          Rect2D(0, GameConstants.floorY, 500, 120),
          Rect2D(140, 0, 64, GameConstants.floorY),
        ],
        spikes: <SpikeDef>[],
        movers: <MoverDef>[],
      );
      final bWall = makeBody(
        100,
        GameConstants.floorY - GameConstants.runnerH,
        1,
      );
      var wallKillStep = -1;
      for (var i = 0; i < 240; i++) {
        stepBody(bWall, wallGeo, i * GameConstants.dt, 240, false);
        if (bWall.dead && wallKillStep < 0) {
          wallKillStep = i;
          break;
        }
      }
      expect(wallKillStep, phys['wallKillStep'] as int);
      _expectBodyClose(
        bWall,
        phys['wallKillBody'] as Map<String, dynamic>,
        label: 'wallKill',
      );

      const mDef = MoverDef(
        x: 140,
        w: 96,
        h: 16,
        baseY: 200,
        amp: 40,
        period: 2.0,
        phase: 0.3,
      );
      const moverGeo = Geo(
        solids: <Rect2D>[],
        spikes: <SpikeDef>[],
        movers: <MoverDef>[mDef],
      );
      final bMover = makeBody(150, moverY(mDef, 0) - GameConstants.runnerH, 1);
      final mTrace = phys['moverTrace'] as List<dynamic>;
      final wantMover = {
        for (final row in mTrace)
          (row as Map<String, dynamic>)['step'] as int: row,
      };
      for (var i = 0; i < 45; i++) {
        stepBody(bMover, moverGeo, i * GameConstants.dt, 120, false);
        if (wantMover.containsKey(i)) {
          _expectBodyClose(bMover, wantMover[i]!, label: 'mover step $i');
        }
      }
    });
  });

  group('TypeScript Parity — Procedural Levels (level.ts)', () {
    final tsLevels = golden['levels'] as List<dynamic>;
    for (final raw in tsLevels) {
      final entry = raw as Map<String, dynamic>;
      final opts = entry['opts'] as Map<String, dynamic>;
      final mapId = opts['mapId'] as String;
      final seed = opts['seed'] as int;
      final track = _trackFrom(opts['track'] as String);
      final scaleOrCount = (opts['scaleOrCount'] as num).toDouble();

      test(
        'level "$mapId" seed=$seed track=${track.name} matches TS chunk-for-chunk',
        () {
          final map = MapCatalog.byId(mapId);
          final lvl = createLevel(
            LevelOptions(
              map: map,
              seed: seed,
              track: track,
              lengthScale: map.endless ? 1.0 : scaleOrCount,
            ),
          );
          final count = map.endless
              ? scaleOrCount.toInt()
              : totalChunks(lvl, scaleOrCount);
          expect(count, entry['count'] as int);
          if (map.endless) {
            while (lvl.chunks.length < count) {
              if (!generateNext(lvl, count)) break;
            }
          } else {
            while (generateNext(lvl, count)) {}
          }
          expect(
            lvl.finishX,
            entry['finishX'] == null
                ? null
                : closeTo((entry['finishX'] as num).toDouble(), 1e-6),
          );
          final tsCps = (entry['checkpoints'] as List<dynamic>)
              .map((e) => (e as num).toDouble())
              .toList();
          expect(lvl.checkpoints.length, tsCps.length);
          for (var i = 0; i < tsCps.length; i++) {
            expect(lvl.checkpoints[i], closeTo(tsCps[i], 1e-6));
          }

          final tsSpeeds = entry['speeds'] as List<dynamic>;
          const xs = <double>[128, 1280, 3200, 6400];
          for (var i = 0; i < xs.length; i++) {
            expect(
              speedAt(lvl, xs[i]),
              closeTo((tsSpeeds[i] as num).toDouble(), 1e-6),
              reason: '$mapId speedAt(${xs[i]})',
            );
          }

          final tsChunks = entry['chunks'] as List<dynamic>;
          expect(lvl.chunks.length, tsChunks.length);
          for (var i = 0; i < tsChunks.length; i++) {
            final c = lvl.chunks[i]!;
            final tc = tsChunks[i] as Map<String, dynamic>;
            expect(
              c.index,
              tc['index'] as int,
              reason: '$mapId chunk $i index',
            );
            expect(c.kind.name, tc['kind'], reason: '$mapId chunk $i kind');
            expect(
              c.x,
              closeTo((tc['x'] as num).toDouble(), 1e-6),
              reason: '$mapId chunk $i x',
            );
            expect(
              c.solids.length,
              (tc['solids'] as List).length,
              reason: '$mapId chunk $i solids.length',
            );
            expect(
              c.spikes.length,
              (tc['spikes'] as List).length,
              reason: '$mapId chunk $i spikes.length',
            );
            expect(
              c.movers.length,
              (tc['movers'] as List).length,
              reason: '$mapId chunk $i movers.length',
            );
            expect(
              c.zones.length,
              (tc['zones'] as List).length,
              reason: '$mapId chunk $i zones.length',
            );
            expect(
              c.pads.length,
              (tc['pads'] as List).length,
              reason: '$mapId chunk $i pads.length',
            );
            expect(
              c.orbs.length,
              (tc['orbs'] as List).length,
              reason: '$mapId chunk $i orbs.length',
            );
            for (var j = 0; j < c.solids.length; j++) {
              final s = c.solids[j];
              final ts = (tc['solids'] as List)[j] as Map<String, dynamic>;
              expect(s.x, closeTo((ts['x'] as num).toDouble(), 1e-6));
              expect(s.y, closeTo((ts['y'] as num).toDouble(), 1e-6));
              expect(s.w, closeTo((ts['w'] as num).toDouble(), 1e-6));
              expect(s.h, closeTo((ts['h'] as num).toDouble(), 1e-6));
            }
            for (var j = 0; j < c.pads.length; j++) {
              final p = c.pads[j];
              final tp = (tc['pads'] as List)[j] as Map<String, dynamic>;
              expect(p.x, closeTo((tp['x'] as num).toDouble(), 1e-6));
              expect(p.g, tp['g'] as int);
            }
            for (var j = 0; j < c.orbs.length; j++) {
              final o = c.orbs[j];
              final to = (tc['orbs'] as List)[j] as Map<String, dynamic>;
              expect(o.x, closeTo((to['x'] as num).toDouble(), 1e-6));
              expect(o.y, closeTo((to['y'] as num).toDouble(), 1e-6));
            }
          }
        },
      );
    }
  });

  group(
    'TypeScript Parity — Multi-Racer Simulation & AI (race.ts + ai.ts)',
    () {
      final tsRaces = golden['races'] as Map<String, dynamic>;
      final scripts =
          <
            String,
            ({List<int> flips, List<int> sprints, List<int> skills, int ticks})
          >{
            'classicPure': (
              flips: <int>[40, 120, 210, 310, 420],
              sprints: <int>[150],
              skills: <int>[200],
              ticks: 900,
            ),
            'arcadeAction': (
              flips: <int>[30, 90, 150, 220, 300, 380, 460],
              sprints: <int>[180, 400],
              skills: <int>[250, 550],
              ticks: 900,
            ),
            'elimination': (
              flips: <int>[50, 140, 260],
              sprints: <int>[],
              skills: <int>[],
              ticks: 900,
            ),
            'knockout': (
              flips: <int>[45, 160, 310, 500],
              sprints: <int>[],
              skills: <int>[],
              ticks: 1500,
            ),
            'chase': (
              flips: <int>[35, 110],
              sprints: <int>[],
              skills: <int>[],
              ticks: 900,
            ),
          };

      for (final name in tsRaces.keys) {
        test('RaceEngine "$name" matches TypeScript Race simulation', () {
          final tsCase = tsRaces[name] as Map<String, dynamic>;
          final tsCfg = tsCase['cfg'] as Map<String, dynamic>;
          final seed = tsCase['seed'] as int;
          final cfg = RaceConfig(
            mode: _modeFrom(tsCfg['mode'] as String),
            mapId: tsCfg['mapId'] as String,
            length: _lenFrom(tsCfg['length'] as String),
            rules: _ruleFrom(tsCfg['rules'] as String),
            style: _styleFrom(tsCfg['style'] as String),
            skills: tsCfg['skills'] as bool,
            difficulty: _diffFrom(tsCfg['difficulty'] as String),
            track: _trackFrom(tsCfg['track'] as String),
            aiCount: tsCfg['aiCount'] as int,
          );
          final map = MapCatalog.byId(cfg.mapId);
          final lvl = createLevel(
            LevelOptions(
              map: map,
              seed: seed,
              track: cfg.track,
              lengthScale: cfg.length.scale,
            ),
          );
          final total = map.endless ? 14 : totalChunks(lvl, cfg.length.scale);
          if (map.endless) {
            while (lvl.chunks.length < total) {
              if (!generateNext(lvl, total)) break;
            }
          } else {
            while (generateNext(lvl, total)) {}
          }
          final race = RaceEngine(lvl, cfg);
          race.running = true;

          final sc = scripts[name]!;
          final snaps = tsCase['snapshots'] as List<dynamic>;
          final snapMap = {
            for (final s in snaps)
              (s as Map<String, dynamic>)['tick'] as int: s,
          };

          for (var i = 0; i < sc.ticks; i++) {
            if (sc.flips.contains(i)) race.switchPlayer();
            if (sc.sprints.contains(i)) race.sprintPlayer();
            if (sc.skills.contains(i)) race.castPlayer();
            race.step();

            final tick = i + 1;
            if (snapMap.containsKey(tick)) {
              final exp = snapMap[tick]!;
              expect(
                race.time,
                closeTo((exp['time'] as num).toDouble(), 1e-6),
                reason: '$name tick $tick time',
              );
              expect(
                race.over,
                exp['over'] as bool,
                reason: '$name tick $tick over',
              );
              if (exp['chaseX'] == null) {
                expect(race.chaseX, isNull);
              } else {
                expect(
                  race.chaseX,
                  closeTo((exp['chaseX'] as num).toDouble(), 1e-5),
                  reason: '$name tick $tick chaseX',
                );
              }
              expect(
                race.finishOrder.map((r) => r.id).toList(),
                (exp['finishOrder'] as List).cast<String>(),
                reason: '$name tick $tick finishOrder',
              );
              expect(
                race.ranking().map((r) => r.id).toList(),
                (exp['ranking'] as List).cast<String>(),
                reason: '$name tick $tick ranking',
              );
              final expRacers = exp['racers'] as List<dynamic>;
              expect(race.racers.length, expRacers.length);
              for (var rIdx = 0; rIdx < expRacers.length; rIdx++) {
                final r = race.racers[rIdx];
                final er = expRacers[rIdx] as Map<String, dynamic>;
                expect(r.id, er['id']);
                expect(
                  r.body.x,
                  closeTo((er['x'] as num).toDouble(), 1e-4),
                  reason: '$name t=$tick ${r.id} x',
                );
                expect(
                  r.body.y,
                  closeTo((er['y'] as num).toDouble(), 1e-4),
                  reason: '$name t=$tick ${r.id} y',
                );
                expect(
                  r.body.g,
                  er['g'] as int,
                  reason: '$name t=$tick ${r.id} g',
                );
                expect(
                  r.switches,
                  er['switches'] as int,
                  reason: '$name t=$tick ${r.id} switches',
                );
                expect(
                  r.deaths,
                  er['deaths'] as int,
                  reason: '$name t=$tick ${r.id} deaths',
                );
                expect(
                  r.perfects,
                  er['perfects'] as int,
                  reason: '$name t=$tick ${r.id} perfects',
                );
                expect(
                  r.meter,
                  closeTo((er['meter'] as num).toDouble(), 1e-5),
                  reason: '$name t=$tick ${r.id} meter',
                );
                expect(
                  r.eliminated,
                  er['eliminated'] as bool,
                  reason: '$name t=$tick ${r.id} eliminated',
                );
                expect(
                  r.finished,
                  er['finished'] as bool,
                  reason: '$name t=$tick ${r.id} finished',
                );
              }
            }
            if (race.over) break;
          }
        });
      }
    },
  );

  group('TypeScript Parity — 8-Racer AI Across All 4 Difficulties & Moving Obstacles', () {
    final aiGolden = jsonDecode(
      File('test/parity/ts_ai_golden.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final byDiff = aiGolden['byDifficulty'] as Map<String, dynamic>;

    for (final diffName in <String>['easy', 'normal', 'hard', 'expert']) {
      test(
        '8-racer (1 human + 7 $diffName AI) matches TypeScript decisions, states, and positions',
        () {
          final exp = byDiff[diffName] as Map<String, dynamic>;
          final seed = exp['seed'] as int;
          final diff = _diffFrom(diffName);
          final cfg = RaceConfig(
            mode: GameMode.solo,
            mapId: 'broken-grounds',
            length: RaceLength.short,
            rules: RuleSet.classic,
            style: RaceStyle.arcade,
            skills: true,
            difficulty: diff,
            track: TrackLevel.normal,
            aiCount: 7,
          );
          final map = MapCatalog.byId(cfg.mapId);
          final lvl = createLevel(
            LevelOptions(
              map: map,
              seed: seed,
              track: cfg.track,
              lengthScale: cfg.length.scale,
            ),
          );
          final total = totalChunks(lvl, cfg.length.scale);
          while (generateNext(lvl, total)) {}

          final race = RaceEngine(lvl, cfg);
          race.running = true;
          final sw = Stopwatch()..start();
          final transitions = <Map<String, dynamic>>[];
          var prevState = race.racers[1].brain!.state;
          for (var i = 0; i < 1800 && !race.over; i++) {
            race.step();
            final curState = race.racers[1].brain!.state;
            if (curState != prevState && transitions.length < 40) {
              transitions.add(<String, dynamic>{
                'tick': i + 1,
                'state': curState.name,
              });
              prevState = curState;
            }
          }
          sw.stop();

          expect(race.tick, exp['ticksRun'] as int);
          final expBots = exp['bots'] as List<dynamic>;
          final gotBots = race.racers.where((r) => r.ai).toList();
          expect(gotBots.length, 7);
          for (var i = 0; i < 7; i++) {
            final b = gotBots[i];
            final eb = expBots[i] as Map<String, dynamic>;
            expect(b.id, eb['id']);
            expect(b.body.x, closeTo((eb['x'] as num).toDouble(), 1e-4));
            expect(b.body.y, closeTo((eb['y'] as num).toDouble(), 1e-4));
            expect(b.switches, eb['switches'] as int);
            expect(b.deaths, eb['deaths'] as int);
            expect(b.finished, eb['finished'] as bool);
          }

          final expTransitions = exp['stateTransitions'] as List<dynamic>;
          expect(transitions.length, expTransitions.length);
          for (var i = 0; i < transitions.length; i++) {
            final gotT = transitions[i];
            final expT = expTransitions[i] as Map<String, dynamic>;
            expect(gotT['tick'], expT['tick'] as int);
            expect(
              (gotT['state'] as String).toLowerCase(),
              (expT['state'] as String).toLowerCase(),
            );
          }

          // ignore: avoid_print
          print(
            'Parity [$diffName 8-racer]: Dart=${sw.elapsedMilliseconds}ms vs TS=${exp['elapsedMs']}ms (${race.tick} ticks)',
          );
        },
      );
    }

    test('8-racer Expert on Hard moving-obstacle track matches TypeScript bot outcomes', () {
      final exp = aiGolden['moverHard8Racers'] as Map<String, dynamic>;
      final seed = exp['seed'] as int;
      const cfg = RaceConfig(
        mode: GameMode.solo,
        mapId: 'final-stretch',
        length: RaceLength.short,
        rules: RuleSet.classic,
        style: RaceStyle.arcade,
        skills: true,
        difficulty: Difficulty.expert,
        track: TrackLevel.hard,
        aiCount: 7,
      );
      final map = MapCatalog.byId(cfg.mapId);
      final lvl = createLevel(
        LevelOptions(
          map: map,
          seed: seed,
          track: cfg.track,
          lengthScale: cfg.length.scale,
        ),
      );
      final total = totalChunks(lvl, cfg.length.scale);
      while (generateNext(lvl, total)) {}

      final race = RaceEngine(lvl, cfg);
      race.running = true;
      final sw = Stopwatch()..start();
      for (var i = 0; i < 1800 && !race.over; i++) {
        race.step();
      }
      sw.stop();

      expect(race.tick, exp['ticksRun'] as int);
      final expBots = exp['bots'] as List<dynamic>;
      final gotBots = race.racers.where((r) => r.ai).toList();
      for (var i = 0; i < 7; i++) {
        final b = gotBots[i];
        final eb = expBots[i] as Map<String, dynamic>;
        expect(b.body.x, closeTo((eb['x'] as num).toDouble(), 1e-4));
        expect(b.switches, eb['switches'] as int);
        expect(b.deaths, eb['deaths'] as int);
        expect(b.finished, eb['finished'] as bool);
      }

      // ignore: avoid_print
      print(
        'Parity [hard movers 8-racer]: Dart=${sw.elapsedMilliseconds}ms vs TS=${exp['elapsedMs']}ms (${race.tick} ticks)',
      );
    });
  });

  group('TypeScript Parity — Phase 5B.5 RNG, Difficulty Curves & All 6 Procedural Maps', () {
    final mapsGolden = jsonDecode(
      File('test/parity/ts_maps_golden.json').readAsStringSync(),
    ) as Map<String, dynamic>;

    test('hashSeed matches TypeScript FNV-1a unsigned 32-bit outputs', () {
      for (final raw in mapsGolden['hashVectors'] as List<dynamic>) {
        final v = raw as Map<String, dynamic>;
        final parts = (v['parts'] as List<dynamic>).cast<Object>();
        expect(hashSeed(parts), v['hash'] as int, reason: 'parts=$parts');
      }
    });

    test('DeterministicRng matches TypeScript Mulberry32 across normal and high-bit seeds', () {
      for (final raw in mapsGolden['rngVectors'] as List<dynamic>) {
        final v = raw as Map<String, dynamic>;
        final seed = v['seed'] as int;
        final rng = DeterministicRng(seed);

        final next12 = (v['next12'] as List<dynamic>).cast<num>();
        for (var i = 0; i < next12.length; i++) {
          expect(
            rng.next(),
            closeTo(next12[i].toDouble(), 1e-15),
            reason: 'seed=$seed next[$i]',
          );
        }

        final ints = (v['ints'] as List<dynamic>).cast<int>();
        for (var i = 0; i < ints.length; i++) {
          expect(rng.nextInt(-3, 19), ints[i], reason: 'seed=$seed int[$i]');
        }

        final ranges = (v['ranges'] as List<dynamic>).cast<num>();
        for (var i = 0; i < ranges.length; i++) {
          expect(
            rng.range(-12.5, 44.25),
            closeTo(ranges[i].toDouble(), 1e-12),
            reason: 'seed=$seed range[$i]',
          );
        }

        final chances = (v['chances'] as List<dynamic>).cast<bool>();
        for (var i = 0; i < chances.length; i++) {
          expect(rng.chance(0.45), chances[i], reason: 'seed=$seed chance[$i]');
        }

        final picks = (v['picks'] as List<dynamic>).cast<String>();
        for (var i = 0; i < picks.length; i++) {
          expect(
            rng.pick(const <String>['a', 'b', 'c', 'd', 'e']),
            picks[i],
            reason: 'seed=$seed pick[$i]',
          );
        }
      }
    });

    test('buildDifficultyCurve matches TypeScript difficultyCurve for all 6 official maps', () {
      for (final raw in mapsGolden['curves'] as List<dynamic>) {
        final entry = raw as Map<String, dynamic>;
        final map = MapCatalog.byId(entry['mapId'] as String);
        final track = _trackFrom(entry['track'] as String);
        final expPoints = entry['points'] as List<dynamic>;
        final got = buildDifficultyCurve(map, track);
        expect(
          got.length,
          expPoints.length,
          reason: '${map.id}/${track.name} length',
        );
        for (var i = 0; i < got.length; i++) {
          final ep = expPoints[i] as Map<String, dynamic>;
          expect(
            got[i].d,
            closeTo((ep['d'] as num).toDouble(), 1e-12),
            reason: '${map.id}/${track.name}[$i].d',
          );
          expect(
            got[i].peak,
            ep['peak'] as bool,
            reason: '${map.id}/${track.name}[$i].peak',
          );
        }
      }
    });

    for (final raw in mapsGolden['levels'] as List<dynamic>) {
      final entry = raw as Map<String, dynamic>;
      final mapId = entry['mapId'] as String;
      final seed = entry['seed'] as int;
      final track = _trackFrom(entry['track'] as String);
      final lengthScale = (entry['lengthScale'] as num).toDouble();

      test(
        'full parity: $mapId seed=$seed track=${track.name} scale=$lengthScale',
        () {
          final map = MapCatalog.byId(mapId);
          final lvl = createLevel(
            LevelOptions(
              map: map,
              seed: seed,
              track: track,
              lengthScale: lengthScale,
            ),
          );
          final count = entry['count'] as int;
          if (!map.endless) {
            expect(totalChunks(lvl, lengthScale), count);
            while (generateNext(lvl, count)) {}
          } else {
            while (lvl.chunks.length < count) {
              expect(generateNext(lvl, count), isTrue);
            }
          }

          expect(
            lvl.finishX,
            entry['finishX'] == null
                ? isNull
                : closeTo((entry['finishX'] as num).toDouble(), 1e-6),
          );

          final speeds = (entry['speeds'] as List<dynamic>).cast<num>();
          const xs = <double>[0, 640, 3200, 12800];
          for (var i = 0; i < xs.length; i++) {
            expect(speedAt(lvl, xs[i]), closeTo(speeds[i].toDouble(), 1e-6));
          }

          if (map.endless) {
            final recycled = recycleChunks(lvl, 18 * GameConstants.chunkW);
            expect(recycled, entry['recycled'] as int);
            expect(lvl.recycledTo, entry['recycledTo'] as int);
            expect(liveChunks(lvl), entry['liveAfterRecycle'] as int);
          }

          final tsChunks = entry['chunks'] as List<dynamic>;
          expect(lvl.chunks.length, tsChunks.length);
          for (var i = 0; i < tsChunks.length; i++) {
            final tcRaw = tsChunks[i];
            if (tcRaw == null) {
              expect(lvl.chunks[i], isNull, reason: '$mapId[$i] recycled null');
              continue;
            }
            final c = lvl.chunks[i]!;
            final tc = tcRaw as Map<String, dynamic>;
            expect(c.index, tc['index'] as int);
            expect(c.x, closeTo((tc['x'] as num).toDouble(), 1e-6));
            expect(c.kind.name, tc['kind'] as String);
            expect(c.peak, tc['peak'] as bool);
            expect(c.validated, tc['validated'] as bool);

            final tsSolids = tc['solids'] as List<dynamic>;
            expect(
              c.solids.length,
              tsSolids.length,
              reason: '$mapId[$i] solids',
            );
            for (var j = 0; j < c.solids.length; j++) {
              final s = c.solids[j];
              final ts = tsSolids[j] as Map<String, dynamic>;
              expect(s.x, closeTo((ts['x'] as num).toDouble(), 1e-6));
              expect(s.y, closeTo((ts['y'] as num).toDouble(), 1e-6));
              expect(s.w, closeTo((ts['w'] as num).toDouble(), 1e-6));
              expect(s.h, closeTo((ts['h'] as num).toDouble(), 1e-6));
            }

            final tsFloaters = tc['floaters'] as List<dynamic>;
            expect(c.floaters.length, tsFloaters.length);
            for (var j = 0; j < c.floaters.length; j++) {
              final f = c.floaters[j];
              final tf = tsFloaters[j] as Map<String, dynamic>;
              expect(f.x, closeTo((tf['x'] as num).toDouble(), 1e-6));
              expect(f.y, closeTo((tf['y'] as num).toDouble(), 1e-6));
              expect(f.w, closeTo((tf['w'] as num).toDouble(), 1e-6));
              expect(f.h, closeTo((tf['h'] as num).toDouble(), 1e-6));
            }

            final tsSpikes = tc['spikes'] as List<dynamic>;
            expect(
              c.spikes.length,
              tsSpikes.length,
              reason: '$mapId[$i] spikes',
            );
            for (var j = 0; j < c.spikes.length; j++) {
              final sp = c.spikes[j];
              final tsp = tsSpikes[j] as Map<String, dynamic>;
              expect(sp.x, closeTo((tsp['x'] as num).toDouble(), 1e-6));
              expect(sp.y, closeTo((tsp['y'] as num).toDouble(), 1e-6));
              expect(sp.w, closeTo((tsp['w'] as num).toDouble(), 1e-6));
              expect(sp.h, closeTo((tsp['h'] as num).toDouble(), 1e-6));
              expect(sp.dir.name, tsp['dir'] as String);
              if (tsp['period'] != null) {
                expect(
                  sp.period,
                  closeTo((tsp['period'] as num).toDouble(), 1e-9),
                );
                expect(
                  sp.phase,
                  closeTo((tsp['phase'] as num).toDouble(), 1e-9),
                );
                expect(
                  sp.onRatio,
                  closeTo((tsp['on'] as num).toDouble(), 1e-9),
                );
              } else {
                expect(sp.period, isNull);
              }
            }

            final tsMovers = tc['movers'] as List<dynamic>;
            expect(
              c.movers.length,
              tsMovers.length,
              reason: '$mapId[$i] movers',
            );
            for (var j = 0; j < c.movers.length; j++) {
              final m = c.movers[j];
              final tm = tsMovers[j] as Map<String, dynamic>;
              expect(m.x, closeTo((tm['x'] as num).toDouble(), 1e-6));
              expect(m.w, closeTo((tm['w'] as num).toDouble(), 1e-6));
              expect(m.h, closeTo((tm['h'] as num).toDouble(), 1e-6));
              expect(m.baseY, closeTo((tm['baseY'] as num).toDouble(), 1e-6));
              expect(m.amp, closeTo((tm['amp'] as num).toDouble(), 1e-6));
              expect(m.period, closeTo((tm['period'] as num).toDouble(), 1e-9));
              expect(m.phase, closeTo((tm['phase'] as num).toDouble(), 1e-9));
            }

            final tsZones = tc['zones'] as List<dynamic>;
            expect(c.zones.length, tsZones.length);
            for (var j = 0; j < c.zones.length; j++) {
              final z = c.zones[j];
              final tz = tsZones[j] as Map<String, dynamic>;
              expect(z.x, closeTo((tz['x'] as num).toDouble(), 1e-6));
              expect(z.y, closeTo((tz['y'] as num).toDouble(), 1e-6));
              expect(z.w, closeTo((tz['w'] as num).toDouble(), 1e-6));
              expect(z.h, closeTo((tz['h'] as num).toDouble(), 1e-6));
            }

            final tsPads = tc['pads'] as List<dynamic>;
            expect(c.pads.length, tsPads.length);
            for (var j = 0; j < c.pads.length; j++) {
              final p = c.pads[j];
              final tp = tsPads[j] as Map<String, dynamic>;
              expect(p.x, closeTo((tp['x'] as num).toDouble(), 1e-6));
              expect(p.w, closeTo((tp['w'] as num).toDouble(), 1e-6));
              expect(p.y, closeTo((tp['y'] as num).toDouble(), 1e-6));
              expect(p.g, tp['g'] as int);
            }

            final tsOrbs = tc['orbs'] as List<dynamic>;
            expect(c.orbs.length, tsOrbs.length);
            for (var j = 0; j < c.orbs.length; j++) {
              final o = c.orbs[j];
              final to = tsOrbs[j] as Map<String, dynamic>;
              expect(o.x, closeTo((to['x'] as num).toDouble(), 1e-6));
              expect(o.y, closeTo((to['y'] as num).toDouble(), 1e-6));
              expect(o.g, to['g'] as int);
            }
          }

          if (!map.endless) {
            final tsCps = (entry['checkpoints'] as List<dynamic>)
                .map((e) => (e as num).toDouble())
                .toList();
            expect(lvl.checkpoints.length, tsCps.length);
            for (var i = 0; i < tsCps.length; i++) {
              expect(lvl.checkpoints[i], closeTo(tsCps[i], 1e-6));
            }
          } else {
            final tsCps = (entry['checkpointsAfterRecycle'] as List<dynamic>)
                .map((e) => (e as num).toDouble())
                .toList();
            expect(lvl.checkpoints.length, tsCps.length);
            for (var i = 0; i < tsCps.length; i++) {
              expect(lvl.checkpoints[i], closeTo(tsCps[i], 1e-6));
            }
          }
        },
      );
    }
  });
}
