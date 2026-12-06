import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';

RaceController _solo({int seed = 7}) => RaceController(
  config: const RaceConfig(
    mapId: 'first-run',
    length: RaceLength.short,
    aiCount: 1,
  ),
  seed: seed,
);

RaceController _online({bool host = true}) => RaceController(
  config: RaceConfig(
    mapId: 'first-run',
    length: RaceLength.short,
    isOnline: true,
    online: OnlineLineup(
      localId: 'me',
      isHost: host,
      humans: const <OnlineRunner>[
        OnlineRunner(id: 'me', name: 'Me', charId: 'ember'),
        OnlineRunner(id: 'you', name: 'You', charId: 'dash'),
      ],
      bots: const <OnlineRunner>[],
    ),
  ),
  seed: 11,
);

/// Advance until the lights go out and the race is live.
void _startRace(RaceController c) {
  for (var i = 0; i < 60 * 12 && !c.started; i++) {
    c.update(GameConstants.dt);
  }
  expect(c.started, isTrue, reason: 'race should start after the countdown');
  // Let the runner settle on the ground.
  for (var i = 0; i < 6; i++) {
    c.update(GameConstants.dt);
  }
}

void main() {
  group('duplicate-input prevention on the controller', () {
    test('two flips in the same frame count once', () {
      final c = _solo();
      addTearDown(c.dispose);
      _startRace(c);
      final before = c.race.player.switches;
      c.switchGravity();
      c.switchGravity(); // e.g. tap-area + FLIP button both fired
      expect(c.race.player.switches, before + 1);
      expect(c.inputGate.duplicatesDropped, greaterThanOrEqualTo(1));
    });

    test('sprint and skill presses are deduped as well', () {
      final c = _solo();
      addTearDown(c.dispose);
      _startRace(c);
      c.activateSprint();
      c.activateSprint();
      c.activateSkill();
      c.activateSkill();
      expect(c.inputGate.duplicatesDropped, greaterThanOrEqualTo(2));
    });

    test('input is ignored before the lights go out', () {
      final c = _solo();
      addTearDown(c.dispose);
      c.update(GameConstants.dt);
      expect(c.started, isFalse);
      c.switchGravity();
      expect(c.race.player.switches, 0);
      expect(c.inputGate.hasPendingFlip, isFalse);
    });
  });

  group('touch input buffering', () {
    test('a flip pressed mid-air is replayed on landing', () {
      final c = _solo();
      addTearDown(c.dispose);
      _startRace(c);

      final body = c.race.player.body;
      // Airborne with the air-switch already spent: a flip is blocked.
      body.grounded = false;
      body.airSwitch = false;
      final before = c.race.player.switches;
      final gravityBefore = body.g;
      c.switchGravity();
      expect(c.race.player.switches, before, reason: 'blocked right now');
      expect(c.inputGate.hasPendingFlip, isTrue, reason: 'buffered');

      // The runner lands within the buffer window: the flip fires.
      body.grounded = true;
      c.update(GameConstants.dt);
      expect(c.race.player.switches, before + 1);
      expect(body.g, -gravityBefore);
      expect(c.inputGate.hasPendingFlip, isFalse);
      expect(c.inputGate.bufferedFlipsReplayed, 1);
    });

    test('a stale buffered flip is dropped, not replayed late', () {
      final c = _solo();
      addTearDown(c.dispose);
      _startRace(c);

      final body = c.race.player.body;
      body.grounded = false;
      body.airSwitch = false;
      final before = c.race.player.switches;
      c.switchGravity();
      expect(c.inputGate.hasPendingFlip, isTrue);

      // Still blocked for far longer than the window (0.11 s).
      for (var i = 0; i < 14; i++) {
        body.grounded = false;
        body.airSwitch = false;
        c.update(GameConstants.dt);
      }
      expect(c.inputGate.hasPendingFlip, isFalse);
      expect(c.inputGate.bufferedFlipsExpired, 1);

      // Landing now must not fire the expired flip.
      body.grounded = true;
      c.update(GameConstants.dt);
      expect(c.race.player.switches, before);
    });

    test('pausing discards buffered input', () {
      final c = _solo();
      addTearDown(c.dispose);
      _startRace(c);
      final body = c.race.player.body;
      body.grounded = false;
      body.airSwitch = false;
      c.switchGravity();
      expect(c.inputGate.hasPendingFlip, isTrue);
      c.setPaused(true);
      expect(c.inputGate.hasPendingFlip, isFalse);
    });
  });

  group('application lifecycle', () {
    test('single-player race auto-pauses when the app is interrupted', () {
      final c = _solo();
      addTearDown(c.dispose);
      _startRace(c);
      expect(c.paused, isFalse);

      final pausedNow = c.handleAppInterrupted();
      expect(pausedNow, isTrue);
      expect(c.paused, isTrue);

      // The simulation is frozen while paused.
      final t = c.race.time;
      for (var i = 0; i < 30; i++) {
        c.update(GameConstants.dt);
      }
      expect(c.race.time, t);

      // Resuming the app does NOT silently unpause: the player taps Resume.
      c.handleAppResumed();
      expect(c.paused, isTrue);
      c.setPaused(false);
      for (var i = 0; i < 30; i++) {
        c.update(GameConstants.dt);
      }
      expect(c.race.time, greaterThan(t));
    });

    test('interrupting an already-paused race is a no-op', () {
      final c = _solo();
      addTearDown(c.dispose);
      _startRace(c);
      c.setPaused(true);
      expect(c.handleAppInterrupted(), isFalse);
      expect(c.paused, isTrue);
    });

    test('every offline mode pauses on interruption', () {
      for (final mode in <GameMode>[
        GameMode.solo,
        GameMode.practice,
        GameMode.endless,
        GameMode.tutorial,
        GameMode.tournament,
      ]) {
        final c = RaceController(
          config: RaceConfig(mode: mode, aiCount: 1),
          seed: 5,
        );
        addTearDown(c.dispose);
        c.update(GameConstants.dt);
        expect(c.handleAppInterrupted(), isTrue, reason: '$mode');
        expect(c.paused, isTrue, reason: '$mode');
      }
    });

    for (final host in <bool>[true, false]) {
      test('online ${host ? 'host' : 'guest'} race is never paused or frozen '
          'by backgrounding', () {
        final c = _online(host: host);
        addTearDown(c.dispose);
        expect(c.isOnline, isTrue);

        expect(c.handleAppInterrupted(), isFalse);
        expect(c.paused, isFalse);
        expect(c.menuOpen, isFalse);

        // The authoritative sim keeps advancing while "backgrounded".
        final wall = c.wall;
        for (var i = 0; i < 30; i++) {
          c.update(GameConstants.dt);
        }
        expect(c.wall, greaterThan(wall));

        // Resume is safe even without a connected room.
        c.handleAppResumed();
        expect(c.paused, isFalse);
      });
    }

    test('online back-menu does not freeze the match either', () {
      final c = _online();
      addTearDown(c.dispose);
      c.togglePause(); // what the Android back button does online
      expect(c.menuOpen, isTrue);
      expect(c.paused, isFalse);
      final wall = c.wall;
      for (var i = 0; i < 20; i++) {
        c.update(GameConstants.dt);
      }
      expect(c.wall, greaterThan(wall));
    });
  });
}
