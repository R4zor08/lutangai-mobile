import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/game/race_engine.dart';
import 'package:lutangai/maps/level.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/networking/room_controller.dart';
import 'package:lutangai/widgets/arcade_widgets.dart';

RaceEngine _endlessEngine({int seed = 9001, int chunks = 80}) {
  final map = MapCatalog.byId('endless-run');
  final lvl = createLevel(
    LevelOptions(
      map: map,
      seed: seed,
      lengthScale: 1,
      track: TrackLevel.normal,
    ),
  );
  while (lvl.chunks.length < chunks) {
    if (!generateNext(lvl, chunks)) break;
  }
  return RaceEngine(
    lvl,
    const RaceConfig(
      mode: GameMode.endless,
      mapId: 'endless-run',
      characterId: 'lutang',
      style: RaceStyle.arcade,
      track: TrackLevel.normal,
      length: RaceLength.standard,
      aiCount: 3,
      difficulty: Difficulty.normal,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 9: Endless origin compaction', () {
    test('compactEndlessOrigin shifts coords and preserves speed/distance origins', () {
      final eng = _endlessEngine();
      final level = eng.level;
      expect(level.endless, isTrue);

      final keep = 60 * GameConstants.chunkW;
      final freed = recycleChunks(level, keep);
      expect(freed, greaterThan(0));
      expect(level.recycledTo, greaterThanOrEqualTo(endlessOriginCompactAfter));

      final beforeShiftX = level.worldShiftX;
      final beforeOffset = level.worldChunkOffset;
      final beforeEpoch = level.originEpoch;
      eng.player.body.x = keep + 100;
      eng.player.bestX = keep + 100;
      eng.player.lastCheckpoint = keep;
      eng.chaseX = keep - 200;

      final liveBefore = liveChunks(level);
      final dx = compactEndlessOrigin(level);
      expect(dx, greaterThan(0));
      expect(level.recycledTo, 0);
      expect(level.worldShiftX, beforeShiftX + dx);
      expect(
        level.worldChunkOffset,
        beforeOffset + (dx / GameConstants.chunkW).round(),
      );
      expect(level.originEpoch, beforeEpoch + 1);
      expect(liveChunks(level), liveBefore);

      eng.shiftWorldX(dx);
      expect(eng.player.body.x, closeTo(keep + 100 - dx, 0.01));
      expect(eng.player.bestX, closeTo(keep + 100 - dx, 0.01));
      expect(eng.chaseX, closeTo(keep - 200 - dx, 0.01));

      final speedNearOrigin = speedAt(level, eng.player.body.x);
      expect(speedNearOrigin, greaterThan(level.speedBase));
      expect(eng.player.body.x, lessThan(20 * GameConstants.chunkW));

      final distance = math.max(
        0,
        ((eng.player.bestX + level.worldShiftX - GameConstants.startX) /
                GameConstants.tile)
            .round(),
      );
      expect(distance, greaterThan(0));
    });

    test('RaceController recycle path keeps finite coords after long endless gen', () {
      final controller = RaceController(
        config: const RaceConfig(
          mode: GameMode.endless,
          mapId: 'endless-run',
          characterId: 'lutang',
          style: RaceStyle.arcade,
          track: TrackLevel.normal,
          aiCount: 2,
          difficulty: Difficulty.normal,
        ),
        seed: 9011,
        quality: Quality.medium,
        initialPhaseOverride: RacePhase.racing,
        initialLightsOverride: 4,
      );
      addTearDown(controller.dispose);

      while (controller.level.chunks.length < 80) {
        if (!generateNext(controller.level, 80)) break;
      }
      final lead = 70 * GameConstants.chunkW;
      for (final r in controller.race.racers) {
        r.body.x = lead;
        r.bestX = lead;
        r.lastCheckpoint = lead - 100;
      }
      controller.camX = lead - 200;

      recycleChunks(
        controller.level,
        math.min(controller.camX, controller.race.keepFromX()),
      );
      final dx = compactEndlessOrigin(controller.level);
      expect(dx, greaterThan(0));
      controller.race.shiftWorldX(dx);
      controller.camX -= dx;

      expect(controller.level.originEpoch, greaterThan(0));
      expect(controller.race.player.body.x.isFinite, isTrue);
      expect(controller.camX.isFinite, isTrue);
      expect(controller.camX, lessThan(30 * GameConstants.chunkW));
    });
  });

  group('Phase 9: Non-menu visual layout tokens', () {
    testWidgets('NonMenuLayout.useCompact only for short landscape', (tester) async {
      late bool compactPhone;
      late bool compactDesktop;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(667, 375)),
            child: Builder(
              builder: (context) {
                compactPhone = NonMenuLayout.useCompact(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(1280, 720)),
            child: Builder(
              builder: (context) {
                compactDesktop = NonMenuLayout.useCompact(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      expect(compactPhone, isTrue);
      expect(compactDesktop, isFalse);
      expect(NonMenuLayout.sectionGapCompact, greaterThan(0));
      expect(NonMenuLayout.pagePadComfortable, greaterThan(0));
    });
  });

  group('Phase 9: Bounded network queues', () {
    test('RoomController exposes pending queue debug getters', () {
      final room = RoomController();
      addTearDown(room.dispose);
      expect(room.debugPendingInputs, 0);
      expect(room.debugPendingSnapshots, 0);
      expect(room.debugPendingGeometry, 0);
    });
  });

  group('Phase 9: Runtime perf snapshot', () {
    test('perfNotifier publishes bounded counters during ticks', () {
      final controller = RaceController(
        config: const RaceConfig(
          mode: GameMode.solo,
          mapId: 'sky-line',
          characterId: 'lutang',
          style: RaceStyle.arcade,
          track: TrackLevel.normal,
          length: RaceLength.short,
          aiCount: 3,
          difficulty: Difficulty.normal,
        ),
        seed: 9123,
        quality: Quality.high,
        initialPhaseOverride: RacePhase.racing,
        initialLightsOverride: 4,
      );
      addTearDown(controller.dispose);
      for (var i = 0; i < 90; i++) {
        controller.update(1 / 60);
      }
      final snap = controller.perfNotifier.value;
      expect(snap.particles, lessThanOrEqualTo(220));
      expect(snap.afterimages, greaterThanOrEqualTo(0));
      expect(snap.skillFx, greaterThanOrEqualTo(0));
      expect(snap.netSnapshotQueue, greaterThanOrEqualTo(0));
      expect(snap.netInputQueue, greaterThanOrEqualTo(0));
    });
  });
}
