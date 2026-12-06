import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/asset_manifest.dart';

/// Shared decoded `ui.Image` cache for all migrated character atlases,
/// map backdrops, and menu backdrop so widgets & Flame canvases share GPU images.
class SpriteAssetCache extends ChangeNotifier {
  SpriteAssetCache._();

  static final SpriteAssetCache instance = SpriteAssetCache._();

  final Map<String, ui.Image> _images = <String, ui.Image>{};
  final Map<String, Future<ui.Image?>> _inFlight =
      <String, Future<ui.Image?>>{};
  int _decodeCount = 0;

  int get decodedImageCount => _images.length;
  int get totalDecodeCalls => _decodeCount;

  int get estimatedGpuBytes {
    var total = 0;
    for (final img in _images.values) {
      total += img.width * img.height * 4;
    }
    return total;
  }

  ui.Image? imageOf(String assetPath) => _images[assetPath];

  ui.Image? ensureLoaded(String assetPath) {
    final cached = _images[assetPath];
    if (cached != null) return cached;
    _inFlight.putIfAbsent(assetPath, () => _decodeAsset(assetPath));
    return null;
  }

  Future<ui.Image?> load(String assetPath) {
    final cached = _images[assetPath];
    if (cached != null) return Future<ui.Image?>.value(cached);
    return _inFlight.putIfAbsent(assetPath, () => _decodeAsset(assetPath));
  }

  Future<ui.Image?> _decodeAsset(String assetPath) async {
    try {
      final bytes = await rootBundle.load(assetPath);
      final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      _decodeCount++;
      _images[assetPath] = frame.image;
      _inFlight.remove(assetPath);
      notifyListeners();
      return frame.image;
    } catch (err) {
      _inFlight.remove(assetPath);
      debugPrint('SpriteAssetCache failed for $assetPath: $err');
      return null;
    }
  }

  static List<String> get preloadPaths => <String>[
    for (final id in LutangaiAssets.characterIds)
      LutangaiAssets.characterAtlas(id),
    for (final file in LutangaiAssets.mapBackgroundFiles)
      LutangaiAssets.mapBackground(file),
    LutangaiAssets.menuBackground,
  ];

  Future<void> preloadAll({void Function(double progress)? onProgress}) async {
    final paths = preloadPaths;
    if (paths.isEmpty) {
      onProgress?.call(1.0);
      return;
    }
    var done = 0;
    await Future.wait<void>(
      paths.map((path) async {
        await load(path);
        done++;
        onProgress?.call((done / paths.length).clamp(0.0, 1.0));
      }),
    );
  }
}
