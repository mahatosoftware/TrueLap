import 'package:flutter/material.dart';

class TrueLapColors {
  // Brand Athletic Palette
  static const Color darkBackground = Color(0xFF090D1A);
  static const Color darkSurface = Color(0xFF131B2E);
  static const Color darkCard = Color(0xFF1E293B);
  static const Color electricBlue = Color(0xFF2563EB);
  static const Color cyanAccent = Color(0xFF06B6D4);
  static const Color emeraldVerified = Color(0xFF10B981);
  static const Color amberWarning = Color(0xFFF59E0B);
  static const Color falseStartRed = Color(0xFFEF4444);
  static const Color crimsonAbort = Color(0xFFEF4444);
  static const Color cardBorder = Color(0xFF334155);
  static const Color textWhite = Color(0xFFF8FAFC);
  static const Color textMuted = Color(0xFF94A3B8);

  // Podiums & Medals
  static const Color goldMedal = Color(0xFFFFD700);
  static const Color silverMedal = Color(0xFFC0C0C0);
  static const Color bronzeMedal = Color(0xFFCD7F32);
}

class TrueLapTheme {
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: TrueLapColors.darkBackground,
      colorScheme: const ColorScheme.dark(
        primary: TrueLapColors.electricBlue,
        secondary: TrueLapColors.cyanAccent,
        surface: TrueLapColors.darkSurface,
        error: TrueLapColors.falseStartRed,
        onPrimary: Colors.white,
        onSurface: TrueLapColors.textWhite,
      ),
      cardTheme: CardThemeData(
        color: TrueLapColors.darkCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFF334155), width: 1),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: TrueLapColors.darkSurface,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: TrueLapColors.textWhite,
          letterSpacing: 0.5,
        ),
      ),
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontSize: 48,
          fontWeight: FontWeight.w900,
          color: TrueLapColors.textWhite,
          letterSpacing: -1.0,
        ),
        headlineLarge: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.bold,
          color: TrueLapColors.textWhite,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: TrueLapColors.textWhite,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          color: TrueLapColors.textMuted,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: TrueLapColors.electricBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }

  // Monospaced Athletic Timing Text Style (e.g. 00:11.428)
  static TextStyle timingDisplay({
    double fontSize = 42,
    Color color = TrueLapColors.textWhite,
    FontWeight fontWeight = FontWeight.w900,
  }) {
    return TextStyle(
      fontFamily: 'Courier', // Robust monospaced font
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: 1.5,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}
