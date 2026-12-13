import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Color tokens for Nexus Apple Light Bento + Liquid Glass (Light Mode only).
abstract final class NexusColors {
  // Surfaces & borders
  static const Color canvas = Color(0xFFF2F2F7);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFEFEFF4);
  static const Color hairline = Color(0xFFE5E5EA);
  static const Color borderSubtle = Color(0x14000000);
  static const Color shadowAmbient = Color(0x0A000000);
  static const Color shadowContact = Color(0x0D000000);
  static const Color segmentedTrack = Color(0x1E767680);
  static const Color inputFill = Color(0xFFF5F5FA);
  static const Color glassFillTop = Color(0xCCFFFFFF);
  static const Color glassFillBottom = Color(0xA6FFFFFF);

  // Typography
  static const Color textPrimary = Color(0xFF1C1C1E);
  static const Color textSecondary = Color(0xFF636366);
  static const Color textTertiary = Color(0xFF68686E);

  // Role accents
  static const Color publicAccent = Color(0xFF007AFF);
  static const Color adminAccent = Color(0xFF007AFF);
  static const Color customerAccent = Color(0xFF28A745);
  static const Color customerAccentBright = Color(0xFF34C759);
  static const Color retailAccent = Color(0xFFFF9500);
  static const Color retailAccentText = Color(0xFFC26D00);
  static const Color retailButtonBg = Color(0xFFB85D00);
  static const Color technicalAccent = Color(0xFF00A8C6);
  static const Color technicalButtonBg = Color(0xFF007F96);
  static const Color techLeadAccent = Color(0xFF5856D6);
  static const Color billingAccent = Color(0xFFAF52DE);

  static Color readableAccent(Color c) {
    if (c == retailAccent) return retailAccentText;
    if (c == technicalAccent) return technicalButtonBg;
    return c;
  }

  static Color buttonFill(Color c) {
    if (c == retailAccent) return retailButtonBg;
    if (c == technicalAccent) return technicalButtonBg;
    return c;
  }

  // Service types
  static const Color broadbandText = Color(0xFF007AFF);
  static const Color broadbandBg = Color(0xFFE8F3FF);
  static const Color dialUpText = Color(0xFF5856D6);
  static const Color dialUpBg = Color(0xFFEFEFFE);
  static const Color landlineText = Color(0xFF00998A);
  static const Color landlineBg = Color(0xFFE4F7F5);

  // Semantic statuses
  static const Color successText = Color(0xFF1E8E3E);
  static const Color successBg = Color(0xFFE7F7EC);
  static const Color warningText = Color(0xFFB86200);
  static const Color warningBg = Color(0xFFFFF4E5);
  static const Color infoText = Color(0xFF0066CC);
  static const Color infoBg = Color(0xFFE8F3FF);
  static const Color dangerText = Color(0xFFD70015);
  static const Color dangerBg = Color(0xFFFFEBEA);
  static const Color neutralPurpleText = Color(0xFF7B3FC4);
  static const Color neutralPurpleBg = Color(0xFFF4EDFF);
  static const Color neutralGrayText = Color(0xFF636366);
  static const Color neutralGrayBg = Color(0xFFEFEFF4);
}

/// Typography helpers pairing Inter (UI) and JetBrains Mono (tabular IDs & amounts).
abstract final class NexusTextStyles {
  static TextStyle largeTitle({Color color = NexusColors.textPrimary}) =>
      GoogleFonts.inter(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.65,
        height: 1.15,
        color: color,
      );

  static TextStyle title2({Color color = NexusColors.textPrimary}) =>
      GoogleFonts.inter(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.2,
        color: color,
      );

