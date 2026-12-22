import 'package:flutter/material.dart';

/// AtLast "campfire" design tokens: a dark pine forest at night, witch-fire teal as the signature
/// colour, gold for highlights. The real fire under the cauldron stays orange.
abstract final class AtColors {
  // Signature
  static const teal = Color(0xFF22D3C5);
  static const aqua = Color(0xFF7CF5E9);
  static const tealDeep = Color(0xFF14B8A6);
  static const gold = Color(0xFFF4C95D);
  static const goldDeep = Color(0xFFE0A526);
  static const ember = Color(0xFFFF8A2B); // firelight only

  // Night forest surfaces
  static const bg = Color(0xFF040907);
  static const forest = Color(0xFF0A1A16);
  static const surface = Color(0xFF08110E);
  static const surfaceHigh = Color(0xFF0E1F1A);
  static const stroke = Color(0x337CF5E9);
  static const textHi = Color(0xFFEAF6F2);
  static const textLo = Color(0xA6EAF6F2);
  static const onTeal = Color(0xFF03201D);
  static const success = Color(0xFF34D399);
  static const danger = Color(0xFFFF6B7A);

  // Older names used across the app, mapped onto the new palette.
  static const navy = forest;
  static const violet = tealDeep;
  static const cyan = teal;

  static const brandGradient = LinearGradient(
    colors: [tealDeep, teal, aqua],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );
  static const goldGradient = LinearGradient(colors: [gold, goldDeep]);
}

abstract final class AtFonts {
  static const serif = 'Fraunces';
  static const sans = 'Manrope';
  static const display = 'BebasNeue';
  static const script = 'Caveat';
}

abstract final class AtText {
  /// Big italic serif headings ("Brewing your reel…").
  static const title = TextStyle(
      fontFamily: AtFonts.serif, fontStyle: FontStyle.italic, fontWeight: FontWeight.w500, fontSize: 28,
      height: 1.08, color: AtColors.textHi);
  static const titleSmall = TextStyle(
      fontFamily: AtFonts.serif, fontStyle: FontStyle.italic, fontWeight: FontWeight.w500, fontSize: 19,
      color: AtColors.textHi);
  static const label = TextStyle(fontFamily: AtFonts.sans, fontWeight: FontWeight.w700, fontSize: 13, color: AtColors.textHi);
  static const body = TextStyle(fontFamily: AtFonts.sans, fontWeight: FontWeight.w500, fontSize: 14, color: AtColors.textHi, height: 1.4);
  static const small = TextStyle(fontFamily: AtFonts.sans, fontWeight: FontWeight.w600, fontSize: 12, color: AtColors.textLo);
  static const goldNote = TextStyle(fontFamily: AtFonts.sans, fontWeight: FontWeight.w600, fontSize: 12.5, color: AtColors.gold);
}

abstract final class AtMotion {
  static const fast = Duration(milliseconds: 160);
  static const medium = Duration(milliseconds: 320);
  static const slow = Duration(milliseconds: 600);
  static const curve = Curves.easeOutCubic;
  static const spring = Curves.easeOutBack;
}

ThemeData buildAtlastTheme() {
  final base = ThemeData(useMaterial3: true, brightness: Brightness.dark, fontFamily: AtFonts.sans);
  return base.copyWith(
    scaffoldBackgroundColor: AtColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: AtColors.teal,
      secondary: AtColors.gold,
      surface: AtColors.surface,
      error: AtColors.danger,
      onPrimary: AtColors.onTeal,
      onSurface: AtColors.textHi,
    ),
    textTheme: base.textTheme
        .apply(bodyColor: AtColors.textHi, displayColor: AtColors.textHi, fontFamily: AtFonts.sans)
        .copyWith(
          headlineMedium: AtText.title,
          titleLarge: AtText.titleSmall,
          titleMedium: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AtColors.textHi),
          labelSmall: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: AtColors.textLo),
        ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AtColors.surfaceHigh,
      contentTextStyle: TextStyle(color: AtColors.textHi, fontFamily: AtFonts.sans, fontWeight: FontWeight.w600),
      behavior: SnackBarBehavior.floating,
    ),
    sliderTheme: const SliderThemeData(activeTrackColor: AtColors.teal, thumbColor: AtColors.aqua),
    splashFactory: NoSplash.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}
