import '../models/enums.dart';
import 'character_catalog.dart';

class EmoteDef {
  const EmoteDef({required this.id, required this.label, required this.pose});

  final String id;
  final String label;
  final RunnerPose pose;
}

/// Four start-line / finish-line emotes ported 1:1 from `EMOTES` in `src/shared/game/data.ts`.
abstract final class EmoteCatalog {
  static const List<EmoteDef> all = <EmoteDef>[
    EmoteDef(id: 'taunt', label: 'Taunt', pose: RunnerPose.ready),
    EmoteDef(id: 'gg', label: 'GG', pose: RunnerPose.victory),
    EmoteDef(id: 'wow', label: 'Whoa!', pose: RunnerPose.hit),
    EmoteDef(id: 'again', label: 'Again!', pose: RunnerPose.idle),
  ];

  static String textFor(String charId, int index) {
    if (index == 0) {
      return CharacterCatalog.byId(charId).taunt;
    }
    if (index >= 0 && index < all.length) {
      return all[index].label;
    }
    return '';
  }
}
