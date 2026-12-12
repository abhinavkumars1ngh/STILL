import 'package:flutter/material.dart';

/// STILL. visual identity — refined matte photographic instrument palette.
class StillColors {
  const StillColors._();

  static const Color matteBlack = Color(0xFF090909);
  static const Color graphite = Color(0xFF191917);
  static const Color graphiteLight = Color(0xFF45453F);
  static const Color ivory = Color(0xFFEAE6DC);
  static const Color mutedSilver = Color(0xFFB8B8B2);
  static const Color dimSilver = Color(0xFF7D7D77);
  static const Color amber = Color(0xFFD8AD72);
  static const Color danger = Color(0xFFC95A49);
  static const Color surfaceOverlay = Color(0xCC121210);
  static const Color hairline = Color(0xFF2C2C28);
}

/// Shared motion & geometry tokens so every panel, pill, and mode switch
/// moves with one calm, restrained photographic rhythm.
class StillMotion {
  const StillMotion._();

  static const Duration fast = Duration(milliseconds: 140);
  static const Duration normal = Duration(milliseconds: 220);
  static const Curve curve = Curves.easeOutCubic;

  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 18;
  static const double radiusPill = 22;
  static const double touchTarget = 44;
}

class StillText {
  const StillText._();

  static const String serif = 'Georgia';
  static const String mono = 'Courier';

  static const TextStyle brand = TextStyle(
    color: StillColors.ivory,
    fontSize: 18,
    fontWeight: FontWeight.w500,
    letterSpacing: 5.0,
  );

  static const TextStyle editorialTitle = TextStyle(
    color: StillColors.ivory,
    fontFamily: serif,
    fontSize: 20,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.4,
  );

  static const TextStyle telemetry = TextStyle(
    color: StillColors.ivory,
    fontFamily: mono,
    fontSize: 12.5,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.4,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle monoSmall = TextStyle(
    color: StillColors.mutedSilver,
    fontFamily: mono,
    fontSize: 11,
    letterSpacing: 0.4,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle dialLabel = TextStyle(
    color: StillColors.mutedSilver,
    fontSize: 12.5,
    fontWeight: FontWeight.w500,
    letterSpacing: 1.5,
  );
}

ThemeData buildStillTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: StillColors.matteBlack,
    canvasColor: StillColors.matteBlack,
    colorScheme: const ColorScheme.dark(
      surface: StillColors.matteBlack,
      surfaceContainerHighest: StillColors.graphite,
      primary: StillColors.amber,
      onPrimary: StillColors.matteBlack,
      secondary: StillColors.ivory,
      onSecondary: StillColors.matteBlack,
      onSurface: StillColors.ivory,
      error: StillColors.danger,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: StillColors.matteBlack,
      foregroundColor: StillColors.ivory,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: StillColors.ivory,
        fontFamily: StillText.serif,
        fontSize: 19,
        letterSpacing: 0.6,
      ),
    ),
    dividerColor: StillColors.graphiteLight,
    sliderTheme: const SliderThemeData(
      activeTrackColor: StillColors.amber,
      inactiveTrackColor: StillColors.graphiteLight,
      thumbColor: StillColors.ivory,
      overlayColor: Color(0x28D8AD72),
      trackHeight: 2,
      thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? StillColors.matteBlack
            : StillColors.mutedSilver,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? StillColors.amber
            : StillColors.graphiteLight,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: StillColors.matteBlack,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: StillColors.graphite,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: StillText.editorialTitle,
    ),
  );
}
