import 'package:flutter/material.dart';

/// Centralized design tokens for spacing, corner radii, and elevation.
class TrueLapTokens {
  static const double spaceXxs = 4;
  static const double spaceXs = 8;
  static const double spaceSm = 12;
  static const double spaceMd = 16;
  static const double spaceLg = 20;
  static const double spaceXl = 24;
  static const double spaceXxl = 32;

  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 20;
  static const double radiusPill = 999;

  static List<BoxShadow> softShadow(BuildContext context, {Color? tint}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.28),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ];
    }
    return [
      BoxShadow(
        color: (tint ?? TrueLapColors.deepNavy).withValues(alpha: 0.06),
        blurRadius: 14,
        offset: const Offset(0, 4),
      ),
    ];
  }
}

/// Centralized TrueLap Color Palette with Soft Pastel Sports-Tech tokens.
class TrueLapColors {
  // Core Requested Palette
  static const Color primaryBlue = Color(0xFF2962FF);
  static const Color secondaryTeal = Color(0xFF26A69A);
  static const Color freshGreen = Color(0xFF66BB6A);
  static const Color accentOrange = Color(0xFFFF9800);
  static const Color purple = Color(0xFF9575CD);
  static const Color pink = Color(0xFFEC407A);
  static const Color skyBlue = Color(0xFF64B5F6);
  static const Color warmYellow = Color(0xFFFFD54F);
  static const Color deepNavy = Color(0xFF263653);
  static const Color mainBackground = Color(0xFFF3F6FC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color primaryText = Color(0xFF263238);
  static const Color secondaryText = Color(0xFF78909C);
  static const Color divider = Color(0xFFE8EDF4);

  // Additional Feature Accent Colors
  static const Color deepTeal = Color(0xFF00897B);
  static const Color indigo = Color(0xFF5C6BC0);
  static const Color blueGrey = Color(0xFF607D8B);
  static const Color deepPurple = Color(0xFF7E57C2);
  static const Color warningRed = Color(0xFFE53935);

  // Soft Pastel Container Backgrounds (Light Mode)
  static const Color pastelBlue = Color(0xFFEEF3FF);
  static const Color pastelPurple = Color(0xFFF3EEFF);
  static const Color pastelGreen = Color(0xFFEDF8EE);
  static const Color pastelOrange = Color(0xFFFFF4E5);
  static const Color pastelPink = Color(0xFFFDEBF2);
  static const Color pastelDeepTeal = Color(0xFFE6F5F3);
  static const Color pastelSkyBlue = Color(0xFFEAF5FE);
  static const Color pastelIndigo = Color(0xFFEEF0FA);
  static const Color pastelTeal = Color(0xFFE8F7F5);
  static const Color pastelYellow = Color(0xFFFFF9E6);
  static const Color pastelBlueGrey = Color(0xFFEEF2F5);
  static const Color pastelDeepPurple = Color(0xFFF1ECF9);
  static const Color pastelRed = Color(0xFFFDECEC);

  // Coordinated Dark Mode Navy & Blue-Grey Surfaces (No Pure Black)
  static const Color darkBackground = Color(0xFF111827);
  static const Color darkSurface = Color(0xFF1B2538);
  static const Color darkCard = Color(0xFF223047);
  static const Color darkCardElevated = Color(0xFF2A3A54);
  static const Color cardBorder = Color(0xFF334461);
  static const Color textWhite = Color(0xFFF4F7FC);
  static const Color textMuted = Color(0xFF9FB0C7);

  // Backward-compatible semantic aliases preserved for existing callers & tests
  static const Color navyPrimary = deepNavy;
  static const Color navyDark = Color(0xFF1B2840);
  static const Color trackOrange = accentOrange;
  static const Color trackOrangeDark = Color(0xFFF57C00);
  static const Color orangeTint = pastelOrange;
  static const Color orangeBorder = Color(0xFFFFCC80);
  static const Color iceBlueTint = pastelSkyBlue;
  static const Color iceBlueBorder = Color(0xFFBBDEFB);

  static const Color royalPurple = deepNavy;
  static const Color violetPrimary = primaryBlue;
  static const Color violetAccent = secondaryTeal;
  static const Color lavenderTint = pastelBlue;
  static const Color lavenderBorder = Color(0xFFC5D5FF);
  static const Color lightBackground = mainBackground;
  static const Color lightCardBorder = divider;
  static const Color slateText = primaryText;
  static const Color slateMuted = secondaryText;

  static const Color electricBlue = primaryBlue;
  static const Color cyanAccent = skyBlue;
  static const Color emeraldVerified = freshGreen;
  static const Color amberWarning = accentOrange;
  static const Color falseStartRed = warningRed;
  static const Color crimsonAbort = warningRed;

  // Podiums & Medals
  static const Color goldMedal = Color(0xFFFFD54F);
  static const Color silverMedal = Color(0xFFCFD8DC);
  static const Color bronzeMedal = Color(0xFFFFAB91);

  /// Returns a theme-aware soft pastel background for a given accent color.
  static Color softTint(BuildContext context, Color accent, {Color? lightPastel}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return accent.withValues(alpha: 0.16);
    }
    return lightPastel ?? accent.withValues(alpha: 0.11);
  }

