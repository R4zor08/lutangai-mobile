import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/characters/character_atlas.dart';
import 'package:lutangai/config/asset_manifest.dart';

Future<ui.Image> _decodeImageAsset(String path) async {
  final data = await rootBundle.load(path);
  final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
  final frame = await codec.getNextFrame();
  return frame.image;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'all 8 character atlases and portraits exist with exact dimensions',
    () async {
      expect(LutangaiAssets.characterIds.length, 8);
      for (final id in LutangaiAssets.characterIds) {
        final atlas = await _decodeImageAsset(
          LutangaiAssets.characterAtlas(id),
        );
        expect(
          atlas.width,
          CharacterAtlasMeta.sheetWidth,
          reason: '$id atlas width',
        );
        expect(
          atlas.height,
          CharacterAtlasMeta.sheetHeight,
          reason: '$id atlas height',
        );

        final portrait = await _decodeImageAsset(
          LutangaiAssets.characterPortrait(id),
        );
        expect(portrait.width, 128, reason: '$id portrait width');
        expect(portrait.height, 128, reason: '$id portrait height');
      }
    },
  );

  test(
    'all 6 map backdrops and menu backdrop load with expected dimensions',
    () async {
      expect(LutangaiAssets.mapBackgroundFiles.length, 6);
      for (final file in LutangaiAssets.mapBackgroundFiles) {
        final img = await _decodeImageAsset(LutangaiAssets.mapBackground(file));
        expect(img.width, 1584, reason: '$file width');
        expect(img.height, 672, reason: '$file height');
      }
      final menu = await _decodeImageAsset(LutangaiAssets.menuBackground);
      expect(menu.width, 1376);
      expect(menu.height, 768);
    },
  );

  test(
    'UI icons, metadata JSON, and all WAV audio assets load from rootBundle',
    () async {
      for (final path in <String>[
        LutangaiAssets.iconSvg,
        LutangaiAssets.iconMaskableSvg,
        LutangaiAssets.icon192Png,
        LutangaiAssets.icon512Png,
        LutangaiAssets.iconMaskable512Png,
        LutangaiAssets.appleTouchIconPng,
      ]) {
        final data = await rootBundle.load(path);
        expect(data.lengthInBytes, greaterThan(0), reason: path);
      }

      final metaStr = await rootBundle.loadString(
        LutangaiAssets.characterAnimationsJson,
      );
      final meta = jsonDecode(metaStr) as Map<String, dynamic>;
      expect(meta['sheetWidth'], 1152);
      expect(meta['sheetHeight'], 128);
      expect(meta['frameWidth'], 128);
      expect(meta['frameCount'], 9);

      for (final path in LutangaiAssets.allAudioAssets) {
        final data = await rootBundle.load(path);
        final bytes = data.buffer.asUint8List();
        expect(bytes.length, greaterThan(44), reason: path);
        expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF', reason: path);
        expect(
          String.fromCharCodes(bytes.sublist(8, 12)),
          'WAVE',
          reason: path,
        );
      }
    },
  );
}