  static TextStyle sectionTitle({Color color = NexusColors.textPrimary}) =>
      GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        height: 1.25,
        color: color,
      );

  static TextStyle cardTitle({Color color = NexusColors.textPrimary}) =>
      GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
        height: 1.3,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color,
      );

  static TextStyle body({Color color = NexusColors.textPrimary}) =>
      GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: color,
      );

  static TextStyle bodyMedium({Color color = NexusColors.textPrimary}) =>
      GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.35,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color,
      );

  static TextStyle caption({Color color = NexusColors.textSecondary}) =>
      GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.35,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color,
      );

  static TextStyle eyebrow({Color color = NexusColors.textTertiary}) =>
      GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
        height: 1.2,
        color: color,
      );

  static TextStyle monoCode({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w600,
    Color color = NexusColors.textPrimary,
  }) =>
      GoogleFonts.jetBrainsMono(
        fontSize: fontSize,
        fontWeight: fontWeight,
        letterSpacing: 0.2,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color,
      );

  static TextStyle metricHero({
    double fontSize = 26,
    Color color = NexusColors.textPrimary,
  }) =>
      GoogleFonts.jetBrainsMono(
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        fontFeatures: const [FontFeature.tabularFigures()],
        height: 1.05,
        color: color,
      );
}

/// Builds the Material 3 Light Mode theme for Nexus.
ThemeData buildNexusLightTheme() {
  final base = ThemeData.light().textTheme;
  final interTheme = TextTheme(
    displayLarge: GoogleFonts.inter(textStyle: base.displayLarge),
    displayMedium: GoogleFonts.inter(textStyle: base.displayMedium),
    displaySmall: GoogleFonts.inter(textStyle: base.displaySmall),
    headlineLarge: GoogleFonts.inter(textStyle: base.headlineLarge),
    headlineMedium: GoogleFonts.inter(textStyle: base.headlineMedium),
    headlineSmall: GoogleFonts.inter(textStyle: base.headlineSmall),
    titleLarge: GoogleFonts.inter(textStyle: base.titleLarge),
    titleMedium: GoogleFonts.inter(textStyle: base.titleMedium),
    titleSmall: GoogleFonts.inter(textStyle: base.titleSmall),
    bodyLarge: GoogleFonts.inter(textStyle: base.bodyLarge),
    bodyMedium: GoogleFonts.inter(textStyle: base.bodyMedium),
    bodySmall: GoogleFonts.inter(textStyle: base.bodySmall),
    labelLarge: GoogleFonts.inter(textStyle: base.labelLarge),
    labelMedium: GoogleFonts.inter(textStyle: base.labelMedium),
    labelSmall: GoogleFonts.inter(textStyle: base.labelSmall),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: NexusColors.canvas,
    splashFactory: NoSplash.splashFactory,
    highlightColor: const Color(0x0D000000),
    splashColor: Colors.transparent,
    colorScheme: const ColorScheme.light(
      primary: NexusColors.publicAccent,
      onPrimary: Colors.white,
      secondary: NexusColors.technicalAccent,
      onSecondary: Colors.white,
      surface: NexusColors.surface,
      onSurface: NexusColors.textPrimary,
      outline: NexusColors.hairline,
      error: NexusColors.dangerText,
    ),
    textTheme: interTheme.apply(
      bodyColor: NexusColors.textPrimary,
      displayColor: NexusColors.textPrimary,
    ),
    dividerTheme: const DividerThemeData(
      color: NexusColors.hairline,
      thickness: 1,
      space: 1,
    ),
    cardTheme: CardThemeData(
      color: NexusColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: NexusColors.borderSubtle, width: 0.75),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: NexusColors.inputFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: NexusTextStyles.body(color: NexusColors.textTertiary),
      labelStyle: NexusTextStyles.caption(color: NexusColors.textSecondary),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NexusColors.borderSubtle, width: 0.8),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NexusColors.borderSubtle, width: 0.8),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0x0A000000), width: 0.8),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NexusColors.publicAccent, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NexusColors.dangerText, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NexusColors.dangerText, width: 1.5),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      showCheckmark: false,
      backgroundColor: NexusColors.surface,
      selectedColor: NexusColors.publicAccent.withValues(alpha: 0.13),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return BorderSide(
            color: NexusColors.publicAccent.withValues(alpha: 0.45),
            width: 1.2,
          );
        }
        return const BorderSide(color: NexusColors.borderSubtle, width: 0.8);
      }),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      labelStyle: NexusTextStyles.caption(color: NexusColors.textPrimary),
      secondaryLabelStyle:
          NexusTextStyles.caption(color: NexusColors.publicAccent),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: NexusColors.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      foregroundColor: NexusColors.textPrimary,
      titleTextStyle: NexusTextStyles.sectionTitle(),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
