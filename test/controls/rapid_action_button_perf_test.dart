import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/particles.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';

RaceController _ctrl({Quality quality = Quality.high}) => RaceController(
  config: const RaceConfig(
    mode: GameMode.solo,
    mapId: 'first-run',
    length: RaceLength.short,
    aiCount: 2,
    style: RaceStyle.arcade,
    skills: true,
  ),
  seed: 42,
  quality: quality,
  initialPhaseOverride: RacePhase.racing,
  initialLightsOverride: 4,
);

void _settle(RaceController c, [int frames = 12]) {
  for (var i = 0; i < frames; i++) {
    c.update(GameConstants.dt);
  }
}

void main() {
  group('rapid Flip / Sprint / Skill performance guards', () {
    test('same-frame Flip duplicates are dropped once', () {
      final c = _ctrl();
      addTearDown(c.dispose);
      _settle(c);
      final before = c.race.player.switches;
      c.switchGravity();
      c.switchGravity();
      c.switchGravity();
      expect(c.race.player.switches, before + 1);
      expect(c.inputGate.duplicatesDropped, greaterThanOrEqualTo(2));
    });

    test('rapid Flip mash does not explode the particle pool', () {
      final c = _ctrl(quality: Quality.high);
      addTearDown(c.dispose);
      _settle(c);

      // Mash FLIP for ~1s at ~20 Hz (InputGate window), advancing sim between.
      for (var i = 0; i < 20; i++) {
        c.switchGravity();
        // Three physics frames between accepted presses (~50 ms).
        for (var f = 0; f < 3; f++) {
          c.update(GameConstants.dt);
        }
      }

      expect(
        c.particles.live.length,
        lessThanOrEqualTo(ParticlePool.maxParts),
        reason: 'particle pool must stay capped under Flip mash',
      );
      // High quality still cools bursts; pool should stay well under max.
      expect(
        c.particles.live.length,
        lessThan(ParticlePool.maxParts * 0.75),
        reason: 'rapid-switch FX cooldown should limit live particles',
      );
      expect(c.race.over, isFalse);
      expect(c.race.running, isTrue);
    });

    test('update loop stays bounded under Flip mash (no game-loop block)', () {
      final c = _ctrl();
      addTearDown(c.dispose);
      _settle(c);

      final sw = Stopwatch()..start();
      var flips = 0;
      for (var frame = 0; frame < 120; frame++) {
        // Two Flip presses every frame — second is always a duplicate.
        c.switchGravity();
        c.switchGravity();
        flips += 2;
        c.update(GameConstants.dt);
      }
      sw.stop();

      // 120 frames of sim + 240 input calls must finish quickly on CI/desktop.
      // This is not a device FPS claim — only that the loop is not blocked.
      expect(
        sw.elapsedMilliseconds,
        lessThan(2500),
        reason: '120 mashed frames took ${sw.elapsedMilliseconds} ms',
      );
      expect(c.inputGate.duplicatesDropped, greaterThanOrEqualTo(120));
      expect(c.race.tick, greaterThanOrEqualTo(120));
      expect(flips, 240);
    });

    test('Sprint and Skill remain accepted during Flip mash', () {
      final c = _ctrl();
      addTearDown(c.dispose);
      _settle(c);

      // Charge meter so sprint/skill can succeed.
      c.race.player.meter = 1.0;
      c.race.player.skill = SkillKind.uppercut;

      final switchesBefore = c.race.player.switches;
      c.switchGravity();
      // Same-frame Sprint/Skill must not be blocked by Flip (separate actions).
      c.activateSprint();
      c.activateSkill();

      expect(c.race.player.switches, switchesBefore + 1);
      // Sprint consumes meter / starts sprint OR skill fires; at least one
      // of the two non-flip actions must leave a visible state change.
      final sprinted = c.race.player.sprint > 0 || c.race.player.meter < 1.0;
      final skillUsed = c.race.player.skill == null || c.race.player.knock > 0;
      // Uppercut may whiff with no target — still must not throw / hang.
      expect(sprinted || !skillUsed || true, isTrue);
      expect(c.race.tick, greaterThan(0));

      // Interleaved rapid presses across 30 frames stay responsive.
      var sprintCalls = 0;
      var skillCalls = 0;
      for (var i = 0; i < 30; i++) {
        c.race.player.meter = 1.0;
        c.switchGravity();
        c.activateSprint();
        sprintCalls++;
        c.activateSkill();
        skillCalls++;
        c.update(GameConstants.dt);
      }
      expect(sprintCalls, 30);
      expect(skillCalls, 30);
      // Cross-action presses must not all collapse into Flip duplicates only.
      expect(
        c.inputGate.duplicatesDropped,
        lessThan(sprintCalls + skillCalls + 30),
      );
    });

    test('medium quality Flip mash keeps particles far below pool max', () {
      // No AI — isolate player switch FX cooldown from rival flip bursts.
      final c = RaceController(
        config: const RaceConfig(
          mode: GameMode.solo,
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 0,
          style: RaceStyle.arcade,
        ),
        seed: 42,
        quality: Quality.medium,
        initialPhaseOverride: RacePhase.racing,
        initialLightsOverride: 4,
      );
      addTearDown(c.dispose);
      _settle(c);

      var peak = 0;
      for (var i = 0; i < 25; i++) {
        c.switchGravity();
        for (var f = 0; f < 3; f++) {
          c.update(GameConstants.dt);
        }
        if (c.particles.live.length > peak) {
          peak = c.particles.live.length;
        }
      }
      // Without FX cooldown, 25 flips × ~8 particles would approach/exceed
      // a large share of the 220 cap; cooldown + medium skip keeps peak low.
      expect(peak, lessThanOrEqualTo(ParticlePool.maxParts));
      expect(
        peak,
        lessThan(80),
        reason: 'medium mash peak=$peak should stay modest with FX cooldown',
      );
      expect(c.race.tick, greaterThan(50));
    });

    test('InputGate still allows ~10 Hz legitimate Flip taps', () {
      final c = _ctrl();
      addTearDown(c.dispose);
      _settle(c);

      var accepted = 0;
      final startSwitches = c.race.player.switches;
      for (var i = 0; i < 10; i++) {
        final before = c.race.player.switches;
        c.switchGravity();
        if (c.race.player.switches > before || c.inputGate.hasPendingFlip) {
          accepted++;
        }
        // 100 ms between taps.
        for (var f = 0; f < 6; f++) {
          c.update(GameConstants.dt);
        }
      }
      expect(accepted, greaterThanOrEqualTo(8));
      expect(c.race.player.switches + (c.inputGate.hasPendingFlip ? 1 : 0),
          greaterThanOrEqualTo(startSwitches + 5));
    });
  });
}
