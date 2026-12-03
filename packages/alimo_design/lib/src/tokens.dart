import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Couleurs du prototype (docs/design/tokens/alimo.tokens.json).
abstract final class AlimoColors {
  static const forest = Color(0xFF163D30);
  static const ink = Color(0xFF152720);
  static const muted = Color(0xFF4E6258);
  static const line = Color(0xFFE4E9E3);
  static const sage = Color(0xFFEDF3E8);
  static const sageText = Color(0xFF2A5742);
  static const peach = Color(0xFFFFF1E6);
  static const peachText = Color(0xFF674832);
  static const surface = Color(0xFFFFFFFF);
  static const segment = Color(0xFFF0F3ED);
  static const tabPill = Color(0xFFE8F0E2);
  static const field = Color(0xFFC8D6CA);
  static const progress = Color(0xFF448365);
  static const marker = Color(0xFFD6FFBB);
  static const markerFocus = Color(0xFFFFB36C);
  static const backdrop = Color(0xFFECEFE7);
  static const iconSage = Color(0xFF2C6350);
}

abstract final class AlimoRadius {
  static const control = 7.0;
  static const note = 9.0;
  static const list = 11.0;
  static const card = 12.0;
  static const guide = 14.0;
  static const hero = 16.0;
}

/// Styles de texte des planches (Manrope).
abstract final class AlimoText {
  static TextStyle _m(
    double size,
    FontWeight w, {
    double? ls,
    double? h,
    Color? c,
  }) => GoogleFonts.manrope(
    fontSize: size,
    fontWeight: w,
    letterSpacing: ls == null ? null : ls * size,
    height: h,
    color: c ?? AlimoColors.ink,
  );

  static TextStyle get welcome => _m(44, FontWeight.w800, ls: -0.06, h: 1.02);
  static TextStyle get screenTitle =>
      _m(35, FontWeight.w800, ls: -0.055, h: 1.04);
  static TextStyle get guideTitle =>
      _m(20, FontWeight.w800, ls: -0.035, h: 1.17);
  static TextStyle get group => _m(16, FontWeight.w800, ls: -0.03);
  static TextStyle get rowTitle => _m(13, FontWeight.w800, h: 1.25);
  static TextStyle get rowSub =>
      _m(11, FontWeight.w600, h: 1.24, c: AlimoColors.muted);
  static TextStyle get subtitle =>
      _m(13, FontWeight.w600, h: 1.42, c: AlimoColors.muted);
  static TextStyle get body => _m(14, FontWeight.w500, h: 1.45);
  static TextStyle get button => _m(13, FontWeight.w800, h: 1.15);
  static TextStyle get label => _m(12, FontWeight.w700);
  static TextStyle get small =>
      _m(12, FontWeight.w600, h: 1.42, c: AlimoColors.muted);
  static TextStyle get headerTitle => _m(13, FontWeight.w800);
  static TextStyle get figure => _m(36, FontWeight.w800, ls: -0.055, h: 1.02);
  static TextStyle get tab => _m(11, FontWeight.w700);
}

ThemeData alimoTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AlimoColors.forest,
      primary: AlimoColors.forest,
      onPrimary: Colors.white,
      surface: AlimoColors.surface,
      onSurface: AlimoColors.ink,
    ),
    scaffoldBackgroundColor: AlimoColors.surface,
    splashFactory: NoSplash.splashFactory,
  );
  return base.copyWith(
    textTheme: GoogleFonts.manropeTextTheme(base.textTheme)
        .apply(bodyColor: AlimoColors.ink, displayColor: AlimoColors.ink),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? AlimoColors.forest : null,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
      hintStyle: AlimoText.small,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AlimoRadius.control),
        borderSide: const BorderSide(color: AlimoColors.field),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AlimoRadius.control),
        borderSide: const BorderSide(color: AlimoColors.forest, width: 1.5),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AlimoRadius.control),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AlimoColors.forest,
      contentTextStyle: AlimoText.button.copyWith(color: Colors.white),
    ),
  );
}
