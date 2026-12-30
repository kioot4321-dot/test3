import 'package:flutter/material.dart';

class PatrolColors {
  static const Color bgOuter = Color(0xFF020617);
  static const Color bgMain = Color(0xFF0A0F1D);
  static const Color bgShell = Color(0xFF0F172A);
  static const Color surfaceSlate = Color(0xFF1E293B);
  static const Color surfaceDark = Color(0xFF1E1E1E);
  static const Color surfaceElevated = Color(0xFF282A2D);
  static const Color borderDark = Color(0xFF3C4043);
  static const Color borderSlate = Color(0xFF334155);

  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFFBDC1C6);
  static const Color textMuted = Color(0xFF9AA0A6);

  static const Color accentBlue = Color(0xFF8AB4F8);
  static const Color primaryBlue = Color(0xFF1A73E8);
  static const Color blueTintBg = Color(0xFF172B4D);

  static const Color dangerRed = Color(0xFFF28B82);
  static const Color dangerStrong = Color(0xFFD93025);
  static const Color dangerBg = Color(0xFF3C1E1E);

  static const Color warningAmber = Color(0xFFFDD663);
  static const Color warningBg = Color(0xFF38311A);

  static const Color successEmerald = Color(0xFF34D399);
  static const Color successStrong = Color(0xFF059669);
  static const Color successBg = Color(0xFF064E3B);
}

class PatrolTheme {
  static ThemeData buildDarkTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: PatrolColors.bgMain,
      colorScheme: const ColorScheme.dark(
        primary: PatrolColors.primaryBlue,
        secondary: PatrolColors.accentBlue,
        surface: PatrolColors.surfaceDark,
        error: PatrolColors.dangerRed,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: PatrolColors.bgShell,
        foregroundColor: PatrolColors.textPrimary,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: PatrolColors.surfaceDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: PatrolColors.borderDark, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: PatrolColors.surfaceElevated,
        hintStyle: const TextStyle(color: Color(0xFF7F868D), fontSize: 13),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: PatrolColors.borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: PatrolColors.borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide:
              const BorderSide(color: PatrolColors.accentBlue, width: 1.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: PatrolColors.surfaceDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: PatrolColors.borderDark),
        ),
      ),
    );
  }
}
