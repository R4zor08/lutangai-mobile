import 'dart:ui';

import '../models/character_model.dart';
import '../models/enums.dart';

/// Official sprite sheet dimensions and animation metadata matching
/// `src/shared/assets/characters/index.ts`.
abstract final class CharacterAtlasMeta {
  static const int sheetWidth = 1152;
  static const int sheetHeight = 128;
  static const int frameSize = 128;
  static const int frameCount = 9;
  static const int bodyHeight = 96;
  static const Offset pivot = Offset(70, 125);
  static const double runnerSpriteDrawSize = 34;

  /// Frame meaning:
  /// - 0: stance
  /// - 1..6: run cycle
  /// - 7: gravity switch
  /// - 8: inverted tumble
  static const Map<AnimName, SpriteAnimSpec> anims = <AnimName, SpriteAnimSpec>{
    AnimName.idle: SpriteAnimSpec(
      frames: <int>[0, 0, 0, 0],
      fps: 4,
      loop: true,
    ),
    AnimName.ready: SpriteAnimSpec(
      frames: <int>[0, 4, 0, 4],
      fps: 4,
      loop: true,
    ),
    AnimName.run: SpriteAnimSpec(
      frames: <int>[1, 2, 3, 4, 5, 6],
      fps: 14,
      loop: true,
    ),
    AnimName.switchGravity: SpriteAnimSpec(
      frames: <int>[7, 7, 8, 8],
      fps: 12,
      loop: false,
    ),
    AnimName.fall: SpriteAnimSpec(frames: <int>[3], fps: 8, loop: true),
    AnimName.land: SpriteAnimSpec(
      frames: <int>[4, 1, 1, 1],
      fps: 16,
      loop: false,
    ),
    AnimName.hit: SpriteAnimSpec(
      frames: <int>[7, 7, 7, 7],
      fps: 12,
      loop: false,
    ),
    AnimName.eliminate: SpriteAnimSpec(
      frames: <int>[8, 8, 8, 8, 8, 8],
      fps: 12,
      loop: false,
    ),
    AnimName.respawn: SpriteAnimSpec(
      frames: <int>[0, 0, 0, 0, 0, 0],
      fps: 12,
      loop: false,
    ),
    AnimName.victory: SpriteAnimSpec(
      frames: <int>[7, 0, 7, 0, 7, 0],
      fps: 6,
      loop: true,
    ),
  };

  static Rect frameSrcRect(int frameIndex) {
    final clamped = frameIndex.clamp(0, frameCount - 1);
    return Rect.fromLTWH(
      clamped * frameSize.toDouble(),
      0,
      frameSize.toDouble(),
      frameSize.toDouble(),
    );
  }
}
