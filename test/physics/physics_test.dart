import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/physics/physics.dart';

void main() {
  const flatTrack = Geo(
    solids: <Rect2D>[
      Rect2D(0, GameConstants.floorY, 4000, 120),
      Rect2D(0, -64, 4000, GameConstants.ceilY + 64),
    ],
    spikes: <SpikeDef>[],
    movers: <MoverDef>[],
  );

  group('Physics engine core mechanics', () {
    test('automatic horizontal running advances x at speed * DT', () {
      final b = makeBody(100, GameConstants.floorY - GameConstants.runnerH, 1);
      const speed = 240.0;
      for (var i = 0; i < 60; i++) {
        stepBody(b, flatTrack, i * GameConstants.dt, speed, false);
      }
      expect(b.x, closeTo(100 + speed, 1e-6));
      expect(b.y, closeTo(GameConstants.floorY - GameConstants.runnerH, 1e-6));
      expect(b.grounded, isTrue);
      expect(b.g, 1);
    });

    test('gravity switching transitions floor <-> ceiling and uses single mid-air switch', () {
      final b = makeBody(100, GameConstants.floorY - GameConstants.runnerH, 1);
      expect(canSwitch(b), isTrue);

      // Floor -> ceiling flip
      expect(doSwitch(b), isTrue);
      expect(b.g, -1);
      expect(b.grounded, isFalse);
      expect(b.airSwitch, isTrue); // Grounded switch preserves mid-air switch
      expect(b.vy, closeTo(-GameConstants.switchKick, 1e-9));

      // Step a couple frames in mid-air
      for (var i = 0; i < 4; i++) {
        stepBody(b, flatTrack, i * GameConstants.dt, 240, false);
      }
      expect(b.grounded, isFalse);

      // First mid-air switch succeeds and consumes airSwitch
      expect(doSwitch(b), isTrue);
      expect(b.g, 1);
      expect(b.airSwitch, isFalse);

      // Second mid-air switch is denied until landing
      expect(canSwitch(b), isFalse);
      expect(doSwitch(b), isFalse);

      // Land back on floor -> airSwitch resets
      for (var i = 4; i < 60; i++) {
        stepBody(b, flatTrack, i * GameConstants.dt, 240, false);
      }
      expect(b.grounded, isTrue);
      expect(b.airSwitch, isTrue);
    });

    test('gravity acceleration obeys GRAVITY and clamps at MAX_VY in both directions', () {
      const openSky = Geo(
        solids: <Rect2D>[],
        spikes: <SpikeDef>[],
        movers: <MoverDef>[],
      );
      final bDown = makeBody(0, 100, 1)..grounded = false;
      for (var i = 0; i < 60; i++) {
        stepBody(bDown, openSky, i * GameConstants.dt, 200, false);
        if (bDown.dead) break;
      }
      expect(bDown.vy, lessThanOrEqualTo(GameConstants.maxVy));
      expect(bDown.dead, isTrue);
      expect(bDown.cause, DeathCause.fall);

      final bUp = makeBody(0, 200, -1)..grounded = false;
      for (var i = 0; i < 60; i++) {
        stepBody(bUp, openSky, i * GameConstants.dt, 200, false);
        if (bUp.dead) break;
      }
      expect(bUp.vy.abs(), lessThanOrEqualTo(GameConstants.maxVy));
      expect(bUp.dead, isTrue);
      expect(bUp.cause, DeathCause.fall);
    });

    test('ceiling running holds runner against ceiling y = ceilY', () {
      final b = makeBody(100, GameConstants.ceilY, -1);
      for (var i = 0; i < 30; i++) {
        stepBody(b, flatTrack, i * GameConstants.dt, 240, false);
      }
      expect(b.g, -1);
      expect(b.grounded, isTrue);
      expect(b.y, closeTo(GameConstants.ceilY, 1e-6));
    });

    test('platform collisions resolve walls, trigger trapped kill after TRAP_TIME, and respect flip zones', () {
      const wallAndZone = Geo(
        solids: <Rect2D>[
          Rect2D(0, GameConstants.floorY, 500, 120),
          Rect2D(150, 0, 48, GameConstants.floorY),
        ],
        spikes: <SpikeDef>[],
        movers: <MoverDef>[],
        zones: <Rect2D>[Rect2D(40, 200, 32, 100)],
      );

      // Flip zone flips runner once per zoneX
      final bz = makeBody(30, GameConstants.floorY - GameConstants.runnerH, 1);
      for (var i = 0; i < 15; i++) {
        stepBody(bz, wallAndZone, i * GameConstants.dt, 240, false);
      }
      expect(bz.g, -1);
      expect(bz.zoneX, 40);

      // Wall blocks runner horizontally and accumulates blockedTime past TRAP_TIME
      final bw = makeBody(100, GameConstants.floorY - GameConstants.runnerH, 1);
      for (var i = 0; i < 200; i++) {
        stepBody(bw, wallAndZone, i * GameConstants.dt, 240, false);
      }
      expect(bw.blocked, isTrue);
      expect(bw.blockedTime, greaterThan(GameConstants.trapTime));
    });

    test('static spikes kill on contact unless ignoreSpikes is true; pop-up spikes obey cycle', () {
      const popGeo = Geo(
        solids: <Rect2D>[Rect2D(0, GameConstants.floorY, 2000, 120)],
        spikes: <SpikeDef>[
          SpikeDef(
            x: 160,
            y: GameConstants.floorY - 12,
            w: 32,
            h: 12,
            dir: SpikeDir.up,
            period: 2.0,
            phase: 1.0, // retracted for t in [0..1), out for t in [1..2)
            onRatio: 0.5,
          ),
        ],
        movers: <MoverDef>[],
      );

      // Pass over pop-up spike while retracted (t in 0..0.4s)
      final bSafe = makeBody(
        130,
        GameConstants.floorY - GameConstants.runnerH,
        1,
      );
      for (var i = 0; i < 25; i++) {
        stepBody(bSafe, popGeo, i * GameConstants.dt, 240, false);
      }
      expect(bSafe.dead, isFalse);

      // Pass over while out (t = 1.1s)
      final bDead = makeBody(
        130,
        GameConstants.floorY - GameConstants.runnerH,
        1,
      );
      for (var i = 0; i < 25; i++) {
        stepBody(bDead, popGeo, 1.1 + i * GameConstants.dt, 240, false);
      }
      expect(bDead.dead, isTrue);
      expect(bDead.cause, DeathCause.spike);

      // Invulnerable / ignoreSpikes survives
      final bInvuln = makeBody(
        130,
        GameConstants.floorY - GameConstants.runnerH,
        1,
      );
      for (var i = 0; i < 25; i++) {
        stepBody(bInvuln, popGeo, 1.1 + i * GameConstants.dt, 240, true);
      }
      expect(bInvuln.dead, isFalse);

      // Invulnerable also blocks kill-plane falls (respawn i-frames).
      final bFall = makeBody(40, GameConstants.killBottom + 40, 1);
      for (var i = 0; i < 20; i++) {
        stepBody(bFall, popGeo, i * GameConstants.dt, 200, true);
      }
      expect(bFall.dead, isFalse);
    });

    test(
      'moving obstacles carry runner smoothly along oscillating vertical path',
      () {
        const m = MoverDef(
          x: 100,
          w: 180,
          h: 16,
          baseY: 200,
          amp: 36,
          period: 2.0,
          phase: 0,
        );
        const geo = Geo(
          solids: <Rect2D>[],
          spikes: <SpikeDef>[],
          movers: <MoverDef>[m],
        );
        final b = makeBody(110, moverY(m, 0) - GameConstants.runnerH, 1);
        for (var i = 0; i < 40; i++) {
          stepBody(b, geo, i * GameConstants.dt, 100, false);
        }
        expect(b.dead, isFalse);
        expect(b.grounded, isTrue);
        final expectedSurface = moverY(m, 39 * GameConstants.dt);
        expect(b.y, closeTo(expectedSurface - GameConstants.runnerH, 1.5));
      },
    );
  });
}
