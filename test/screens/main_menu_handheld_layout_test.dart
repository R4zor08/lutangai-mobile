import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/core/app.dart';
import 'package:lutangai/core/theme.dart';
import 'package:lutangai/models/enums.dart';
import 'package:lutangai/providers/app_providers.dart';
import 'package:lutangai/screens/main_menu_screen.dart';
import 'package:lutangai/screens/race_setup_screen.dart';
import 'package:lutangai/services/storage_service.dart';
import 'package:lutangai/services/system_ui_service.dart';
import 'package:lutangai/widgets/menu_race_demo.dart';
import 'package:lutangai/widgets/runner_sprite.dart';

void main() {
  tearDown(() {
    SystemUi.debugForceHandheld = null;
  });

  Future<void> pumpMenu(WidgetTester tester, Size size) async {
    SystemUi.debugForceHandheld = true;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          storageServiceProvider.overrideWithValue(StorageService()),
          navigationProvider.overrideWith(
            () => NavigationNotifier(AppScreen.mainMenu),
          ),
        ],
        child: MaterialApp(
          theme: buildLutangaiTheme(),
          home: const LutangaiShell(
            enableFlameCanvas: false,
            autoAdvanceSplashAndLoading: false,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
  }

  bool labelIsHorizontal(WidgetTester tester, String label) {
    final textFinder = find.text(label);
    if (textFinder.evaluate().isEmpty) return false;
    final box = tester.renderObject<RenderBox>(textFinder.first);
    final text = tester.widget<Text>(textFinder.first);
    return box.size.width >= box.size.height &&
        text.maxLines == 1 &&
        text.softWrap == false;
  }

  testWidgets('handheld landscape: three-section layout across aspect ratios', (
    tester,
  ) async {
    for (final size in <Size>[
      const Size(740, 360), // short phone
      const Size(800, 360),
      const Size(896, 414), // iPhone landscape-ish
      const Size(1024, 480),
      const Size(1280, 720), // wide tablet
    ]) {
      await pumpMenu(tester, size);

      expect(find.byType(MainMenuScreen), findsOneWidget, reason: '$size');
      expect(find.byType(MenuRaceDemo), findsOneWidget, reason: '$size');
      expect(find.byType(RunnerSprite), findsWidgets, reason: '$size');

      for (final label in <String>[
        'Race',
        'Multiplayer',
        'Endless',
        'Leaderboards',
        'Tutorial',
        'Credits',
      ]) {
        expect(find.text(label), findsOneWidget, reason: '$label at $size');
        expect(
          labelIsHorizontal(tester, label),
          isTrue,
          reason: '$label must render horizontally at $size',
        );
      }

      expect(find.text('Change runner · profile'), findsOneWidget);
      expect(find.text('Daily run'), findsOneWidget);
      expect(find.byIcon(Icons.settings), findsOneWidget);

      expect(tester.takeException(), isNull, reason: 'no overflow at $size');
    }
  });

  testWidgets('Race submenu + Back; Solo / Points cup / Practice / Tutorial', (
    tester,
  ) async {
    await pumpMenu(tester, const Size(896, 414));

    await tester.tap(find.text('Race'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Solo race'), findsOneWidget);
    expect(find.text('Points cup'), findsOneWidget);
    expect(find.text('Practice'), findsOneWidget);
    expect(find.text('Tutorial'), findsOneWidget);
    expect(find.text('Back'), findsOneWidget);
    expect(labelIsHorizontal(tester, 'Solo race'), isTrue);

    await tester.ensureVisible(find.text('Back'));
    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Multiplayer'), findsOneWidget);
    expect(find.text('Solo race'), findsNothing);
    expect(find.text('Race'), findsOneWidget);
  });

  testWidgets('nav buttons open correct screens', (tester) async {
    await pumpMenu(tester, const Size(896, 414));

    Future<void> expectNav(String label, Finder screenFinder) async {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(screenFinder, findsWidgets, reason: 'after tapping $label');
      // Return to menu for next check.
      await pumpMenu(tester, const Size(896, 414));
    }

    await expectNav('Multiplayer', find.textContaining('LAN'));
    await expectNav('Endless', find.byType(RaceSetupScreen));
    await expectNav('Leaderboards', find.text('LEADERBOARDS'));
    await expectNav('Credits', find.text('THE RUNNERS'));

    await tester.ensureVisible(find.text('Race'));
    await tester.tap(find.text('Race'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.ensureVisible(find.text('Solo race'));
    await tester.tap(find.text('Solo race'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(RaceSetupScreen), findsOneWidget);
  });

  testWidgets('settings and character/profile drawers work', (tester) async {
    await pumpMenu(tester, const Size(896, 414));

    await tester.tap(find.byIcon(Icons.settings));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('SETTINGS'), findsOneWidget);
    expect(find.textContaining('Sound'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Close settings'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('SETTINGS'), findsNothing);

    await tester.tap(find.text('Change runner · profile'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('YOUR RUNNER'), findsOneWidget);
    expect(find.text('Nickname'), findsOneWidget);

    final wave = find.text('WAVE');
    if (wave.evaluate().isNotEmpty) {
      await tester.ensureVisible(wave);
      await tester.tap(wave);
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(tester.takeException(), isNull);

    final profileClose = find.descendant(
      of: find.byType(MainMenuScreen),
      matching: find.byIcon(Icons.close),
    );
    await tester.ensureVisible(profileClose.last);
    await tester.tap(profileClose.last);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('YOUR RUNNER'), findsNothing);
  });

  testWidgets('desktop path unchanged when not handheld', (tester) async {
    SystemUi.debugForceHandheld = false;
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          storageServiceProvider.overrideWithValue(StorageService()),
          navigationProvider.overrideWith(
            () => NavigationNotifier(AppScreen.mainMenu),
          ),
        ],
        child: MaterialApp(
          theme: buildLutangaiTheme(),
          home: const LutangaiShell(
            enableFlameCanvas: false,
            autoAdvanceSplashAndLoading: false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));

    // Desktop/web Flutter layout keeps the Phase 11 arcade buttons.
    expect(find.text('RACE'), findsOneWidget);
    expect(find.text('ONLINE / LAN'), findsOneWidget);
    expect(find.text('CHANGE RUNNER & OUTFIT'), findsOneWidget);
    expect(find.byType(MenuRaceDemo), findsNothing);
  });
}
