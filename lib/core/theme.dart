import 'package:flutter/material.dart';

/// Color tokens matching `src/248Qb35YXFVnUtBMXK6ZF5.prototype/index.css`.
abstract final class LutangaiColors {
  static const Color bg = Color(0xFF171C24);
  static const Color bg2 = Color(0xFF252C36);
  static const Color surface = Color(0xFF343D49);
  static const Color surfaceHi = Color(0xFF3F4957);
  static const Color plat = Color(0xFF687586);
  static const Color platHi = Color(0xFFB8C4D1);
  static const Color accent = Color(0xFFFFC928);
  static const Color accentHi = Color(0xFFFFD655);
  static const Color shield = Color(0xFF5FE1FF);
  static const Color ink = Color(0xFF11151B);
  static const Color text = Color(0xFFFFFFFF);
  static const Color muted = Color(0xFFA9B3C1);
  static const Color success = Color(0xFF65C94D);
  static const Color danger = Color(0xFFE84B4B);
}

abstract final class LutangaiFonts {
  static const String display = 'Barlow Condensed';
  static const String sans = 'Inter';
  static const String mono = 'JetBrains Mono';
}

ThemeData buildLutangaiTheme() {
  const scheme = ColorScheme.dark(
    brightness: Brightness.dark,
    primary: LutangaiColors.accent,
    onPrimary: LutangaiColors.ink,
    secondary: LutangaiColors.shield,
    onSecondary: LutangaiColors.ink,
    surface: LutangaiColors.bg2,
    onSurface: LutangaiColors.text,
    error: LutangaiColors.danger,
    onError: LutangaiColors.text,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: LutangaiColors.bg,
    fontFamily: LutangaiFonts.sans,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: LutangaiColors.accentHi,
      selectionColor: LutangaiColors.shield.withValues(alpha: 0.35),
      selectionHandleColor: LutangaiColors.accent,
    ),
    textTheme: const TextTheme(
      displayLarge: TextStyle(
        fontFamily: LutangaiFonts.display,
        fontWeight: FontWeight.w900,
        fontStyle: FontStyle.italic,
        color: LutangaiColors.text,
      ),
      headlineMedium: TextStyle(
        fontFamily: LutangaiFonts.display,
        fontWeight: FontWeight.w800,
        color: LutangaiColors.text,
      ),
      titleLarge: TextStyle(
        fontFamily: LutangaiFonts.display,
        fontWeight: FontWeight.w700,
        color: LutangaiColors.text,
      ),
      bodyMedium: TextStyle(
        fontFamily: LutangaiFonts.sans,
        fontWeight: FontWeight.w400,
        color: LutangaiColors.text,
      ),
      bodySmall: TextStyle(
        fontFamily: LutangaiFonts.sans,
        fontWeight: FontWeight.w400,
        color: LutangaiColors.muted,
      ),
      labelLarge: TextStyle(
        fontFamily: LutangaiFonts.display,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
      ),
    ),
  );
}
