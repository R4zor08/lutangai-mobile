import '../models/enums.dart';

class AIProfile {
  const AIProfile({
    required this.label,
    required this.think,
    required this.reactionMin,
    required this.reactionMax,
    required this.horizon,
    required this.depth,
    required this.samples,
    required this.miss,
    required this.wrongPerSec,
    required this.confirm,
  });

  final String label;
  final double think;
  final double reactionMin;
  final double reactionMax;
  final double horizon;
  final int depth;
  final int samples;
  final double miss;
  final double wrongPerSec;
  final double confirm;

  AIProfile copyWith({
    String? label,
    double? think,
    double? reactionMin,
    double? reactionMax,
    double? horizon,
    int? depth,
    int? samples,
    double? miss,
    double? wrongPerSec,
    double? confirm,
  }) {
    return AIProfile(
      label: label ?? this.label,
      think: think ?? this.think,
      reactionMin: reactionMin ?? this.reactionMin,
      reactionMax: reactionMax ?? this.reactionMax,
      horizon: horizon ?? this.horizon,
      depth: depth ?? this.depth,
      samples: samples ?? this.samples,
      miss: miss ?? this.miss,
      wrongPerSec: wrongPerSec ?? this.wrongPerSec,
      confirm: confirm ?? this.confirm,
    );
  }
}

/// Predictive AI presets ported 1:1 from `src/shared/game/data.ts`.
/// Used by `rollout()` and `updateBrain()` in `lib/ai/ai.dart`.
abstract final class AIProfiles {
  static const Map<Difficulty, AIProfile> profiles = <Difficulty, AIProfile>{
    Difficulty.easy: AIProfile(
      label: 'Easy',
      think: 0.14,
      reactionMin: 0.15,
      reactionMax: 0.28,
      horizon: 0.7,
      depth: 1,
      samples: 3,
      miss: 0.14,
      wrongPerSec: 0.05,
      confirm: 0.3,
    ),
    Difficulty.normal: AIProfile(
      label: 'Normal',
      think: 0.11,
      reactionMin: 0.09,
      reactionMax: 0.18,
      horizon: 0.85,
      depth: 1,
      samples: 4,
      miss: 0.08,
      wrongPerSec: 0.025,
      confirm: 0.6,
    ),
    Difficulty.hard: AIProfile(
      label: 'Hard',
      think: 0.08,
      reactionMin: 0.06,
      reactionMax: 0.12,
      horizon: 1.1,
      depth: 2,
      samples: 4,
      miss: 0.03,
      wrongPerSec: 0.008,
      confirm: 0.92,
    ),
    Difficulty.expert: AIProfile(
      label: 'Expert',
      think: 0.05,
      reactionMin: 0.04,
      reactionMax: 0.08,
      horizon: 1.25,
      depth: 2,
      samples: 5,
      miss: 0.008,
      wrongPerSec: 0,
      confirm: 1.0,
    ),
  };

  static const List<String> aiNames = <String>[
    'Bolt',
    'Kidlat',
    'Hangin',
    'Tala',
    'Alon',
    'Dagat',
    'Ulan',
    'Bituin',
    'Sinag',
    'Agos',
  ];
}