  /// Returns a theme-aware subtle border color for a given accent color.
  static Color softBorder(BuildContext context, Color accent) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return accent.withValues(alpha: isDark ? 0.42 : 0.28);
  }
}

class TrueLapTheme {
  static ThemeData get lightTheme {
    const colorScheme = ColorScheme.light(
      primary: TrueLapColors.primaryBlue,
      onPrimary: Colors.white,
      primaryContainer: TrueLapColors.pastelBlue,
      onPrimaryContainer: TrueLapColors.deepNavy,
      secondary: TrueLapColors.secondaryTeal,
      onSecondary: Colors.white,
      secondaryContainer: TrueLapColors.pastelTeal,
      onSecondaryContainer: TrueLapColors.deepNavy,
      tertiary: TrueLapColors.accentOrange,
      onTertiary: Colors.white,
      tertiaryContainer: TrueLapColors.pastelOrange,
      onTertiaryContainer: TrueLapColors.primaryText,
      surface: TrueLapColors.surface,
      onSurface: TrueLapColors.primaryText,
      surfaceContainerHighest: TrueLapColors.mainBackground,
      onSurfaceVariant: TrueLapColors.secondaryText,
      outline: TrueLapColors.divider,
      outlineVariant: TrueLapColors.divider,
      error: TrueLapColors.warningRed,
      onError: Colors.white,
      errorContainer: TrueLapColors.pastelRed,
      onErrorContainer: TrueLapColors.warningRed,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: TrueLapColors.mainBackground,
      dividerColor: TrueLapColors.divider,
      cardTheme: CardThemeData(
        color: TrueLapColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
          side: const BorderSide(color: TrueLapColors.divider, width: 1),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: TrueLapColors.surface,
        foregroundColor: TrueLapColors.primaryText,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          color: TrueLapColors.primaryText,
          letterSpacing: -0.2,
        ),
      ),
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontSize: 46,
          fontWeight: FontWeight.w900,
          color: TrueLapColors.primaryText,
          letterSpacing: -1.0,
        ),
        headlineLarge: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          color: TrueLapColors.primaryText,
          letterSpacing: -0.4,
        ),
        headlineSmall: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: TrueLapColors.primaryText,
          letterSpacing: -0.2,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: TrueLapColors.primaryText,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: TrueLapColors.primaryText,
        ),
        titleSmall: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: TrueLapColors.primaryText,
        ),
        bodyLarge: TextStyle(
          fontSize: 15,
          color: TrueLapColors.primaryText,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          color: TrueLapColors.secondaryText,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          color: TrueLapColors.secondaryText,
        ),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: TrueLapColors.primaryText,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: TrueLapColors.surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: TrueLapColors.primaryText,
        ),
        contentTextStyle: const TextStyle(
          fontSize: 14,
          color: TrueLapColors.secondaryText,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusXl),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: TrueLapColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: TrueLapColors.primaryBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: TrueLapColors.primaryBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: TrueLapColors.primaryBlue,
          side: BorderSide(
            color: TrueLapColors.primaryBlue.withValues(alpha: 0.35),
            width: 1.2,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
          ),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: TrueLapColors.primaryBlue,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: TrueLapColors.primaryBlue,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: TrueLapColors.mainBackground,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
          borderSide: const BorderSide(color: TrueLapColors.divider),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
          borderSide: const BorderSide(color: TrueLapColors.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
          borderSide: const BorderSide(color: TrueLapColors.primaryBlue, width: 1.6),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: TrueLapColors.pastelBlue,
        selectedColor: TrueLapColors.primaryBlue,
        side: BorderSide(color: TrueLapColors.primaryBlue.withValues(alpha: 0.2)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusPill),
        ),
        labelStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: TrueLapColors.primaryText,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: TrueLapColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: TrueLapColors.pastelBlue,
        elevation: 3,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: TrueLapColors.primaryBlue);
          }
          return const IconThemeData(color: TrueLapColors.secondaryText);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: TrueLapColors.primaryBlue,
            );
          }
          return const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: TrueLapColors.secondaryText,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: TrueLapColors.surface,
        indicatorColor: TrueLapColors.pastelBlue,
        selectedIconTheme: const IconThemeData(color: TrueLapColors.primaryBlue),
        unselectedIconTheme: const IconThemeData(color: TrueLapColors.secondaryText),
        selectedLabelTextStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: TrueLapColors.primaryBlue,
        ),
        unselectedLabelTextStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: TrueLapColors.secondaryText,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: TrueLapColors.primaryBlue,
        unselectedLabelColor: TrueLapColors.secondaryText,
        indicatorColor: TrueLapColors.primaryBlue,
        dividerColor: TrueLapColors.divider,
        labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: TrueLapColors.primaryBlue,
        linearTrackColor: TrueLapColors.divider,
      ),
      dividerTheme: const DividerThemeData(
        color: TrueLapColors.divider,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: TrueLapColors.deepNavy,
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
        ),
      ),
    );
  }

  static ThemeData get darkTheme {
    const colorScheme = ColorScheme.dark(
      primary: TrueLapColors.skyBlue,
      onPrimary: TrueLapColors.darkBackground,
      primaryContainer: Color(0xFF1F3559),
      onPrimaryContainer: TrueLapColors.textWhite,
      secondary: TrueLapColors.secondaryTeal,
      onSecondary: TrueLapColors.darkBackground,
      secondaryContainer: Color(0xFF1B3B3A),
      onSecondaryContainer: TrueLapColors.textWhite,
      tertiary: TrueLapColors.accentOrange,
      onTertiary: TrueLapColors.darkBackground,
      surface: TrueLapColors.darkSurface,
      onSurface: TrueLapColors.textWhite,
      surfaceContainerHighest: TrueLapColors.darkCard,
      onSurfaceVariant: TrueLapColors.textMuted,
      outline: TrueLapColors.cardBorder,
      outlineVariant: TrueLapColors.cardBorder,
      error: TrueLapColors.warningRed,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: TrueLapColors.darkBackground,
      dividerColor: TrueLapColors.cardBorder,
      cardTheme: CardThemeData(
        color: TrueLapColors.darkCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
          side: const BorderSide(color: TrueLapColors.cardBorder, width: 1),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: TrueLapColors.darkSurface,
        foregroundColor: TrueLapColors.textWhite,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          color: TrueLapColors.textWhite,
          letterSpacing: -0.2,
        ),
      ),
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontSize: 46,
          fontWeight: FontWeight.w900,
          color: TrueLapColors.textWhite,
          letterSpacing: -1.0,
        ),
        headlineLarge: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          color: TrueLapColors.textWhite,
          letterSpacing: -0.4,
        ),
        headlineSmall: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: TrueLapColors.textWhite,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: TrueLapColors.textWhite,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: TrueLapColors.textWhite,
        ),
        titleSmall: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: TrueLapColors.textWhite,
        ),
        bodyLarge: TextStyle(
          fontSize: 15,
          color: TrueLapColors.textWhite,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          color: TrueLapColors.textMuted,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          color: TrueLapColors.textMuted,
        ),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: TrueLapColors.textWhite,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: TrueLapColors.primaryBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: TrueLapColors.primaryBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: TrueLapColors.textWhite,
          side: const BorderSide(color: TrueLapColors.cardBorder),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
          ),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: TrueLapColors.skyBlue,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: TrueLapColors.darkBackground,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
          borderSide: const BorderSide(color: TrueLapColors.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
          borderSide: const BorderSide(color: TrueLapColors.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
          borderSide: const BorderSide(color: TrueLapColors.skyBlue, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: TrueLapColors.darkCard,
        selectedColor: TrueLapColors.skyBlue,
        side: const BorderSide(color: TrueLapColors.cardBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusPill),
        ),
        labelStyle: const TextStyle(fontSize: 12, color: TrueLapColors.textWhite),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: TrueLapColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: TrueLapColors.skyBlue.withValues(alpha: 0.22),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: TrueLapColors.skyBlue);
          }
          return const IconThemeData(color: TrueLapColors.textMuted);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: TrueLapColors.skyBlue,
            );
          }
          return const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: TrueLapColors.textMuted,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: TrueLapColors.darkSurface,
        indicatorColor: TrueLapColors.skyBlue.withValues(alpha: 0.22),
        selectedIconTheme: const IconThemeData(color: TrueLapColors.skyBlue),
        unselectedIconTheme: const IconThemeData(color: TrueLapColors.textMuted),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: TrueLapColors.skyBlue,
        unselectedLabelColor: TrueLapColors.textMuted,
        indicatorColor: TrueLapColors.skyBlue,
        dividerColor: TrueLapColors.cardBorder,
        labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: TrueLapColors.skyBlue,
        linearTrackColor: TrueLapColors.cardBorder,
      ),
      dividerTheme: const DividerThemeData(
        color: TrueLapColors.cardBorder,
        thickness: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: TrueLapColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusXl),
          side: const BorderSide(color: TrueLapColors.cardBorder),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: TrueLapColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: TrueLapColors.darkCardElevated,
        contentTextStyle: const TextStyle(color: TrueLapColors.textWhite, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
        ),
      ),
    );
  }

  /// Monospaced / Tabular Athletic Timing Text Style (e.g. 00:11.428)
  static TextStyle timingDisplay({
    double fontSize = 42,
    Color color = TrueLapColors.textWhite,
    FontWeight fontWeight = FontWeight.w900,
  }) {
    return TextStyle(
      fontFamily: 'Courier',
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: 1.2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}
