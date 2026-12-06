import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/game/race_engine.dart';
import 'package:lutangai/maps/level.dart';
import 'package:lutangai/maps/map_catalog.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';

RaceEngine _engine(RaceConfig cfg, {int seed = 42}) {
  final lvl = createLevel(
    LevelOptions(
      map: MapCatalog.byId(cfg.mapId),
      seed: seed,
      lengthScale: cfg.length.scale,
      track: cfg.track,
    ),
  );
  final total = totalChunks(lvl, cfg.length.scale);
  while (generateNext(lvl, total)) {}
  return RaceEngine(lvl, cfg);
}

void main() {
  group('solo lives / start protect / respawn', () {
    test('starts with exactly 3 lives and no deaths', () {
      final e = _engine(
        const RaceConfig(
          mode: GameMode.solo,
          mapId: 'first-run',
          aiCount: 1,
          rules: RuleSet.classic,
        ),
      );
      expect(e.livesLeft(e.player), 3);
      expect(e.player.deaths, 0);
      expect(e.player.eliminated, isFalse);
    });

    test('no life deduction while race is not running', () {
      final e = _engine(
        const RaceConfig(
          mode: GameMode.solo,
          mapId: 'first-run',
          aiCount: 1,
          rules: RuleSet.classic,
        ),
      );
      expect(e.running, isFalse);
      e.player.body.y = GameConstants.killBottom + 40;
      e.player.body.grounded = false;
      for (var i = 0; i < 60; i++) {
        e.step();
      }
      expect(e.player.deaths, 0);
      expect(e.player.eliminated, isFalse);
    });

    test('GO grants start protect to active racers', () {
      final c = RaceController(
        config: const RaceConfig(
          mode: GameMode.solo,
          mapId: 'first-run',
          aiCount: 2,
          rules: RuleSet.classic,
        ),
        seed: 3,
        quality: Quality.medium,
        initialPhaseOverride: RacePhase.racing,
        initialLightsOverride: 4,
      );
      expect(c.race.running, isTrue);
      expect(
        c.race.player.protect,
        greaterThanOrEqualTo(GameConstants.startProtect),
      );
      for (final r in c.race.racers) {
        if (!r.eliminated) {
          expect(
            r.protect,
            greaterThanOrEqualTo(GameConstants.startProtect),
          );
        }
      }
      c.dispose();
    });

    test('death deducts one life; respawn delay is exactly 0.5s', () {
      final e = _engine(
        const RaceConfig(
          mode: GameMode.solo,
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
          rules: RuleSet.classic,
        ),
      );
      e.running = true;
      e.grantStartProtect();
      e.player.protect = 0;
      e.player.body.y = GameConstants.killBottom + 20;
      e.player.body.grounded = false;
      var capturedTimer = -1.0;
      for (var i = 0; i < 5; i++) {
        e.step();
        if (e.player.deaths == 1 && capturedTimer < 0) {
          // Death frame sets the timer; decrement starts on the next step.
          capturedTimer = e.player.respawnTimer;
          break;
        }
      }
      expect(e.player.deaths, 1);
      expect(e.livesLeft(e.player), 2);
      expect(e.player.eliminated, isFalse);
      expect(e.player.body.dead, isTrue);
      expect(capturedTimer, closeTo(GameConstants.respawnDelay, 0.001));

      final stepsNeeded =
          (e.player.respawnTimer / GameConstants.dt).ceil() + 2;
      for (var i = 0; i < stepsNeeded; i++) {
        e.step();
      }
      expect(e.player.body.dead, isFalse);
      expect(e.player.protect, greaterThan(0));
      expect(e.player.respawnTimer, 0);
    });

    test('third death eliminates; first two respawn', () {
      final e = _engine(
        const RaceConfig(
          mode: GameMode.solo,
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 1,
          rules: RuleSet.classic,
        ),
      );
      e.running = true;
      for (var life = 0; life < 2; life++) {
        e.player.protect = 0;
        e.player.body.y = GameConstants.killBottom + 20;
        e.player.body.grounded = false;
        for (var i = 0; i < 100; i++) {
          e.step();
        }
        expect(e.player.deaths, life + 1);
        expect(e.player.eliminated, isFalse);
        expect(e.livesLeft(e.player), 3 - (life + 1));
      }
      e.player.protect = 0;
      e.player.body.y = GameConstants.killBottom + 20;
      e.player.body.grounded = false;
      for (var i = 0; i < 100; i++) {
        e.step();
      }
      expect(e.player.deaths, 3);
      expect(e.player.eliminated, isTrue);
      expect(e.livesLeft(e.player), 0);
    });

    test('insane track: start protect prevents instant first-second death', () {
      final c = RaceController(
        config: const RaceConfig(
          mode: GameMode.solo,
          mapId: 'broken-grounds',
          track: TrackLevel.insane,
          difficulty: Difficulty.expert,
          length: RaceLength.short,
          aiCount: 3,
          rules: RuleSet.classic,
          characterId: 'wave',
          nickname: 'You',
        ),
        seed: 424242,
        quality: Quality.medium,
        initialPhaseOverride: RacePhase.racing,
        initialLightsOverride: 4,
      );
      expect(c.race.livesLeft(c.race.player), 3);
      for (var i = 0; i < 72; i++) {
        c.update(GameConstants.dt);
      }
      expect(c.race.player.deaths, 0);
      expect(c.race.player.eliminated, isFalse);
      c.dispose();
    });
  });
}
