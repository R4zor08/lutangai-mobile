import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lutangai/game/lutangai_preview_game.dart';
import 'package:lutangai/screens/phase5b1_shell_screen.dart';
import 'package:lutangai/core/theme.dart';

void main() {
  testWidgets(
    'Phase5B1ShellScreen renders cleanly on desktop & compact landscape viewports',
    (tester) async {
      for (final viewport in <Size>[
        const Size(1280, 720),
        const Size(800, 480),
      ]) {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildLutangaiTheme(),
              home: const Phase5B1ShellScreen(enableFlameCanvas: false),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('PHASE 5B.1 · FLUTTER + FLAME READY'), findsOneWidget);
        expect(find.text('TEST SFX'), findsOneWidget);
        expect(find.text('EMBER'), findsOneWidget);
        expect(find.text('01 FIRST RUN'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('WAVE'),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('WAVE'), findsOneWidget);
      }

      tester.view.physicalSize = const Size(1280, 720);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildLutangaiTheme(),
            home: const Phase5B1ShellScreen(enableFlameCanvas: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('DASH'));
      await tester.pump();
      expect(find.textContaining('DASH (Wind & speed)'), findsOneWidget);

      await tester.tap(find.text('02 THE CROSSING'));
      await tester.pump();
      expect(find.textContaining('02 THE CROSSING'), findsWidgets);

      tester.view.reset();
    },
  );

  test(
    'LutangaiPreviewGame loads Flame backdrop and sprite atlas without errors',
    () async {
      final game = LutangaiPreviewGame();
      game.onGameResize(Vector2(640, 360));
      await game.onLoad();
      expect(game.world.children.length, 6);
      await game.setPreview(characterId: 'wave', mapId: 'endless-run');
      expect(game.world.children.length, 6);
    },
  );
}
