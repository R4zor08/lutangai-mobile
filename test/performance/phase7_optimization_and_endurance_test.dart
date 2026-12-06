import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart' hide Matrix4;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/ai/ai.dart';
import 'package:lutangai/config/asset_manifest.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/core/theme.dart';
import 'package:lutangai/game/lutangai_race_game.dart';
import 'package:lutangai/game/particles.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/game/race_engine.dart';
import 'package:lutangai/game/track_renderer.dart';
import 'package:lutangai/maps/level.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/models/race_ui_models.dart';
import 'package:lutangai/networking/protocol.dart';
import 'package:lutangai/networking/room_controller.dart';
import 'package:lutangai/physics/physics.dart';
import 'package:lutangai/providers/app_providers.dart';
import 'package:lutangai/screens/race_screen.dart';
import 'package:lutangai/services/sprite_cache.dart';
import 'package:lutangai/services/storage_service.dart';
import 'package:lutangai/utilities/color_filters.dart';
import 'package:lutangai/widgets/final_standings_widget.dart';
import 'package:lutangai/widgets/live_race_tracker.dart';
import 'package:lutangai/widgets/race_progress_bar.dart';
import 'package:lutangai/widgets/runner_sprite.dart';

RaceEngine _buildEngine(RaceConfig cfg, {int seed = 7001, int endlessCount = 16}) {
  final mapId = cfg.mode == GameMode.endless ? 'endless-run' : cfg.mapId;
  final map = MapCatalog.byId(mapId);
  final lvl = createLevel(
    LevelOptions(
      map: map,
      seed: seed,
      lengthScale: cfg.length.scale,
      track: cfg.track,
    ),
  );
  if (lvl.endless) {
    while (lvl.chunks.length < endlessCount) {
      if (!generateNext(lvl, endlessCount)) break;
    }
  } else {
    final total = totalChunks(lvl, cfg.length.scale);
    while (generateNext(lvl, total)) {}
  }
  return RaceEngine(lvl, cfg);
}

