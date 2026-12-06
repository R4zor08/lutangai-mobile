import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/characters/character_atlas.dart';
import 'package:lutangai/characters/character_catalog.dart';
import 'package:lutangai/config/asset_manifest.dart';
import 'package:lutangai/models/enums.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all 8 official runners match React catalog identities and order', () {
    expect(CharacterCatalog.all.map((c) => c.id).toList(), <String>[
      'ember',
      'dash',
      'leaf',
      'spark',
      'mist',
      'rush',
      'pixie',
      'wave',
    ]);
    expect(CharacterCatalog.byId('ember').taunt, 'Too hot!');
    expect(CharacterCatalog.byId('wave').taunt, 'Wipeout!');
    expect(CharacterCatalog.byId('unknown').id, 'ember');
  });

  test(
    'sprite metadata preserves frame size, pivot, and animation sequences',
    () async {
      expect(CharacterAtlasMeta.frameSize, 128);
      expect(CharacterAtlasMeta.sheetWidth, 1152);
      expect(CharacterAtlasMeta.sheetHeight, 128);
      expect(CharacterAtlasMeta.frameCount, 9);
      expect(CharacterAtlasMeta.bodyHeight, 96);
      expect(CharacterAtlasMeta.pivot, const Offset(70, 125));

      expect(
        CharacterAtlasMeta.frameSrcRect(0),
        const Rect.fromLTWH(0, 0, 128, 128),
      );
      expect(
        CharacterAtlasMeta.frameSrcRect(8),
        const Rect.fromLTWH(1024, 0, 128, 128),
      );

      final jsonMap = jsonDecode(
        await rootBundle.loadString(LutangaiAssets.characterAnimationsJson),
      ) as Map<String, dynamic>;
      final animsJson = jsonMap['animations'] as Map<String, dynamic>;

      expect(CharacterAtlasMeta.anims[AnimName.run]!.frames, <int>[
        1,
        2,
        3,
        4,
        5,
        6,
      ]);
      expect(CharacterAtlasMeta.anims[AnimName.run]!.fps, 14);
      expect(animsJson['run']['frames'], <int>[1, 2, 3, 4, 5, 6]);
      expect(animsJson['switch']['frames'], <int>[7, 7, 8, 8]);
      expect(animsJson['victory']['fps'], 6);
    },
  );
}
