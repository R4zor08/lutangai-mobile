import 'package:flutter/services.dart';

import 'enums.dart';

class GameSettings {
  const GameSettings({
    this.soundEnabled = true,
    this.music = 0.8,
    this.sfx = 1.0,
    this.quality = Quality.high,
    this.haptics = true,
    this.leftHanded = false,
    this.colourAssist = false,
    this.keys = const <ControlAction, String?>{
      ControlAction.flip: null,
      ControlAction.sprint: null,
      ControlAction.skill: null,
    },
  });

  final bool soundEnabled;
  final double music;
  final double sfx;
  final Quality quality;
  final bool haptics;
  final bool leftHanded;
  final bool colourAssist;
  final Map<ControlAction, String?> keys;

  String effectiveCode(ControlAction action) =>
      keys[action] ?? SettingsCatalog.builtIn[action]!.first;

  String primaryKeyLabel(ControlAction action) =>
      SettingsCatalog.keyName(effectiveCode(action));

  bool get hasCustomKeys => keys.values.any((v) => v != null && v.isNotEmpty);

  ControlAction? actionForCode(String code) {
    for (final a in ControlAction.values) {
      if (keys[a] == code) return a;
    }
    final customBound = keys.values.whereType<String>().toSet();
    for (final a in ControlAction.values) {
      if (SettingsCatalog.builtIn[a]!.contains(code) &&
          !customBound.contains(code)) {
        return a;
      }
    }
    return null;
  }

  GameSettings copyWith({
    bool? soundEnabled,
    double? music,
    double? sfx,
    Quality? quality,
    bool? haptics,
    bool? leftHanded,
    bool? colourAssist,
    Map<ControlAction, String?>? keys,
  }) {
    return GameSettings(
      soundEnabled: soundEnabled ?? this.soundEnabled,
      music: music ?? this.music,
      sfx: sfx ?? this.sfx,
      quality: quality ?? this.quality,
      haptics: haptics ?? this.haptics,
      leftHanded: leftHanded ?? this.leftHanded,
      colourAssist: colourAssist ?? this.colourAssist,
      keys: keys ?? this.keys,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'soundEnabled': soundEnabled,
    'music': music,
    'sfx': sfx,
    'quality': quality.name,
    'haptics': haptics,
    'leftHanded': leftHanded,
    'colourAssist': colourAssist,
    'keys': <String, String?>{
      for (final entry in keys.entries) entry.key.name: entry.value,
    },
  };

  /// Tolerant decoding: a wrongly-typed field falls back to its default
  /// instead of discarding every saved preference.
  factory GameSettings.fromJson(Map<String, dynamic> json) {
    bool b(String key, bool fallback) {
      final v = json[key];
      return v is bool ? v : fallback;
    }

    double d(String key, double fallback) {
      final v = json[key];
      if (v is! num) return fallback;
      final x = v.toDouble();
      return x.isNaN ? fallback : x.clamp(0.0, 1.0).toDouble();
    }

    final rawKeys = json['keys'] is Map
        ? Map<String, dynamic>.from(json['keys'] as Map)
        : const <String, dynamic>{};
    return GameSettings(
      soundEnabled: b('soundEnabled', true),
      music: d('music', 0.8),
      sfx: d('sfx', 1.0),
      quality: Quality.values.firstWhere(
        (q) => q.name == json['quality'],
        orElse: () => Quality.high,
      ),
      haptics: b('haptics', true),
      leftHanded: b('leftHanded', false),
      colourAssist: b('colourAssist', false),
      keys: <ControlAction, String?>{
        for (final a in ControlAction.values)
          a: rawKeys[a.name] is String ? rawKeys[a.name] as String : null,
      },
    );
  }
}

abstract final class SettingsCatalog {
  static const Map<ControlAction, List<String>> builtIn =
      <ControlAction, List<String>>{
        ControlAction.flip: <String>[
          'Space',
          'ArrowUp',
          'ArrowDown',
          'KeyW',
          'KeyS',
          'Enter',
        ],
        ControlAction.sprint: <String>[
          'ShiftLeft',
          'ShiftRight',
          'KeyD',
          'ArrowRight',
        ],
        ControlAction.skill: <String>['KeyE', 'KeyF'],
      };

  static String logicalKeyToCode(LogicalKeyboardKey key) {
    final label = key.keyLabel;
    if (key == LogicalKeyboardKey.space) return 'Space';
    if (key == LogicalKeyboardKey.enter) return 'Enter';
    if (key == LogicalKeyboardKey.arrowUp) return 'ArrowUp';
    if (key == LogicalKeyboardKey.arrowDown) return 'ArrowDown';
    if (key == LogicalKeyboardKey.arrowLeft) return 'ArrowLeft';
    if (key == LogicalKeyboardKey.arrowRight) return 'ArrowRight';
    if (key == LogicalKeyboardKey.shiftLeft) return 'ShiftLeft';
    if (key == LogicalKeyboardKey.shiftRight) return 'ShiftRight';
    if (key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight) {
      return 'ControlLeft';
    }
    if (label.length == 1) {
      final upper = label.toUpperCase();
      if (RegExp(r'^[A-Z]$').hasMatch(upper)) return 'Key$upper';
      if (RegExp(r'^[0-9]$').hasMatch(upper)) return 'Digit$upper';
    }
    return label.isEmpty ? 'Key' : label;
  }

  static String keyName(String? code) {
    if (code == null || code.isEmpty) return '—';
    if (code.startsWith('Key')) return code.substring(3);
    if (code.startsWith('Digit')) return code.substring(5);
    if (code.startsWith('Arrow')) return '${code.substring(5)} arrow';
    if (code.startsWith('Shift')) return 'Shift';
    if (code.startsWith('Control')) return 'Ctrl';
    if (code.startsWith('Alt')) return 'Alt';
    return code;
  }
}