Future<void> _pumpUntil(
  bool Function() cond, {
  Duration timeout = const Duration(seconds: 6),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!cond()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Timed out waiting for condition');
    }
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 7 Benchmarks: Physics, AI, Rendering & Memory', () {
    test(
      '8-racer (1 player + 7 Expert AI) Hard Arcade simulation meets <16.67ms budget (p95 & mean)',
      () {
        final eng = _buildEngine(
          const RaceConfig(
            mapId: 'broken-grounds',
            length: RaceLength.standard,
            style: RaceStyle.arcade,
            skills: true,
            difficulty: Difficulty.expert,
            track: TrackLevel.hard,
            aiCount: 7,
          ),
          seed: 7070,
        );
        eng.running = true;

        // Warm up JIT + geo caches briefly
        for (var i = 0; i < 60; i++) {
          eng.step();
        }

        final frameUs = <int>[];
        final totalSw = Stopwatch()..start();
        for (var i = 0; i < 2400 && !eng.over; i++) {
          final fSw = Stopwatch()..start();
          eng.step();
          fSw.stop();
          frameUs.add(fSw.elapsedMicroseconds);
        }
        totalSw.stop();

        frameUs.sort();
        final n = frameUs.length;
        final meanMs =
            frameUs.fold<int>(0, (a, b) => a + b) / 1000.0 / math.max(1, n);
        final p95Ms = frameUs[((n - 1) * 0.95).round()] / 1000.0;
        final p99Ms = frameUs[((n - 1) * 0.99).round()] / 1000.0;

        expect(eng.racers.length, 8);
        expect(eng.racers.where((r) => r.ai).every((r) => r.bestX > 640), isTrue);
        expect(meanMs, lessThan(4.0));
        expect(p95Ms, lessThan(16.67));

        // ignore: avoid_print
        print(
          'Phase 7 8-racer Expert sim ($n frames): '
          'mean=${meanMs.toStringAsFixed(3)}ms, '
          'p95=${p95Ms.toStringAsFixed(3)}ms, '
          'p99=${p99Ms.toStringAsFixed(3)}ms',
        );
      },
    );

    test(
      'TrackPictureCache caches static chunks and delivers <16.67ms canvas recording per frame',
      () {
        final lvl = createLevel(
          LevelOptions(
            map: MapCatalog.byId('final-stretch'),
            seed: 4242,
            lengthScale: RaceLength.short.scale,
            track: TrackLevel.hard,
          ),
        );
        final total = totalChunks(lvl, RaceLength.short.scale);
        while (generateNext(lvl, total)) {}

        final cache = TrackPictureCache();
        final pool = ParticlePool();
        for (var i = 0; i < 120; i++) {
          pool.spawnTrail(FxKind.fire, const <Color>[Colors.orange, Colors.yellow], 100.0 + i, 250.0, 1);
        }

        // Measure track-only uncached vs cached picture recording speedup
        final uncachedUs = <int>[];
        for (var f = 0; f < 60; f++) {
          final camX = f * 4.5;
          final rec = ui.PictureRecorder();
          final canvas = Canvas(
            rec,
            const Rect.fromLTWH(0, 0, GameConstants.viewW, GameConstants.viewH),
          );
          final sw = Stopwatch()..start();
          drawLevel(
            canvas,
            lvl,
            camX,
            LevelDrawOptions(t: f / 60.0, quality: Quality.high),
            includeBackground: false,
            worldSpace: true,
          );
          sw.stop();
          rec.endRecording().dispose();
          uncachedUs.add(sw.elapsedMicroseconds);
        }

        final cachedTrackUs = <int>[];
        final fullFrameUs = <int>[];
        for (var f = 0; f < 180; f++) {
          final camX = f * 4.5;
          final recTrack = ui.PictureRecorder();
          final trackCanvas = Canvas(
            recTrack,
            const Rect.fromLTWH(0, 0, GameConstants.viewW, GameConstants.viewH),
          );
          final swT = Stopwatch()..start();
          drawLevel(
            trackCanvas,
            lvl,
            camX,
            LevelDrawOptions(t: f / 60.0, quality: Quality.high),
            includeBackground: false,
            worldSpace: true,
            pictureCache: cache,
          );
          swT.stop();
          recTrack.endRecording().dispose();
          cachedTrackUs.add(swT.elapsedMicroseconds);

          final recFull = ui.PictureRecorder();
          final fullCanvas = Canvas(
            recFull,
            const Rect.fromLTWH(0, 0, GameConstants.viewW, GameConstants.viewH),
          );
          final swF = Stopwatch()..start();
          drawLevel(
            fullCanvas,
            lvl,
            camX,
            LevelDrawOptions(
              t: f / 60.0,
              lights: f < 30 ? 4 : null,
              quality: Quality.high,
              pads: true,
              colourAssist: false,
            ),
            includeBackground: true,
            worldSpace: false,
            pictureCache: cache,
          );
          pool.draw(fullCanvas, camX);
          swF.stop();
          recFull.endRecording().dispose();
          fullFrameUs.add(swF.elapsedMicroseconds);
        }

        expect(cache.hits, greaterThan(600));
        expect(cache.recordings, lessThanOrEqualTo(6));
        expect(cache.length, lessThanOrEqualTo(TrackPictureCache.maxCachedChunks));
        cache.dispose();
        expect(cache.length, 0);

        final uncachedMeanMs =
            uncachedUs.fold<int>(0, (a, b) => a + b) / 1000.0 / uncachedUs.length;
        final cachedTrackMeanMs =
            cachedTrackUs.fold<int>(0, (a, b) => a + b) / 1000.0 / cachedTrackUs.length;
        fullFrameUs.sort();
        final fullMeanMs =
            fullFrameUs.fold<int>(0, (a, b) => a + b) / 1000.0 / fullFrameUs.length;
        final fullP95Ms =
            fullFrameUs[((fullFrameUs.length - 1) * 0.95).round()] / 1000.0;

        expect(cachedTrackMeanMs, lessThan(uncachedMeanMs));
        expect(fullMeanMs, lessThan(16.67));
        expect(fullP95Ms, lessThan(16.67));

        // ignore: avoid_print
        print(
          'Phase 7 TrackPictureCache render: '
          'trackUncached=${uncachedMeanMs.toStringAsFixed(3)}ms -> '
          'trackCached=${cachedTrackMeanMs.toStringAsFixed(3)}ms, '
          'fullFrameMean=${fullMeanMs.toStringAsFixed(3)}ms (p95=${fullP95Ms.toStringAsFixed(3)}ms), '
          'recordings=${cache.recordings}, hits=${cache.hits}',
        );
      },
    );

    test(
      'LutangaiColorFilters & ParticlePool eliminate redundant allocations across bursts',
      () {
        for (final outfit in <String>[
          'classic',
          'shadow',
          'neon',
          'gold',
          'ruby',
          'prism',
          'champion',
        ]) {
          final a = LutangaiColorFilters.forOutfitId(outfit);
          final b = LutangaiColorFilters.forOutfitId(outfit);
          expect(identical(a, b), isTrue, reason: 'Cached filter for $outfit');
        }

        final pool = ParticlePool();
        for (var cycle = 0; cycle < 25; cycle++) {
          for (var i = 0; i < 40; i++) {
            pool.spawnTrail(
              FxKind.values[i % FxKind.values.length],
              const <Color>[Color(0xFFFF6600), Color(0xFFFFCC00)],
              100.0 + i,
              240.0,
              1,
            );
          }
          pool.spawnPerfect(200, 220, Colors.amber);
          pool.spawnBurst(220, 220, Colors.white, 20);
          expect(pool.live.length, lessThanOrEqualTo(ParticlePool.maxParts));
          for (var step = 0; step < 30; step++) {
            pool.update(1 / 30);
          }
        }
        expect(pool.live, isEmpty);
        expect(pool.stats().pooled, lessThanOrEqualTo(ParticlePool.maxParts));
      },
    );

    test(
      'Extended Endless Mode (1,000+ chunks / 30+ simulated min) recycles chunks, caps speed & bounds memory',
      () {
        final ctrl = RaceController(
          config: const RaceConfig(
            mode: GameMode.endless,
            mapId: 'endless-run',
            style: RaceStyle.arcade,
            aiCount: 3,
            difficulty: Difficulty.expert,
            track: TrackLevel.hard,
          ),
          seed: 9090,
          initialPhaseOverride: RacePhase.racing,
          initialLightsOverride: 4,
        );
        addTearDown(ctrl.dispose);

        // Drive the local runner with an Expert brain so it actively navigates
        // 1,000+ procedural chunks (~700,000 px) without prematurely dying.
        final autoPilot = createBrain(Difficulty.expert, 12345);
        final picCache = TrackPictureCache();
        addTearDown(picCache.dispose);

        final speeds = <double>[];
        const minSteps = 108000; // 30+ simulated minutes at 60 Hz
        const maxSteps = 160000;
        for (var tick = 0; tick < maxSteps; tick++) {
          final totalGenerated =
              ctrl.level.worldChunkOffset + ctrl.level.chunks.length;
          if (tick >= minSteps && totalGenerated > 1005) break;
          final p = ctrl.race.player;
          if (p.eliminated || p.body.dead) {
            // Endless mode is 1-life sudden death; revive the endurance probe
            // runner on the next safe floor so generation/recycling runs 1,000+ chunks.
            p.deaths = 0;
            p.eliminated = false;
            p.eliminatedAt = null;
            ctrl.race.eliminationOrder.remove(p);
            ctrl.race.over = false;
            ctrl.race.running = true;
            var safeX = math.max(p.body.x, p.lastCheckpoint) + 64.0;
            var safeY = GameConstants.floorY - GameConstants.runnerH;
            final ci = math.max(0, (safeX / GameConstants.chunkW).floor());
            final c = ctrl.level.chunkAt(ci) ?? ctrl.level.chunkAt(ci + 1);
            if (c != null) {
              for (final s in c.solids) {
                if (s.y >= GameConstants.viewH * 0.55 && s.w >= 48) {
                  safeX = s.x + 12.0;
                  safeY = s.y - GameConstants.runnerH;
                  break;
                }
              }
            }
            p.body = makeBody(safeX, safeY, 1);
            p.protect = 1.2;
          }
          if (!p.body.dead && !p.eliminated) {
            // Note: updateBrain invokes doSwitch(p.body) directly when returning true.
            if (updateBrain(
              autoPilot,
              p.body,
              ctrl.level,
              ctrl.race.time,
              ctrl.race.speedMult(p),
              ThinkBudget(6000),
            )) {
              p.switches++;
              p.flipAge = 0;
            }
          }

          ctrl.update(GameConstants.dt);

          if (tick % 120 == 0) {
            // Simulate rendering visibility & verify TrackPictureCache prunes
            final i0 = math.max(0, (ctrl.camX / GameConstants.chunkW).floor() - 1);
            final i1 = ((ctrl.camX + GameConstants.viewW) / GameConstants.chunkW).floor() + 1;
            for (var ci = i0; ci <= i1; ci++) {
              final c = ctrl.level.chunkAt(ci);
              if (c != null) {
                picCache.getOrRecord(
                  ctrl.level,
                  c,
                  ctrl.level.chunkAt(ci - 1),
                  ctrl.level.chunkAt(ci + 1),
                  LevelDrawOptions(t: ctrl.race.time),
                  i0,
                  i1,
                );
              }
            }
          }
          if (tick % 25000 == 0) {
            speeds.add(speedAt(ctrl.level, p.body.x));
          }
        }

        // Phase 9 origin compaction rewrites recycled prefixes, so absolute
        // progress is worldChunkOffset + live length (not raw chunks.length).
        final totalGenerated =
            ctrl.level.worldChunkOffset + ctrl.level.chunks.length;
        expect(totalGenerated, greaterThan(1000));
        expect(ctrl.level.worldChunkOffset, greaterThan(950));
        expect(ctrl.level.originEpoch, greaterThan(0));
        expect(liveChunks(ctrl.level), lessThanOrEqualTo(30));
        expect(ctrl.level.chunks.length, lessThanOrEqualTo(64));
        expect(picCache.length, lessThanOrEqualTo(TrackPictureCache.maxCachedChunks));
        expect(ctrl.particles.live.length, lessThanOrEqualTo(ParticlePool.maxParts));
        expect(ctrl.skillFx.length, lessThanOrEqualTo(4));
        expect(speeds.last, lessThanOrEqualTo(ctrl.level.speedMax + 1e-6));
        expect(speeds.last, greaterThan(speeds.first));
        // Local coordinates stay bounded after repeated origin compaction.
        expect(ctrl.race.player.body.x, lessThan(80 * GameConstants.chunkW));

        // ignore: avoid_print
        print(
          'Phase 7/9 Endless Endurance: totalGenerated=$totalGenerated, '
          'worldChunkOffset=${ctrl.level.worldChunkOffset}, '
          'originEpoch=${ctrl.level.originEpoch}, '
          'liveLen=${ctrl.level.chunks.length}, liveChunks=${liveChunks(ctrl.level)}, '
          'picCache=${picCache.length}, speed0=${speeds.first.toStringAsFixed(1)}, '
          'speedEnd=${speeds.last.toStringAsFixed(1)}, '
          'playerX=${ctrl.race.player.body.x.toStringAsFixed(1)}',
        );
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  });

  group('Phase 7 Widget Rebuild Isolation & Texture Reuse', () {
    testWidgets(
      'LutangaiRaceGame shares SpriteAssetCache images (0 duplicate decodes) and pauses Flame engine when offline-paused',
      (tester) async {
        await tester.runAsync(() => SpriteAssetCache.instance.preloadAll());
        final beforeDecodes = SpriteAssetCache.instance.totalDecodeCalls;
        expect(SpriteAssetCache.instance.decodedImageCount, 15);
        expect(SpriteAssetCache.instance.estimatedGpuBytes, greaterThan(0));

        final ctrl = RaceController(
          config: const RaceConfig(
            mapId: 'first-run',
            length: RaceLength.short,
            aiCount: 2,
          ),
          seed: 55,
          initialPhaseOverride: RacePhase.racing,
          initialLightsOverride: 4,
        );
        addTearDown(ctrl.dispose);

        final game = LutangaiRaceGame(controller: ctrl);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: GameWidget<LutangaiRaceGame>(game: game)),
          ),
        );

        for (var i = 0; i < 20 && game.children.isEmpty; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pump(const Duration(milliseconds: 16));

        // Flame's private image cache must stay empty because all textures came
        // straight from SpriteAssetCache.
        expect(game.images.keys, isEmpty);
        expect(SpriteAssetCache.instance.totalDecodeCalls, beforeDecodes);

        // Verify camera viewfinder tracks RaceController.camX forward across frames
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(ctrl.camX, greaterThan(0));
        expect(game.camera.viewfinder.position.x, closeTo(ctrl.camX, 1e-3));

        // Offline pause stops Flame engine; resume restarts it
        expect(game.paused, isFalse);
        ctrl.setPaused(true);
        expect(game.paused, isTrue);
        ctrl.setPaused(false);
        expect(game.paused, isFalse);

        // Dispose widget cleanly -> PictureCache disposes all entries
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(game.debugPictureCache.length, 0);
      },
    );

    testWidgets(
      'RunnerSprite, LiveRaceTracker, and RaceScreen suppress redundant widget rebuilds during 60 Hz ticks',
      (tester) async {
        // 1. RunnerSprite performs ZERO widget rebuilds across 60 frames of animation
        var runnerRebuilds = 0;
        final prevCallback = debugOnRebuildDirtyWidget;
        addTearDown(() => debugOnRebuildDirtyWidget = prevCallback);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: RunnerSprite(
                charId: 'ember',
                pose: RunnerPose.run,
                animate: true,
              ),
            ),
          ),
        );

        debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
          if (builtOnce && e.widget is RunnerSprite) runnerRebuilds++;
        };
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        debugOnRebuildDirtyWidget = prevCallback;
        expect(runnerRebuilds, 0);

        // 2. LiveRaceTracker skips rebuilding row tiles when visible rank & meter gap don't change
        LiveTick makeTick(double pYou, double pAi) => LiveTick(
          time: 5.0,
          kmh: 50,
          progress: pYou,
          distance: 100,
          position: 1,
          racers: 2,
          endless: false,
          field: <LiveRunner>[
            LiveRunner(
              id: 'you',
              name: 'You',
              charId: 'ember',
              color: Colors.amber,
              isPlayer: true,
              isHuman: true,
              progress: pYou,
              gapMeters: 0,
              finished: false,
              eliminated: false,
              dead: false,
            ),
            LiveRunner(
              id: 'ai-0',
              name: 'Tala',
              charId: 'dash',
              color: Colors.cyan,
              isPlayer: false,
              isHuman: false,
              progress: pAi,
              gapMeters: -10,
              finished: false,
              eliminated: false,
              dead: false,
            ),
          ],
        );

        final tickNotifier = ValueNotifier<LiveTick>(makeTick(0.20, 0.15));
        addTearDown(tickNotifier.dispose);
        const baseHud = HudState(
          phase: RacePhase.racing,
          lights: 4,
          time: 5.0,
          position: 1,
          racers: 2,
          progress: 0.20,
          distance: 100,
          kmh: 50,
          field: <HudRacer>[],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildLutangaiTheme(),
            home: Scaffold(
              body: LiveRaceTracker(
                hud: baseHud,
                liveTickListenable: tickNotifier,
                compact: false,
              ),
            ),
          ),
        );

        var trackerStateRebuilds = 0;
        debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
          if (builtOnce && e.widget.runtimeType.toString() == '_TrackerRowTile') {
            trackerStateRebuilds++;
          }
        };
        for (var i = 1; i <= 60; i++) {
          tickNotifier.value = makeTick(0.20 + i * 0.0001, 0.15 + i * 0.0001);
          await tester.pump(const Duration(milliseconds: 16));
        }
        debugOnRebuildDirtyWidget = prevCallback;
        expect(trackerStateRebuilds, 0);

        // 3. RaceScreen isolates canvas surface from HUD updates
        await tester.pumpWidget(
          ProviderScope(
            overrides: [storageServiceProvider.overrideWithValue(StorageService())],
            child: MaterialApp(
              theme: buildLutangaiTheme(),
              home: const RaceScreen(
                initialStage: AppScreen.raceHud,
                enableFlameCanvas: false,
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 16));

        var scaffoldRebuilds = 0;
        debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
          if (builtOnce && e.widget is Scaffold) scaffoldRebuilds++;
        };
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        debugOnRebuildDirtyWidget = prevCallback;
        expect(scaffoldRebuilds, 0);
      },
    );

    testWidgets(
      '8-player HUD & FinalStandingsWidget render without overflow on phone (667x375) and desktop (1280x720)',
      (tester) async {
        final field8 = <HudRacer>[
          for (var i = 0; i < 8; i++)
            HudRacer(
              id: 'p-$i',
              name: 'Runner$i',
              charId: LutangaiAssets.characterIds[i],
              color: Colors.primaries[i % Colors.primaries.length],
              isPlayer: i == 3,
              isHuman: i < 4,
              progress: 0.85 - i * 0.08,
              gapMeters: (3 - i) * 14,
              eliminated: i == 7,
            ),
        ];
        final standings8 = <StandingRow>[
          for (var i = 0; i < 8; i++)
            StandingRow(
              id: 'p-$i',
              name: 'Runner$i',
              charId: LutangaiAssets.characterIds[i],
              isPlayer: i == 3,
              isAi: i >= 4,
              position: i + 1,
              finished: i < 7,
              finishTime: i < 7 ? 32.0 + i * 0.45 : null,
              eliminated: i == 7,
              distance: 420 - i * 10,
              switches: 18 + i,
              deaths: i == 7 ? 3 : 0,
            ),
        ];
        final hud8 = HudState(
          phase: RacePhase.racing,
          lights: 4,
          time: 24.5,
          position: 4,
          racers: 8,
          progress: 0.61,
          distance: 310,
          kmh: 58,
          field: field8,
        );

        for (final size in const <Size>[Size(667, 375), Size(1280, 720)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                storageServiceProvider.overrideWithValue(StorageService()),
              ],
              child: MaterialApp(
                theme: buildLutangaiTheme(),
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: Column(
                      children: <Widget>[
                        LiveRaceTracker(hud: hud8),
                        const SizedBox(height: 8),
                        RaceProgressBar(hud: hud8),
                        const SizedBox(height: 8),
                        FinalStandingsWidget(
                          standings: standings8,
                          endless: false,
                          title: '8-PLAYER STANDINGS',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '8-player UI at $size');
        }
        tester.view.reset();
      },
    );
  });

  group('Phase 7 Multiplayer: 8-Player Sync, Bandwidth, Disconnect & Reconnect', () {
    RaceConfig onlineConfigFor(RaceStart rs, String localId, bool isHost) =>
        RaceConfig(
          mode: rs.settings.mode,
          mapId: rs.settings.mapId,
          length: rs.settings.length,
          track: rs.settings.track,
          difficulty: rs.settings.difficulty,
          style: rs.settings.style,
          skills: rs.settings.skills,
          isOnline: true,
          online: OnlineLineup(
            localId: localId,
            isHost: isHost,
            humans: rs.humans,
            bots: rs.bots,
            startAt: rs.startAt != null ? rs.startAt! - 10000 : null,
            genVersion: rs.genVersion,
          ),
        );

    test(
      '2-player and 8-player real WebSocket LAN races sync cleanly and measure network bandwidth',
      () async {
        for (final humanCount in <int>[2, 8]) {
          final host = RoomController();
          final guests = <RoomController>[
            for (var g = 1; g < humanCount; g++) RoomController(),
          ];

          await host.createRoom(
            name: 'Host',
            charId: LutangaiAssets.characterIds[0],
            network: ConnectionMode.lan,
            port: 0,
            enableUdpDiscovery: false,
            loopbackOnly: true,
            initialSettings: const RoomSettingsModel(
              mapId: 'first-run',
              length: RaceLength.short,
              bots: 0,
              style: RaceStyle.arcade,
            ),
          );
          await _pumpUntil(() => host.snapshot.status == RoomStatus.lobby);
          final port = host.snapshot.boundPort!;
          final code = host.snapshot.code;

          for (var g = 0; g < guests.length; g++) {
            await guests[g].joinRoom(
              rawCode: code,
              name: 'Guest${g + 1}',
              charId: LutangaiAssets.characterIds[(g + 1) % 8],
              network: ConnectionMode.lan,
              hostAddress: '127.0.0.1:$port',
              defaultLanPort: port,
            );
          }
          await _pumpUntil(
            () =>
                host.snapshot.members.length == humanCount &&
                guests.every((c) => c.snapshot.status == RoomStatus.lobby),
          );

          for (final g in guests) {
            g.setReady(true);
          }
          await _pumpUntil(() => host.snapshot.canStartRace);
          expect(host.startRace(), isTrue);
          await _pumpUntil(() => guests.every((g) => g.snapshot.race != null));

          final raceStart = host.snapshot.race!;
          final hostCfg = onlineConfigFor(raceStart, host.snapshot.selfId, true);
          final hostCtrl = RaceController(
            config: hostCfg,
            seed: raceStart.seed,
            room: host,
            initialPhaseOverride: RacePhase.racing,
            initialLightsOverride: 4,
          );

          final guestCtrls = <RaceController>[];
          for (final g in guests) {
            final gCfg = onlineConfigFor(
              g.snapshot.race!,
              g.snapshot.selfId,
              false,
            );
            guestCtrls.add(
              RaceController(
                config: gCfg,
                seed: raceStart.seed,
                room: g,
                initialPhaseOverride: RacePhase.racing,
                initialLightsOverride: 4,
              ),
            );
          }

          // Simulate ~1.5 seconds of real-time 60Hz synced racing and measure snapshot bytes
          var totalHostSnapBytes = 0;
          var snapCount = 0;
          final beforeTick = hostCtrl.race.tick;
          for (var f = 0; f < 90; f++) {
            hostCtrl.update(GameConstants.dt);
            if (f % 3 == 0) {
              // 25 Hz check matches host snapshot stream
              final encoded = jsonEncode(
                hostCtrl.race.exportSnapshot(raceStart.seed).toJson(),
              );
              totalHostSnapBytes += utf8.encode(encoded).length;
              snapCount++;
            }
            if (f == 20 || f == 50) {
              for (final gc in guestCtrls) {
                gc.switchGravity();
              }
            }
            for (final gc in guestCtrls) {
              gc.update(GameConstants.dt);
            }
            await Future<void>.delayed(const Duration(milliseconds: 16));
          }

          expect(hostCtrl.race.tick, greaterThan(beforeTick + 60));
          for (final gc in guestCtrls) {
            expect(gc.race.tick, greaterThan(0));
            expect(gc.race.racers.length, humanCount);
          }

          final avgSnapBytes = totalHostSnapBytes / math.max(1, snapCount);
          final hostOutBps = (avgSnapBytes * 25.0) * (humanCount - 1);
          // ignore: avoid_print
          print(
            'Phase 7 ${humanCount}P LAN Snapshot Bandwidth: '
            'avgSnap=${avgSnapBytes.round()} B, '
            'totalHostOut=${(hostOutBps / 1024).toStringAsFixed(1)} KB/s',
          );

          hostCtrl.dispose();
          for (final gc in guestCtrls) {
            gc.dispose();
          }
          for (final g in guests) {
            await g.leaveRoom();
            g.dispose();
          }
          await host.leaveRoom();
          host.dispose();
        }
      },
    );

    test(
      'Mid-race guest WebSocket drop triggers away state, reconnects with token, and handles host close',
      () async {
        final host = RoomController();
        addTearDown(host.dispose);

        await host.createRoom(
          name: 'Host',
          charId: 'ember',
          network: ConnectionMode.lan,
          port: 0,
          enableUdpDiscovery: false,
          loopbackOnly: true,
        );
        await _pumpUntil(() => host.snapshot.status == RoomStatus.lobby);
        final port = host.snapshot.boundPort!;
        final code = host.snapshot.code;

        // Raw WebSocket guest with explicit reconnect token
        var ws = await WebSocket.connect('ws://127.0.0.1:$port/ws');
        final msgs = <Map<String, dynamic>>[];
        var sub = ws.listen((raw) {
          final d = jsonDecode(raw.toString());
          if (d is Map<String, dynamic>) msgs.add(d);
        });

        const token = 'phase7-reconnect-tok';
        ws.add(jsonEncode(<String, dynamic>{'type': 'join', 'code': code, 'token': token}));
        await _pumpUntil(() => msgs.any((m) => m['type'] == 'joined'));

        ws.add(
          jsonEncode(<String, dynamic>{
            'type': 'relay',
            'data': <String, dynamic>{
              'type': 'hello',
              'v': protocolVersion,
              'name': 'DropGuest',
              'charId': 'wave',
              'token': token,
              'genVersion': GameConstants.genVersion,
            },
          }),
        );
        ws.add(
          jsonEncode(<String, dynamic>{
            'type': 'relay',
            'data': <String, dynamic>{'type': 'ready', 'ready': true},
          }),
        );
        await _pumpUntil(() => host.snapshot.canStartRace);
        expect(host.startRace(), isTrue);
        await _pumpUntil(
          () => msgs.any(
            (m) =>
                m['type'] == 'relay' &&
                m['data'] is Map &&
                m['data']['type'] == 'start',
          ),
        );

        // Simulate abrupt mid-race socket disconnect!
        await sub.cancel();
        await ws.close();
        await _pumpUntil(() => host.snapshot.away.isNotEmpty);
        expect(host.snapshot.away.length, 1);

        // Reconnect using the exact same token -> must resume cleanly without 'busy' rejection!
        msgs.clear();
        ws = await WebSocket.connect('ws://127.0.0.1:$port/ws');
        sub = ws.listen((raw) {
          final d = jsonDecode(raw.toString());
          if (d is Map<String, dynamic>) msgs.add(d);
        });
        ws.add(jsonEncode(<String, dynamic>{'type': 'join', 'code': code, 'token': token}));
        await _pumpUntil(() => msgs.any((m) => m['type'] == 'joined'));
        final joined = msgs.firstWhere((m) => m['type'] == 'joined');
        expect(joined['reconnected'], isTrue);

        ws.add(
          jsonEncode(<String, dynamic>{
            'type': 'relay',
            'data': <String, dynamic>{
              'type': 'hello',
              'v': protocolVersion,
              'name': 'DropGuest',
              'charId': 'wave',
              'token': token,
              'genVersion': GameConstants.genVersion,
            },
          }),
        );
        await _pumpUntil(() => host.snapshot.away.isEmpty);

        // Host closes room -> guest receives host-closed cleanly
        await host.leaveRoom();
        await _pumpUntil(() => msgs.any((m) => m['type'] == 'host-closed'));
        final closed = msgs.firstWhere((m) => m['type'] == 'host-closed');
        expect(closed['reason'], 'The host closed the room.');

        await sub.cancel();
        await ws.close();
      },
    );
  });
}
