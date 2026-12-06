import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/asset_manifest.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/game/race_engine.dart';
import 'package:lutangai/maps/level.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/physics/physics.dart';
import 'package:lutangai/services/storage_service.dart';
import 'package:lutangai/utilities/difficulty_curve.dart';
import 'package:lutangai/utilities/rng.dart';
import 'package:lutangai/utilities/tutorial_lessons.dart';

void main() {
  group('Procedural Level Generator — Phase 5B.5', () {
    test('all 6 official maps & menu preserve approved backdrop assets', () {
      for (final map in MapCatalog.all) {
        final assetPath = LutangaiAssets.mapBackground(map.theme.bgFile);
        expect(
          File(assetPath).existsSync(),
          isTrue,
          reason: 'Missing $assetPath',
        );
      }
      expect(File(LutangaiAssets.menuBackground).existsSync(), isTrue);
    });

    test('multiple reproducible seeds across all 6 maps produce deterministic, randomized, cross-chunk validated tracks', () {
      const seeds = <int>[11, 20261204, 0x80000001];

      for (final map in MapCatalog.all) {
        final signatures = <String>{};

        for (final seed in seeds) {
          final lvlA = createLevel(
            LevelOptions(map: map, seed: seed, track: TrackLevel.normal),
          );
          final lvlB = createLevel(
            LevelOptions(map: map, seed: seed, track: TrackLevel.normal),
          );

          final count = map.endless ? 16 : totalChunks(lvlA, 0.7);
          if (map.endless) {
            while (lvlA.chunks.length < count) {
              expect(generateNext(lvlA, count), isTrue);
              expect(generateNext(lvlB, count), isTrue);
            }
          } else {
            while (generateNext(lvlA, count)) {}
            while (generateNext(lvlB, count)) {}
          }

          // Safe start chunk (index 0)
          final start = lvlA.chunks[0]!;
          expect(start.kind, ChunkKind.start);
          expect(start.spikes, isEmpty);
          expect(start.movers, isEmpty);
          expect(start.zones, isEmpty);
          expect(start.solids.length, 2); // full floor + ceiling

          if (map.endless) {
            expect(lvlA.finishX, isNull);
          } else {
            expect(lvlA.finishX, isNotNull);
            expect(
              lvlA.finishX,
              closeTo(
                count * GameConstants.chunkW + GameConstants.finishLineOffset,
                1e-6,
              ),
            );
            expect(lvlA.chunks[count]!.kind, ChunkKind.finish);
            expect(lvlA.chunks[count + 1]!.kind, ChunkKind.runout);
            expect(lvlA.chunks[count + 1]!.spikes, isEmpty);
          }

          // Exact seed reproducibility + cross-chunk seam validation
          expect(lvlA.chunks.length, lvlB.chunks.length);
          for (var i = 0; i < lvlA.chunks.length; i++) {
            final ca = lvlA.chunks[i]!;
            final cb = lvlB.chunks[i]!;
            expect(ca.validated, isTrue);
            expect(ca.kind, cb.kind);
            expect(ca.solids.length, cb.solids.length);
            expect(ca.spikes.length, cb.spikes.length);
            expect(ca.movers.length, cb.movers.length);
            expect(ca.floaters.length, cb.floaters.length);
            expect(ca.pads.length, cb.pads.length);
            expect(ca.orbs.length, cb.orbs.length);

            if (i > 0 && ca.kind == ChunkKind.track) {
              final prev = lvlA.chunks[i - 1]!;
              final spd = speedAt(lvlA, ca.x + GameConstants.chunkW);
              expect(
                validateChunk(ca, spd),
                isTrue,
                reason: '${map.id} seed=$seed chunk=$i validateChunk',
              );
              expect(
                validateSeam(prev, ca, spd),
                isTrue,
                reason: '${map.id} seed=$seed seam=${i - 1}->$i',
              );
            }
          }

          // Track geometry signature across track chunks differs per seed
          final sig = [
            for (final c in lvlA.chunks.whereType<Chunk>())
              '${c.kind.name}:${c.solids.length}:${c.spikes.length}:${c.movers.length}:${c.floaters.length}',
          ].join(';');
          signatures.add(sig);
        }

        expect(
          signatures.length,
          greaterThan(1),
          reason:
              '${map.id} should generate distinct obstacle layouts across seeds',
        );
      }
    });

    test('obstacle coverage includes floor/ceiling platforms, gaps, static & pop-up spikes, floaters, movers, and flip zones', () {
      var sawGap = false;
      var sawStaticSpike = false;
      var sawPopSpike = false;
      var sawFloater = false;
      var sawMover = false;
      var sawZone = false;
      var sawPad = false;
      var sawOrb = false;

      for (final map in MapCatalog.raceMaps) {
        final lvl = createLevel(
          LevelOptions(map: map, seed: 20261204, track: TrackLevel.insane),
        );
        final count = totalChunks(lvl, 1.0);
        while (generateNext(lvl, count)) {}
        for (final c in lvl.chunks.whereType<Chunk>()) {
          if (c.kind != ChunkKind.track) continue;
          // Gap exists when floor or ceiling doesn't span full 640px across solids
          final floorSpan = c.solids
              .where((s) => s.y >= 180)
              .fold<double>(0.0, (sum, s) => sum + s.w);
          if (floorSpan < GameConstants.chunkW) sawGap = true;
          if (c.spikes.any((s) => s.period == null)) sawStaticSpike = true;
          if (c.spikes.any((s) => s.period != null)) sawPopSpike = true;
          if (c.floaters.isNotEmpty) sawFloater = true;
          if (c.movers.isNotEmpty) sawMover = true;
          if (c.zones.isNotEmpty) sawZone = true;
          if (c.pads.isNotEmpty) sawPad = true;
          if (c.orbs.isNotEmpty) sawOrb = true;
        }
      }

      expect(sawGap, isTrue);
      expect(sawStaticSpike, isTrue);
      expect(sawPopSpike, isTrue);
      expect(sawFloater, isTrue);
      expect(sawMover, isTrue);
      expect(sawZone, isTrue);
      expect(sawPad, isTrue);
      expect(sawOrb, isTrue);
    });

    test(
      'difficulty progression scales across map tiers and section index',
      () {
        final easyMap = MapCatalog.byId('first-run');
        final expertMap = MapCatalog.byId('final-stretch');
        final endlessMap = MapCatalog.byId('endless-run');

        expect(
          tierDifficulty(easyMap, 0),
          lessThan(tierDifficulty(easyMap, easyMap.chunks - 1)),
        );
        expect(
          tierDifficulty(expertMap, 0),
          greaterThan(tierDifficulty(easyMap, easyMap.chunks - 1)),
        );
        expect(
          tierDifficulty(endlessMap, 60),
          greaterThan(tierDifficulty(endlessMap, 5)),
        );
        expect(
          tierDifficulty(endlessMap, 120),
          closeTo(tierDifficulty(endlessMap, 60), 1e-9),
        );

        final curve = buildDifficultyCurve(expertMap, TrackLevel.hard);
        expect(curve.length, expertMap.chunks - 1);
        expect(curve.any((p) => p.peak), isTrue);
      },
    );

    test('validateChunk rejects impossible geometry and safe fallback chunks remain open & validated', () {
      final impossible = Chunk(
        index: 2,
        x: 2 * GameConstants.chunkW,
        kind: ChunkKind.track,
        solids: <Rect2D>[
          Rect2D(
            2 * GameConstants.chunkW,
            GameConstants.floorY,
            GameConstants.chunkW,
            128,
          ),
          Rect2D(
            2 * GameConstants.chunkW,
            -64,
            GameConstants.chunkW,
            GameConstants.ceilY + 64,
          ),
          // Full vertical wall sealing floor to ceiling
          Rect2D(
            2 * GameConstants.chunkW + 200,
            GameConstants.ceilY,
            64,
            GameConstants.floorY - GameConstants.ceilY,
          ),
        ],
        spikes: const <SpikeDef>[],
        movers: const <MoverDef>[],
        floaters: const <Rect2D>[],
        zones: const <Rect2D>[],
        pads: const <PadDef>[],
        orbs: const <OrbDef>[],
      );
      expect(validateChunk(impossible, 240), isFalse);

      // Safe fallback open chunk can be created and validated even after an impossible chunk
      final safe = Chunk(
        index: 3,
        x: 3 * GameConstants.chunkW,
        kind: ChunkKind.safe,
        solids: <Rect2D>[
          Rect2D(
            3 * GameConstants.chunkW,
            GameConstants.floorY,
            GameConstants.chunkW,
            128,
          ),
          Rect2D(
            3 * GameConstants.chunkW,
            -64,
            GameConstants.chunkW,
            GameConstants.ceilY + 64,
          ),
        ],
        spikes: const <SpikeDef>[],
        movers: const <MoverDef>[],
        floaters: const <Rect2D>[],
        zones: const <Rect2D>[],
        pads: const <PadDef>[],
        orbs: const <OrbDef>[],
        validated: true,
      );
      expect(validateChunk(safe, 260), isTrue);
    });

    test('checkpoint recovery restores runner to lastCheckpoint on floor with temporary shield', () {
      final map = MapCatalog.byId('the-crossing');
      final lvl = createLevel(LevelOptions(map: map, seed: 4242));
      final count = totalChunks(lvl, 0.5);
      while (generateNext(lvl, count)) {}

      const cfg = RaceConfig(
        mode: GameMode.solo,
        mapId: 'the-crossing',
        aiCount: 0,
        rules: RuleSet.classic,
      );
      final race = RaceEngine(lvl, cfg);
      race.running = true;

      final p = race.player;
      expect(lvl.checkpoints.length, greaterThan(2));
      final targetCp = lvl.checkpoints[2];
      p.body.x = targetCp + 64;
      p.body.y = GameConstants.floorY - GameConstants.runnerH;
      p.body.g = 1;
      race.step();
      expect(p.lastCheckpoint, closeTo(targetCp, 1e-6));

      // Trigger death and step through respawn timer
      p.body.dead = true;
      p.body.cause = DeathCause.spike;
      p.deaths += 1;
      p.respawnTimer = 1.1;

      for (var i = 0; i < 90 && p.body.dead; i++) {
        race.step();
      }

      expect(p.body.dead, isFalse);
      expect(p.body.x, closeTo(targetCp, 1e-6));
      expect(
        p.body.y,
        closeTo(GameConstants.floorY - GameConstants.runnerH, 1e-6),
      );
      expect(p.body.g, 1);
      expect(p.protect, greaterThan(0.0));
    });

    test('Endless chunk recycling bounds live chunks, geoCache, and old checkpoints across 80 chunks', () {
      final endlessMap = MapCatalog.byId('endless-run');
      final lvl = createLevel(LevelOptions(map: endlessMap, seed: 55555));

      for (var i = 0; i < 80; i++) {
        expect(generateNext(lvl, 999999), isTrue);
        final activeX = math.max(0.0, (i - 3) * GameConstants.chunkW);
        // Warm geoCache on active window
        final geo = geoAt(lvl, activeX);
        expect(geo.solids, isNotEmpty);

        // Recycle behind active camera/racers
        recycleChunks(lvl, math.max(0.0, (i - 4) * GameConstants.chunkW));
      }

      expect(lvl.endless, isTrue);
      expect(lvl.finishX, isNull);
      expect(speedAt(lvl, 25000), greaterThan(speedAt(lvl, 200)));
      expect(liveChunks(lvl), lessThanOrEqualTo(10));
      expect(lvl.cachedGeoCount, lessThanOrEqualTo(12));
      expect(lvl.recycledTo, greaterThan(70));
      expect(lvl.checkpoints.length, lessThan(15));
      expect(lvl.checkpoints.last, greaterThan(70 * GameConstants.chunkW));

      // Active lookup at latest chunk still works seamlessly after recycling
      final liveGeo = geoAt(lvl, 78 * GameConstants.chunkW);
      expect(liveGeo.solids, isNotEmpty);
    });

    test('Authoritative map geometry JSON round-trip and RaceController fallback match local generation', () {
      final map = MapCatalog.byId('split-passage');
      final srcLevel = createLevel(
        LevelOptions(map: map, seed: 9191, track: TrackLevel.hard),
      );
      final count = totalChunks(srcLevel, 0.5);
      while (generateNext(srcLevel, count)) {}

      final exported = exportAuthoritativeGeometry(srcLevel);
      final encoded = jsonEncode(exported.toJson());
      final decoded = AuthoritativeLevelGeometry.fromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );

      final authLevel = createAuthoritativeLevel(decoded);
      expect(authLevel.finishX, srcLevel.finishX);
      expect(authLevel.checkpoints, srcLevel.checkpoints);
      expect(authLevel.chunks.length, srcLevel.chunks.length);

      // Floater object identity is preserved for hazard striping in track_renderer
      for (var i = 0; i < srcLevel.chunks.length; i++) {
        final orig = srcLevel.chunks[i]!;
        final auth = authLevel.chunks[i]!;
        expect(auth.solids.length, orig.solids.length);
        expect(auth.spikes.length, orig.spikes.length);
        expect(auth.movers.length, orig.movers.length);
        for (final fl in auth.floaters) {
          expect(auth.solids.any((s) => identical(s, fl)), isTrue);
        }
      }

      // RaceController initialized from authoritative geometry matches normal simulation
      const cfg = RaceConfig(
        mode: GameMode.solo,
        mapId: 'split-passage',
        length: RaceLength.short,
        track: TrackLevel.hard,
        aiCount: 3,
      );
      final normalCtrl = RaceController(
        config: cfg,
        seed: 9191,
        initialPhaseOverride: RacePhase.racing,
      );
      final authCtrl = RaceController(
        config: cfg,
        seed: 9191,
        initialPhaseOverride: RacePhase.racing,
        authoritativeGeometry: decoded,
      );
      addTearDown(normalCtrl.dispose);
      addTearDown(authCtrl.dispose);

      for (var i = 0; i < 180; i++) {
        normalCtrl.update(1 / 60);
        authCtrl.update(1 / 60);
      }

      expect(
        authCtrl.race.player.body.x,
        closeTo(normalCtrl.race.player.body.x, 1e-6),
      );
      expect(
        authCtrl.liveTickNotifier.value.progress,
        closeTo(normalCtrl.liveTickNotifier.value.progress, 1e-6),
      );
    });

    test('generateMatchSeed never repeats lastSeed and StorageService persists lastSeed', () {
      final storage = StorageService();
      final s1 = generateMatchSeed(lastSeed: null, random: math.Random(1));
      expect(s1, isNonZero);
      storage.saveLastSeed(s1);
      expect(storage.loadLastSeed(), s1);

      final s2 = generateMatchSeed(lastSeed: s1, random: math.Random(1));
      expect(s2, isNonZero);
      expect(s2, isNot(s1));
    });

    test(
      'resumable generateFor produces identical track to one-shot generateNext',
      () {
        final map = MapCatalog.byId('the-crossing');
        final oneShot = createLevel(
          LevelOptions(map: map, seed: 7777, track: TrackLevel.hard),
        );
        final sliced = createLevel(
          LevelOptions(map: map, seed: 7777, track: TrackLevel.hard),
        );
        final total = totalChunks(oneShot, 0.5);
        while (generateNext(oneShot, total)) {}
        while (generateFor(sliced, total, 0.2)) {}

        expect(sliced.chunks.length, oneShot.chunks.length);
        expect(sliced.finishX, oneShot.finishX);
        for (var i = 0; i < oneShot.chunks.length; i++) {
          expect(
            sliced.chunks[i]!.solids.length,
            oneShot.chunks[i]!.solids.length,
          );
          expect(
            sliced.chunks[i]!.spikes.length,
            oneShot.chunks[i]!.spikes.length,
          );
        }
      },
    );

    test('pads never overlap pop-up spikes or flip zones', () {
      final map = MapCatalog.byId('broken-grounds');
      final lvl = createLevel(
        LevelOptions(map: map, seed: 31415, track: TrackLevel.insane),
      );
      final total = totalChunks(lvl, 1.0);
      while (generateNext(lvl, total)) {}

      for (final ch in lvl.chunks) {
        if (ch == null) continue;
        for (final p in ch.pads) {
          for (final sp in ch.spikes) {
            if (sp.period != null) {
              final overlaps = sp.x < p.x + p.w && sp.x + sp.w > p.x;
              expect(overlaps, isFalse);
            }
          }
          for (final z in ch.zones) {
            final overlaps = z.x < p.x + p.w && z.x + z.w > p.x;
            expect(overlaps, isFalse);
          }
        }
      }
    });

    test('Tutorial builds exact forced sections for all 12 lessons', () {
      final map = MapCatalog.byId('first-run');
      final lvl = createLevel(LevelOptions(map: map, seed: 1, tutorial: true));
      final total = totalChunks(lvl);
      while (generateNext(lvl, total)) {}
      expect(
        lvl.forced!.length,
        1 + TutorialLessons.all.fold<int>(0, (s, l) => s + l.sections.length),
      );
      expect(lessonAt(lvl, GameConstants.startLineX), 0);
      expect(lessonAt(lvl, lvl.finishX!), TutorialLessons.all.length - 1);
    });
  });
}
