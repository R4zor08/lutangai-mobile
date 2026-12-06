import 'dart:async';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../characters/character_atlas.dart';
import '../config/asset_manifest.dart';
import '../config/game_constants.dart';
import '../core/theme.dart';
import '../maps/map_catalog.dart';
import '../models/enums.dart';
import '../services/sprite_cache.dart';

/// Phase 5B.1 Flame verification game:
/// Loads the official 1152x128 9-frame character sprite sheet and 1584x672 map
/// backdrop natively via Flame without any WebView.
class LutangaiPreviewGame extends FlameGame {
  LutangaiPreviewGame({
    String initialCharacterId = 'ember',
    String initialMapId = 'first-run',
  }) : _charId = initialCharacterId,
       _mapId = initialMapId;

  String _charId;
  String _mapId;

  SpriteComponent? _backdrop;
  SpriteAnimationComponent? _runner;
  final List<Component> _bands = <Component>[];
  bool _loaded = false;

  @override
  Color backgroundColor() => LutangaiColors.ink;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    camera.viewfinder.visibleGameSize = Vector2(
      GameConstants.viewW,
      GameConstants.viewH,
    );
    camera.viewfinder.position = Vector2(
      GameConstants.viewW / 2,
      GameConstants.viewH / 2,
    );
    camera.viewfinder.anchor = Anchor.center;

    await _rebuildScene();
    _loaded = true;
  }

  Future<void> setPreview({
    required String characterId,
    required String mapId,
  }) async {
    if (_charId == characterId && _mapId == mapId) return;
    _charId = characterId;
    _mapId = mapId;
    if (_loaded) {
      await _rebuildScene();
    }
  }

  Future<ui.Image> _loadSharedAsset(String cachePath, String flamePath) async {
    final shared =
        SpriteAssetCache.instance.imageOf(cachePath) ??
        await SpriteAssetCache.instance.load(cachePath);
    if (shared != null) return shared;
    return images.load(flamePath);
  }

  Future<void> _rebuildScene() async {
    _backdrop?.removeFromParent();
    _runner?.removeFromParent();
    for (final band in _bands) {
      band.removeFromParent();
    }
    _bands.clear();

    final mapDef = MapCatalog.byId(_mapId);
    final bgImage = await _loadSharedAsset(
      LutangaiAssets.mapBackground(mapDef.theme.bgFile),
      LutangaiAssets.mapBackgroundFlame(mapDef.theme.bgFile),
    );
    final bgSprite = Sprite(bgImage);
    final bgScale = GameConstants.viewH / bgImage.height;
    _backdrop = SpriteComponent(
      sprite: bgSprite,
      position: Vector2.zero(),
      size: Vector2(bgImage.width * bgScale, GameConstants.viewH),
      priority: 0,
    );
    world.add(_backdrop!);

    // Floor & ceiling preview bands matching logical floorY=296 and ceilY=64
    final bandPaint = Paint()..color = mapDef.theme.platDark;
    final hiPaint = Paint()..color = mapDef.theme.platHi;
    _bands.addAll(<Component>[
      RectangleComponent(
        position: Vector2(0, GameConstants.floorY),
        size: Vector2(
          GameConstants.viewW,
          GameConstants.viewH - GameConstants.floorY,
        ),
        paint: bandPaint,
        priority: 1,
      ),
      RectangleComponent(
        position: Vector2(0, GameConstants.floorY),
        size: Vector2(GameConstants.viewW, 3),
        paint: hiPaint,
        priority: 2,
      ),
      RectangleComponent(
        position: Vector2(0, 0),
        size: Vector2(GameConstants.viewW, GameConstants.ceilY),
        paint: bandPaint,
        priority: 1,
      ),
      RectangleComponent(
        position: Vector2(0, GameConstants.ceilY - 3),
        size: Vector2(GameConstants.viewW, 3),
        paint: hiPaint,
        priority: 2,
      ),
    ]);
    world.addAll(_bands);

    final atlasImage = await _loadSharedAsset(
      LutangaiAssets.characterAtlas(_charId),
      LutangaiAssets.characterAtlasFlame(_charId),
    );
    final runSpec = CharacterAtlasMeta.anims[AnimName.run]!;
    final frames = <SpriteAnimationFrame>[
      for (final idx in runSpec.frames)
        SpriteAnimationFrame(
          Sprite(
            atlasImage,
            srcPosition: Vector2(
              idx * CharacterAtlasMeta.frameSize.toDouble(),
              0,
            ),
            srcSize: Vector2.all(CharacterAtlasMeta.frameSize.toDouble()),
          ),
          1 / runSpec.fps,
        ),
    ];

    final drawSize = CharacterAtlasMeta.runnerSpriteDrawSize * 2.4;
    final anim = SpriteAnimation(frames, loop: runSpec.loop);
    _runner = SpriteAnimationComponent(
      animation: anim,
      position: Vector2(GameConstants.viewW * 0.5, GameConstants.floorY),
      size: Vector2.all(drawSize),
      anchor: Anchor(
        CharacterAtlasMeta.pivot.dx / CharacterAtlasMeta.frameSize,
        CharacterAtlasMeta.pivot.dy / CharacterAtlasMeta.frameSize,
      ),
      priority: 5,
    );
    world.add(_runner!);
  }
}
