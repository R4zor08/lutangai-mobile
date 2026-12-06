import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/config/asset_manifest.dart';
import 'package:lutangai/config/game_constants.dart';
import 'package:lutangai/game/race_controller.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/models/race_ui_models.dart';
import 'package:lutangai/providers/app_providers.dart';
import 'package:lutangai/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Runs [body] in a zone where ANY attempt to open a socket (HTTP, WebSocket,
/// raw TCP) throws. Proves the offline modes never touch the network.
Future<T> _withNoNetwork<T>(Future<T> Function() body) async {
  return IOOverrides.runZoned(
    body,
    socketConnect: (host, port, {sourceAddress, sourcePort = 0, timeout}) =>
        throw StateError(
          'Offline mode attempted a network connection to $host:$port',
        ),
    serverSocketBind:
        (address, port, {backlog = 0, v6Only = false, shared = false}) =>
            throw StateError(
              'Offline mode attempted to open a server socket on $port',
            ),
  );
}

List<File> _dartFiles(String dir) =>
    Directory(dir)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

String _norm(String p) => p.replaceAll('\\', '/');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('everything an offline race needs is bundled with the app', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();

    test('no online-auth / HTTP / remote-asset packages are dependencies', () {
      final lines = pubspec.split(RegExp(r'\r?\n'));
      final start = lines.indexWhere((l) => l.trim() == 'dependencies:');
      final end = lines.indexWhere((l) => l.trim() == 'dev_dependencies:');
      expect(start, greaterThanOrEqualTo(0));
      final names = <String>{
        for (final l in lines.sublist(start + 1, end))
          if (RegExp(r'^  [a-z_0-9]+:').hasMatch(l)) l.trim().split(':').first,
      };
      expect(names, contains('flame'));
      for (final banned in <String>[
        'http',
        'dio',
        'google_sign_in',
        'google_fonts',
        'cached_network_image',
        'connectivity_plus',
        'supabase_flutter',
        'amplify_flutter',
        'flutter_appauth',
      ]) {
        expect(
          names.contains(banned),
          isFalse,
          reason: 'unexpected online dependency "$banned"',
        );
      }
      expect(
        names.where((n) => n.startsWith('firebase')),
        isEmpty,
        reason: 'no Firebase / account backends',
      );
    });

    test('every declared asset directory exists and is non-empty', () {
      final dirs = RegExp(
        r'^    - (assets/.+/)$',
        multiLine: true,
      ).allMatches(pubspec).map((m) => m.group(1)!).toList();
      expect(dirs, isNotEmpty);
      for (final d in dirs) {
        final dir = Directory(d);
        expect(dir.existsSync(), isTrue, reason: d);
        expect(
          dir.listSync().whereType<File>().isNotEmpty,
          isTrue,
          reason: '$d is empty',
        );
      }
    });

    test('all 3 font families are bundled as local .ttf files', () {
      final fonts = RegExp(r'asset: (assets/fonts/[^\s]+)')
          .allMatches(pubspec)
          .map((m) => m.group(1)!)
          .toList();
      expect(fonts.length, greaterThanOrEqualTo(11));
      for (final f in fonts) {
        expect(File(f).existsSync(), isTrue, reason: f);
        expect(File(f).lengthSync(), greaterThan(10 * 1024), reason: f);
      }
      for (final family in <String>[
        'Barlow Condensed',
        'Inter',
        'JetBrains Mono',
      ]) {
        expect(pubspec.contains('family: $family'), isTrue, reason: family);
      }
    });

    test(
      'every sprite atlas, portrait, backdrop, sfx and music file exists',
      () {
        expect(LutangaiAssets.characterIds.length, 8);
        for (final path in <String>[
          ...LutangaiAssets.allImageAssets,
          ...LutangaiAssets.allAudioAssets,
          LutangaiAssets.characterAnimationsJson,
        ]) {
          final f = File(path);
          expect(f.existsSync(), isTrue, reason: path);
          expect(f.lengthSync(), greaterThan(0), reason: path);
        }
        // Flame loads through `assets/images/` and `assets/audio/` prefixes.
        for (final id in LutangaiAssets.characterIds) {
          expect(
            File('assets/images/${LutangaiAssets.characterAtlasFlame(id)}')
                .existsSync(),
            isTrue,
            reason: id,
          );
        }
      },
    );

    test('no screen loads remote images', () {
      for (final f in _dartFiles('lib')) {
        final src = f.readAsStringSync();
        expect(src.contains('Image.network'), isFalse, reason: f.path);
        expect(src.contains('NetworkImage'), isFalse, reason: f.path);
      }
    });

    test('network / socket code is confined to lib/networking', () {
      final offenders = <String>[];
      for (final f in _dartFiles('lib')) {
        final path = _norm(f.path);
        if (path.contains('/networking/')) continue;
        final src = f.readAsStringSync();
        if (RegExp(r"import 'dart:io'|web_socket_channel|HttpClient\(")
            .hasMatch(src)) {
          offenders.add(path);
        }
      }
      expect(offenders, isEmpty);
    });

    test('offline-mode screens do not import the networking layer', () {
      const offlineScreens = <String>[
        'splash_screen',
        'loading_screen',
        'title_screen',
        'main_menu_screen',
        'profile_screen',
        'character_selection_screen',
        'map_selection_screen',
        'race_setup_screen',
        'leaderboards_screen',
        'settings_screen',
        'credits_screen',
      ];
      for (final name in offlineScreens) {
        final src = File('lib/screens/$name.dart').readAsStringSync();
        expect(src.contains('networking/'), isFalse, reason: name);
      }
    });
  });

  group('offline modes run end to end with the network blocked', () {
    late ProviderContainer container;

    setUp(() async {
      SharedPreferences.resetStatic();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      container = ProviderContainer(
        overrides: [
          storageServiceProvider.overrideWithValue(
            await StorageService.create(),
          ),
        ],
      );
      addTearDown(container.dispose);
    });

    /// Mirrors what `RaceScreen` does: build the controller from the session.
    RaceController buildFromSession({void Function(RaceSummary)? onOver}) {
      final session = container.read(raceSessionProvider);
      return RaceController(
        config: session.config,
        seed: session.seed,
        onOver: onOver,
      );
    }

    void runFrames(RaceController c, int n) {
      for (var i = 0; i < n; i++) {
        c.update(GameConstants.dt);
      }
    }

    for (final entry in <(GameMode, RaceConfig)>[
      (
        GameMode.solo,
        const RaceConfig(
          mode: GameMode.solo,
          mapId: 'first-run',
          length: RaceLength.short,
          aiCount: 2,
        ),
      ),
      (
        GameMode.practice,
        const RaceConfig(
          mode: GameMode.practice,
          mapId: 'the-crossing',
          length: RaceLength.short,
        ),
      ),
      (GameMode.endless, const RaceConfig(mode: GameMode.endless, aiCount: 2)),
      (
        GameMode.tutorial,
        const RaceConfig(mode: GameMode.tutorial, aiCount: 1),
      ),
    ]) {
      test(
        '${entry.$1.name}: starts, simulates, finishes and records offline',
        () async {
          await _withNoNetwork(() async {
            final notifier = container.read(raceSessionProvider.notifier);
            notifier.startConfiguredRace(entry.$2);

            RaceSummary? summary;
            final c = buildFromSession(onOver: (s) => summary = s);
            addTearDown(c.dispose);

            expect(c.isOnline, isFalse);
            expect(
              c.room,
              isNull,
              reason: 'offline modes use no room/transport',
            );

            // Lineup + countdown run purely on the local clock.
            for (var i = 0; i < 60 * 12 && !c.started; i++) {
              c.update(GameConstants.dt);
            }
            expect(c.started, isTrue);
            runFrames(c, 120);
            expect(c.race.time, greaterThan(0));

            c.endNow();
            expect(summary, isNotNull);
            await container
                .read(raceSessionProvider.notifier)
                .recordRaceSummary(summary!);

            // The result is persisted locally with no authentication involved.
            final stored = container.read(storageServiceProvider).loadProfile();
            expect(stored.stats.races, 1);
          });
        },
      );
    }

    test(
      'tournament (points cup): every round runs offline and the cup completes',
      () async {
        await _withNoNetwork(() async {
          final notifier = container.read(raceSessionProvider.notifier);
          notifier.startCup(
            const RaceConfig(
              mode: GameMode.tournament,
              length: RaceLength.short,
              aiCount: 3,
            ),
          );
          expect(container.read(raceSessionProvider).cup, isNotNull);

          for (var round = 1; round <= CupState.totalRaces; round++) {
            RaceSummary? summary;
            final c = buildFromSession(onOver: (s) => summary = s);
            addTearDown(c.dispose);
            expect(c.room, isNull);
            for (var i = 0; i < 60 * 12 && !c.started; i++) {
              c.update(GameConstants.dt);
            }
            runFrames(c, 60);
            c.endNow();
            expect(summary, isNotNull, reason: 'round $round');
            await container
                .read(raceSessionProvider.notifier)
                .recordRaceSummary(summary!);

            final cup = container.read(raceSessionProvider).cup!;
            expect(cup.round, round);
            if (round < CupState.totalRaces) {
              container.read(raceSessionProvider.notifier).advanceCupOrReplay();
            } else {
              expect(cup.isOver, isTrue);
            }
          }
        });
      },
    );

    test('daily run and ghost race start offline', () async {
      await _withNoNetwork(() async {
        container.read(raceSessionProvider.notifier).startDaily();
        final c = buildFromSession();
        addTearDown(c.dispose);
        expect(c.room, isNull);
        runFrames(c, 30);
      });
    });

    test('launching the app needs no account, token or sign-in state', () {
      // Fresh install: default profile, default settings, and the navigation
      // state machine goes straight from splash to the title screen.
      final nav = container.read(navigationProvider.notifier);
      expect(container.read(navigationProvider).screen, AppScreen.splash);
      nav.finishSplash();
      nav.finishLoading();
      expect(container.read(navigationProvider).screen, AppScreen.title);
      nav.startFromTitle(); // new player -> tutorial, no network gate
      expect(container.read(navigationProvider).screen, AppScreen.tutorial);
    });

    test(
      'a failed network attempt would actually be caught by this harness',
      () async {
        await expectLater(
          _withNoNetwork(() => Socket.connect('127.0.0.1', 9)),
          throwsA(isA<StateError>()),
        );
      },
    );
  });
}
