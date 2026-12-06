/// Canonical paths for every migrated asset registered in `pubspec.yaml`.
abstract final class LutangaiAssets {
  static const List<String> characterIds = <String>[
    'ember',
    'dash',
    'leaf',
    'spark',
    'mist',
    'rush',
    'pixie',
    'wave',
  ];

  static String characterAtlas(String id) =>
      'assets/images/characters/$id/atlas.webp';
  static String characterAtlasFlame(String id) => 'characters/$id/atlas.webp';

  static String characterPortrait(String id) =>
      'assets/images/characters/$id/portrait.webp';
  static String characterPortraitFlame(String id) =>
      'characters/$id/portrait.webp';

  static const List<String> mapBackgroundFiles = <String>[
    'first-run.jpg',
    'crossing.jpg',
    'split.jpg',
    'broken.jpg',
    'final.jpg',
    'endless.jpg',
  ];

  static const String menuBackground = 'assets/images/maps/menu.jpg';
  static String mapBackground(String file) => 'assets/images/maps/$file';
  static String mapBackgroundFlame(String file) => 'maps/$file';

  static const String iconSvg = 'assets/images/ui/icon.svg';
  static const String iconMaskableSvg = 'assets/images/ui/icon-maskable.svg';
  static const String icon192Png = 'assets/images/ui/icon-192.png';
  static const String icon512Png = 'assets/images/ui/icon-512.png';
  static const String iconMaskable512Png =
      'assets/images/ui/icon-maskable-512.png';
  static const String appleTouchIconPng =
      'assets/images/ui/apple-touch-icon.png';

  static const String characterAnimationsJson =
      'assets/metadata/character_animations.json';

  static const List<String> sfxIds = <String>[
    'click',
    'danger',
    'lesson',
    'switch',
    'land',
    'death',
    'beep',
    'go',
    'sprint',
    'pad',
    'knockout',
    'perfect',
    'checkpoint',
    'overdrive',
    'chain',
    'sling',
    'bump',
    'emote',
    'orb',
    'uppercut',
    'quake',
    'knocked',
    'photo',
    'finish',
  ];

  static String sfxAsset(String id) => 'assets/audio/sfx/$id.wav';
  static String sfxFlame(String id) => 'sfx/$id.wav';

  static const List<String> musicTracks = <String>[
    'race_132bpm',
    'race_156bpm',
    'race_172bpm',
  ];

  static String musicAsset(String id) => 'assets/audio/music/$id.wav';
  static String musicFlame(String id) => 'music/$id.wav';

  static List<String> get allImageAssets => <String>[
    for (final id in characterIds) ...[
      characterAtlas(id),
      characterPortrait(id),
    ],
    for (final file in mapBackgroundFiles) mapBackground(file),
    menuBackground,
    icon192Png,
    icon512Png,
    iconMaskable512Png,
    appleTouchIconPng,
  ];

  static List<String> get allAudioAssets => <String>[
    for (final id in sfxIds) sfxAsset(id),
    for (final id in musicTracks) musicAsset(id),
  ];
}
