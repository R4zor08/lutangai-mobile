import 'package:flutter/material.dart';

import '../models/character_model.dart';
import '../models/enums.dart';

/// Official LUTANGAI cast, ported 1:1 from `src/shared/game/data.ts`.
abstract final class CharacterCatalog {
  static const List<CharacterDef> all = <CharacterDef>[
    CharacterDef(
      id: 'ember',
      name: 'EMBER',
      color: Color(0xFFE8433F),
      shade: Color(0xFF9C2A2A),
      colorName: 'Red',
      fx: FxKind.fire,
      identity: 'Fire',
      look: 'Flame-red ponytail, aviator goggles, red racing jacket.',
      fxColors: <Color>[
        Color(0xFFFF5A2E),
        Color(0xFFFFB13B),
        Color(0xFFFFE07A),
      ],
      taunt: 'Too hot!',
    ),
    CharacterDef(
      id: 'dash',
      name: 'DASH',
      color: Color(0xFF2F7BF0),
      shade: Color(0xFF1D4FA8),
      colorName: 'Blue',
      fx: FxKind.wind,
      identity: 'Wind & speed',
      look: 'Spiky blue hair, white trailing headband, blue track top.',
      fxColors: <Color>[
        Color(0xFF8EC5FF),
        Color(0xFFFFFFFF),
        Color(0xFF3F8CFF),
      ],
      taunt: 'Too slow!',
    ),
    CharacterDef(
      id: 'leaf',
      name: 'LEAF',
      color: Color(0xFF4DBA3A),
      shade: Color(0xFF2E7A22),
      colorName: 'Green',
      fx: FxKind.leaf,
      identity: 'Nature',
      look: 'Long green hair with a yellow leaf clip, green hoodie.',
      fxColors: <Color>[
        Color(0xFF6FD14F),
        Color(0xFF3E9E2E),
        Color(0xFFC9F27A),
      ],
      taunt: 'Grow up!',
    ),
    CharacterDef(
      id: 'spark',
      name: 'SPARK',
      color: Color(0xFFF5B91C),
      shade: Color(0xFFB08108),
      colorName: 'Yellow',
      fx: FxKind.spark,
      identity: 'Electricity',
      look: 'White cap, star headphones, yellow star jacket.',
      fxColors: <Color>[
        Color(0xFFFFE14D),
        Color(0xFFFFF6B0),
        Color(0xFFF5B91C),
      ],
      taunt: 'Shocking!',
    ),
    CharacterDef(
      id: 'mist',
      name: 'MIST',
      color: Color(0xFF9A62EA),
      shade: Color(0xFF6640AA),
      colorName: 'Purple',
      fx: FxKind.mist,
      identity: 'Mist',
      look: 'Violet hood with a cloud badge, long flowing purple hair.',
      fxColors: <Color>[
        Color(0xFFC9A8FF),
        Color(0xFFE6D8FF),
        Color(0xFF9A62EA),
      ],
      taunt: 'Poof!',
    ),
    CharacterDef(
      id: 'rush',
      name: 'RUSH',
      color: Color(0xFFF57A1F),
      shade: Color(0xFFB3561A),
      colorName: 'Orange',
      fx: FxKind.momentum,
      identity: 'Momentum',
      look: 'Brown spiky hair, orange headband, chevron vest.',
      fxColors: <Color>[
        Color(0xFFFF9A3C),
        Color(0xFFFFD08A),
        Color(0xFFF57A1F),
      ],
      taunt: 'Keep up!',
    ),
    CharacterDef(
      id: 'pixie',
      name: 'PIXIE',
      color: Color(0xFFF45AAE),
      shade: Color(0xFFB0447C),
      colorName: 'Pink',
      fx: FxKind.heart,
      identity: 'Stars & hearts',
      look: 'Pink twin-tails with a big bow, pink skirt and sneakers.',
      fxColors: <Color>[
        Color(0xFFFF7CC4),
        Color(0xFFFFC2E3),
        Color(0xFFFFFFFF),
      ],
      taunt: 'Cute try!',
    ),
    CharacterDef(
      id: 'wave',
      name: 'WAVE',
      color: Color(0xFF22BFD0),
      shade: Color(0xFF16818C),
      colorName: 'Cyan',
      fx: FxKind.water,
      identity: 'Water',
      look: 'Cyan curling wave hair, teal zip top, aqua shoes.',
      fxColors: <Color>[
        Color(0xFF5FE0EE),
        Color(0xFFC8F7FF),
        Color(0xFF22BFD0),
      ],
      taunt: 'Wipeout!',
    ),
  ];

  static CharacterDef byId(String id) {
    for (final c in all) {
      if (c.id == id) return c;
    }
    return all.first;
  }
}
