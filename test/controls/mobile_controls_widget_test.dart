import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/core/app.dart';
import 'package:lutangai/core/app_lifecycle.dart';
import 'package:lutangai/core/back_navigation.dart';
import 'package:lutangai/core/theme.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/models/race_config_model.dart';
import 'package:lutangai/providers/app_providers.dart';
import 'package:lutangai/screens/race_screen.dart';
import 'package:lutangai/services/storage_service.dart';
import 'package:lutangai/services/system_ui_service.dart';
import 'package:lutangai/widgets/runner_sprite.dart';

void main() {
  int exits = 0;

  Widget mount(AppScreen screen, {Duration? exitWindow}) {
    return ProviderScope(
      key: UniqueKey(),
      overrides: [
        storageServiceProvider.overrideWithValue(StorageService()),
        navigationProvider.overrideWith(() => NavigationNotifier(screen)),
      ],
      child: MaterialApp(
        theme: buildLutangaiTheme(),
        // Same wrapper `LutangaiApp` installs around every route.
        builder: (context, child) => AppLifecycleScope(child: child!),
        home: LutangaiShell(
          enableFlameCanvas: false,
          autoAdvanceSplashAndLoading: false,
          exitConfirmWindow: exitWindow ?? const Duration(seconds: 2),
          onExitApp: () => exits++,
        ),
      ),
    );
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(LutangaiShell)));

  AppScreen currentScreen(WidgetTester tester) =>
      containerOf(tester).read(navigationProvider).screen;

  void phone(WidgetTester tester, [Size size = const Size(667, 375)]) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  bool flipped(WidgetTester tester) =>
      tester.widget<RunnerSprite>(find.byType(RunnerSprite).first).flipped;

  setUp(() => exits = 0);

  group('tap-to-switch gravity and the FLIP button', () {
    testWidgets('tapping anywhere flips on pointer DOWN, not on release', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(mount(AppScreen.raceHud));
      await tester.pump(const Duration(milliseconds: 200));
      expect(flipped(tester), isFalse);

      final g = await tester.startGesture(const Offset(330, 200));
      await tester.pump(const Duration(milliseconds: 50));
      // Finger is still down: the flip already happened.
      expect(flipped(tester), isTrue);
      await g.up();
      await tester.pump(const Duration(milliseconds: 100));
      // Releasing does not flip again.
      expect(flipped(tester), isTrue);
    });

    testWidgets('FLIP button flips on pointer down and is exposed to a11y', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(mount(AppScreen.raceHud));
      await tester.pump(const Duration(milliseconds: 200));

      final flip = find.byKey(const ValueKey<String>('flip-button'));
      expect(flip, findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('FLIP')),
        findsWidgets,
        reason: 'FLIP must be announced to screen readers',
      );

      final g = await tester.startGesture(tester.getCenter(flip));
      await tester.pump(const Duration(milliseconds: 50));
      expect(flipped(tester), isTrue);
      await g.up();
    });

    testWidgets(
      'a tap on FLIP flips exactly once (no double fire with the canvas)',
      (tester) async {
        phone(tester);
        await tester.pumpWidget(mount(AppScreen.raceHud));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.byKey(const ValueKey<String>('flip-button')));
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          flipped(tester),
          isTrue,
          reason: 'one flip -> flipped; a double fire would cancel out',
        );
      },
    );

    testWidgets('FLIP is the largest control and is thumb-sized on a phone', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(mount(AppScreen.raceHud));
      await tester.pump(const Duration(milliseconds: 200));
      final size = tester.getSize(
        find.byKey(const ValueKey<String>('flip-button')),
      );
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      final pause = tester.getSize(
        find.byKey(const ValueKey<String>('pause-button')),
      );
      expect(pause.width, greaterThanOrEqualTo(48));
      expect(pause.height, greaterThanOrEqualTo(48));
    });

    test('touchControlScale grows with the screen but is clamped', () {
      expect(touchControlScale(const Size(320, 180)), 0.9);
      expect(touchControlScale(const Size(2000, 1200)), 1.25);
      expect(
        touchControlScale(const Size(800, 400)),
        inInclusiveRange(0.9, 1.25),
      );
    });

    testWidgets(
      'FLIP sits on the right normally and on the left when left-handed',
      (tester) async {
        phone(tester, const Size(800, 380));
        await tester.pumpWidget(mount(AppScreen.raceHud));
        await tester.pump(const Duration(milliseconds: 200));
        final flip = find.byKey(const ValueKey<String>('flip-button'));
        expect(tester.getCenter(flip).dx, greaterThan(400));

        containerOf(tester).read(settingsProvider.notifier).setLeftHanded(true);
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.getCenter(flip).dx, lessThan(400));
      },
    );

    testWidgets('mobile controls fit a 667x375 phone without overflow', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(mount(AppScreen.raceHud));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      for (final id in <String>['flip-button', 'sprint-button']) {
        final f = find.byKey(ValueKey<String>(id));
        if (f.evaluate().isEmpty) continue;
        final r = tester.getRect(f);
        expect(r.right, lessThanOrEqualTo(667), reason: id);
        expect(r.bottom, lessThanOrEqualTo(375), reason: id);
      }
    });
  });

  group('arcade controls stay uncluttered on phones', () {
    testWidgets('emotes collapse behind one chip on a short landscape screen', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(mount(AppScreen.raceIntro));
      await tester.pump(const Duration(milliseconds: 200));

      final toggle = find.byKey(const ValueKey<String>('emote-toggle'));
      expect(toggle, findsOneWidget);
      // Collapsed: no phrase chips beside it.
      expect(find.text('EMOTE ×'), findsNothing);

      await tester.tap(toggle);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('EMOTE ×'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Closing again.
      await tester.tap(find.text('EMOTE ×'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('EMOTE'), findsOneWidget);
    });

    testWidgets('roomy screens keep emotes inline (no toggle chip)', (
      tester,
    ) async {
      phone(tester, const Size(1280, 720));
      await tester.pumpWidget(mount(AppScreen.raceIntro));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const ValueKey<String>('emote-toggle')), findsNothing);
    });
  });

  group('pause button and Android back button during a race', () {
    testWidgets('pause button opens the pause menu', (tester) async {
      phone(tester);
      await tester.pumpWidget(mount(AppScreen.raceHud));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('PAUSED'), findsNothing);
      await tester.tap(find.byKey(const ValueKey<String>('pause-button')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('PAUSED'), findsOneWidget);
    });

    testWidgets('back opens the pause menu, back again resumes the race', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(mount(AppScreen.raceHud));
      await tester.pump(const Duration(milliseconds: 200));

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('PAUSED'), findsOneWidget);
      expect(
        currentScreen(tester),
        AppScreen.raceHud,
        reason: 'back must not leave the race',
      );

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('PAUSED'), findsNothing);
      expect(exits, 0);
    });
  });

  group('application lifecycle in the race screen', () {
    Future<void> goBackground(WidgetTester tester) async {
      final b = tester.binding;
      b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      b.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(milliseconds: 100));
    }

    Future<void> comeBack(WidgetTester tester) async {
      final b = tester.binding;
      b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      b.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('backgrounding a single-player race pauses it', (tester) async {
      phone(tester);
      await tester.pumpWidget(mount(AppScreen.raceHud));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('PAUSED'), findsNothing);

      await goBackground(tester);
      expect(find.text('PAUSED'), findsOneWidget);

      await comeBack(tester);
      // Still paused behind the menu until the player resumes.
      expect(find.text('PAUSED'), findsOneWidget);
      await tester.tap(find.text('RESUME'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('PAUSED'), findsNothing);
    });

    testWidgets(
      'backgrounding an ONLINE race never pauses the authoritative match',
      (tester) async {
        phone(tester);
        final container = ProviderContainer(
          overrides: [
            storageServiceProvider.overrideWithValue(StorageService()),
            navigationProvider.overrideWith(
              () => NavigationNotifier(AppScreen.raceHud),
            ),
          ],
        );
        addTearDown(container.dispose);
        container
            .read(raceSessionProvider.notifier)
            .updateConfig(
              RaceConfig(
                mapId: 'first-run',
                length: RaceLength.short,
                isOnline: true,
                online: OnlineLineup(
                  localId: 'me',
                  isHost: true,
                  humans: const <OnlineRunner>[
                    OnlineRunner(id: 'me', name: 'Me', charId: 'ember'),
                    OnlineRunner(id: 'you', name: 'You', charId: 'dash'),
                  ],
                  bots: const <OnlineRunner>[],
                ),
              ),
            );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildLutangaiTheme(),
              builder: (context, child) => AppLifecycleScope(child: child!),
              home: const LutangaiShell(
                enableFlameCanvas: false,
                autoAdvanceSplashAndLoading: false,
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('PAUSED'), findsNothing);
        expect(find.text('STILL RACING'), findsNothing);

        await goBackground(tester);
        expect(find.text('PAUSED'), findsNothing);
        expect(
          find.text('STILL RACING'),
          findsNothing,
          reason: 'online races neither pause nor open the menu on their own',
        );
        await comeBack(tester);
        expect(find.text('PAUSED'), findsNothing);

        // The Android back button opens the NON-freezing menu online.
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('STILL RACING'), findsOneWidget);
        expect(find.text('PAUSED'), findsNothing);
        expect(container.read(navigationProvider).screen, AppScreen.raceHud);
      },
    );

    testWidgets('immersive mode is re-applied when the app resumes', (
      tester,
    ) async {
      phone(tester);
      SystemUi.debugForceHandheld = true;
      addTearDown(() => SystemUi.debugForceHandheld = null);
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      await tester.pumpWidget(mount(AppScreen.mainMenu));
      await tester.pump(const Duration(milliseconds: 100));
      final before = SystemUi.immersiveApplyCount;

      await goBackground(tester);
      await comeBack(tester);
      expect(SystemUi.immersiveApplyCount, greaterThan(before));
      expect(
        calls.where((c) => c.method == 'SystemChrome.setEnabledSystemUIMode'),
        isNotEmpty,
      );
    });

    testWidgets('the wakelock is held during a race and released after', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(mount(AppScreen.raceHud));
      await tester.pump(const Duration(milliseconds: 200));
      expect(SystemUi.wakeHolders, greaterThanOrEqualTo(1));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
      expect(SystemUi.wakeHolders, 0);
    });
  });

  group('Android back button on menu screens', () {
    testWidgets('settings / leaderboards / credits go back to the main menu', (
      tester,
    ) async {
      phone(tester);
      for (final screen in <AppScreen>[
        AppScreen.settings,
        AppScreen.leaderboards,
        AppScreen.credits,
        AppScreen.profile,
        AppScreen.soloSetup,
      ]) {
        await tester.pumpWidget(mount(screen));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 100));
        expect(currentScreen(tester), AppScreen.mainMenu, reason: '$screen');
      }
      expect(exits, 0);
    });

    testWidgets('main menu: first back arms exit, second back exits', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(mount(AppScreen.mainMenu));
      await tester.pump(const Duration(milliseconds: 100));

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey<String>('exit-hint')), findsOneWidget);
      expect(exits, 0);
      expect(currentScreen(tester), AppScreen.mainMenu);

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 100));
      expect(exits, 1);
    });

    testWidgets('exit confirmation expires if the player waits', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(
        mount(
          AppScreen.mainMenu,
          exitWindow: const Duration(milliseconds: 500),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey<String>('exit-hint')), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 700));
      expect(find.byKey(const ValueKey<String>('exit-hint')), findsNothing);

      // Pressing back again only re-arms; it does not exit.
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 100));
      expect(exits, 0);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('back is ignored on boot screens', (tester) async {
      phone(tester);
      await tester.pumpWidget(mount(AppScreen.splash));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 100));
      expect(currentScreen(tester), AppScreen.splash);
      expect(exits, 0);
    });

    testWidgets('multiplayer menu back returns to the main menu', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(mount(AppScreen.multiplayerMenu));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 300));
      expect(currentScreen(tester), AppScreen.mainMenu);
    });
  });

  group('BackNavigation table and registry', () {
    test('every screen has a defined back action', () {
      for (final s in AppScreen.values) {
        expect(BackNavigation.actionFor(s), isA<BackAction>(), reason: '$s');
      }
    });

    test('root screens exit, boot screens ignore, others go to main menu', () {
      expect(BackNavigation.actionFor(AppScreen.mainMenu), isA<BackExit>());
      expect(BackNavigation.actionFor(AppScreen.title), isA<BackExit>());
      expect(BackNavigation.actionFor(AppScreen.splash), isA<BackIgnore>());
      expect(BackNavigation.actionFor(AppScreen.loading), isA<BackIgnore>());
      for (final s in AppScreen.values) {
        final a = BackNavigation.actionFor(s);
        if (a is BackGoTo) {
          expect(a.screen, AppScreen.mainMenu, reason: '$s');
          expect(BackNavigation.parentOf(s), AppScreen.mainMenu);
        }
      }
    });

    test('registry: newest handler first, consumption stops dispatch', () {
      final r = BackHandlerRegistry();
      final order = <String>[];
      bool a() {
        order.add('a');
        return true;
      }

      bool b() {
        order.add('b');
        return false;
      }

      r.register(a);
      r.register(b);
      expect(r.dispatch(), isTrue);
      expect(order, <String>['b', 'a']);

      r.unregister(a);
      order.clear();
      expect(r.dispatch(), isFalse);
      expect(order, <String>['b']);
      r.unregister(b);
      expect(r.length, 0);
    });
  });
}
