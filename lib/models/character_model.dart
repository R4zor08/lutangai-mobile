import 'package:flutter/material.dart';

import 'enums.dart';

class CharacterDef {
  const CharacterDef({
    required this.id,
    required this.name,
    required this.color,
    required this.shade,
    required this.colorName,
    required this.fx,
    required this.identity,
    required this.look,
    required this.fxColors,
    required this.taunt,
  });

  final String id;
  final String name;
  final Color color;
  final Color shade;
  final String colorName;
  final FxKind fx;
  final String identity;
  final String look;
  final List<Color> fxColors;
  final String taunt;

  String get atlasAsset => 'assets/images/characters/$id/atlas.webp';
  String get portraitAsset => 'assets/images/characters/$id/portrait.webp';
}

class SpriteAnimSpec {
  const SpriteAnimSpec({
    required this.frames,
    required this.fps,
    required this.loop,
  });

  final List<int> frames;
  final int fps;
  final bool loop;
}
