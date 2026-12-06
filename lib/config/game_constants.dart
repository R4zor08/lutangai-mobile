/// Logical gameplay resolution and physics constants ported from `src/shared/game/constants.ts`.
abstract final class GameConstants {
  static const double viewW = 640;
  static const double viewH = 360;
  static const double tile = 32;
  static const double chunkW = 640;
  static const int cols = 20;

  static const double floorY = 296;
  static const double ceilY = 64;

  /// Identical logical hitbox for every character, human or AI.
  static const double runnerW = 12;
  static const double runnerH = 18;
  static const double gravity = 1500;
  static const double maxVy = 460;
  static const double switchKick = 80;

  /// Fixed 60 Hz simulation timestep.
  static const double dt = 1 / 60;

  static const double killTop = -48;
  static const double killBottom = viewH + 48;

  static const double startX = 72;
  static const double startLineX = 128;
  static const double finishLineOffset = 224;
  static const double respawnDx = 16;

  static const double trapTime = 2.5;

  /// Competitive death → respawn delay (exactly half a second).
  static const double respawnDelay = 0.5;

  /// Practice/invincible fast respawn.
  static const double respawnDelayInstant = 0.35;

  /// I-frames granted to every racer when the race officially starts (GO).
  /// Prevents countdown/loading/start-line hazards from eating lives early.
  static const double startProtect = 1.5;

  /// I-frames after a mid-race respawn so one hazard cannot chain-kill lives.
  static const double respawnProtect = 1.6;

  /// Start-line lineup and 3-light countdown durations matching `protocol.ts`.
  static const double lineupTime = 2.6;
  static const double goAfter = 0.6 + 3 * 0.7;

  static const String gameVersion = 'v1.0.0';
  static const String genVersion = 'g5';

  static const int lives = 3;
  static const double knockEverySeconds = 20;
  static const int aiStepBudget = 6000;
}
