import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Potfolio brand colours (see the brand guidelines).
///
/// Brand colours are fixed. Neutral colours (text, backgrounds, cards, lines,
/// tints) follow light or dark mode through [dark], which the app sets before
/// building the widget tree.
class PColors {
  static bool dark = false;

  // Fixed brand colours
  static const blue = Color(0xFF0052FF);
  static const midBlue = Color(0xFF4D86FF);
  static const sky = Color(0xFF99B9FF);
  static const clay = Color(0xFFD9653B);
  static const gain = Color(0xFF0B8A5C);
  static const loss = Color(0xFFD14343);

  /// Always dark navy: for dark cards and panels that stay dark in both modes.
  static const ink = Color(0xFF0A1A3A);

  // Theme-aware neutrals
  /// Main text and icon colour (navy in light mode, near-white in dark mode).
  static Color get navy => dark ? const Color(0xFFE8ECF6) : ink;
  static Color get mist => dark ? const Color(0xFF0A0F1C) : const Color(0xFFF3F6FC); // page background
  static Color get surface => dark ? const Color(0xFF141B2B) : Colors.white; // cards, sheets, fields
  static Color get line => dark ? const Color(0xFF242E45) : const Color(0xFFE3E8F2);
  static Color get slate => dark ? const Color(0xFF98A2B8) : const Color(0xFF5B6475);
  static Color get cream => dark ? const Color(0xFF171F31) : const Color(0xFFFBF6EE);
  static Color get clayTint => dark ? const Color(0xFF33231B) : const Color(0xFFFFF4EE);
  static Color get blueTint => dark ? const Color(0xFF15244A) : const Color(0xFFEAF0FF);

  /// Chart order: Blue, Mid Blue, Sky, Navy, then repeats softer.
  static List<Color> get chart => [blue, midBlue, sky, dark ? const Color(0xFFDCE4F7) : ink, const Color(0xFFB8CEFF), dark ? const Color(0xFF6E7FA8) : const Color(0xFF2E3F66)];
}

TextStyle display(double size, {Color? color, FontWeight weight = FontWeight.w800}) =>
    GoogleFonts.interTight(fontSize: size, fontWeight: weight, color: color ?? PColors.navy, letterSpacing: -size * 0.03, height: 1.08);

/// Theme for the current mode. Set [PColors.dark] first.
ThemeData buildTheme() {
  final dark = PColors.dark;
  final base = ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: PColors.blue,
      brightness: dark ? Brightness.dark : Brightness.light,
      primary: dark ? PColors.midBlue : PColors.blue,
      surface: PColors.surface,
      onSurface: PColors.navy,
    ),
    scaffoldBackgroundColor: PColors.mist,
    dividerColor: PColors.line,
    canvasColor: PColors.surface,
  );
  final text = GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: PColors.navy, displayColor: PColors.navy);
  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: PColors.mist,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      foregroundColor: PColors.navy,
      titleTextStyle: GoogleFonts.interTight(fontSize: 18, fontWeight: FontWeight.w700, color: PColors.navy),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PColors.blue,
        foregroundColor: Colors.white,
        disabledBackgroundColor: PColors.line,
        disabledForegroundColor: PColors.slate,
        minimumSize: const Size.fromHeight(56),
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        splashFactory: InkRipple.splashFactory,
        shape: const StadiumBorder(),
        textStyle: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: PColors.navy,
        minimumSize: const Size.fromHeight(56),
        side: BorderSide(color: PColors.line, width: 1.5),
        elevation: 0,
        shadowColor: Colors.transparent,
        shape: const StadiumBorder(),
        textStyle: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: dark ? PColors.sky : PColors.blue)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: PColors.surface,
      labelStyle: TextStyle(color: PColors.slate),
      hintStyle: TextStyle(color: PColors.slate),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: PColors.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: PColors.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: PColors.blue, width: 1.5)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: PColors.surface,
      selectedColor: dark ? PColors.midBlue.withValues(alpha: 0.28) : PColors.blueTint,
      side: BorderSide(color: PColors.line),
      labelStyle: TextStyle(color: PColors.navy, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? PColors.blueTint : PColors.surface),
        foregroundColor: WidgetStatePropertyAll(PColors.navy),
        side: WidgetStatePropertyAll(BorderSide(color: PColors.line)),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: PColors.surface, surfaceTintColor: Colors.transparent, modalBackgroundColor: PColors.surface),
    dialogTheme: DialogThemeData(backgroundColor: PColors.surface, surfaceTintColor: Colors.transparent),
    popupMenuTheme: PopupMenuThemeData(color: PColors.surface, surfaceTintColor: Colors.transparent),
    listTileTheme: ListTileThemeData(iconColor: PColors.navy, textColor: PColors.navy),
    dividerTheme: DividerThemeData(color: PColors.line),
    switchTheme: SwitchThemeData(trackOutlineColor: WidgetStatePropertyAll(PColors.line)),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: PColors.surface,
      indicatorColor: PColors.blueTint,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStatePropertyAll(GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600)),
    ),
    navigationRailTheme: NavigationRailThemeData(backgroundColor: PColors.surface),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: dark ? PColors.midBlue : PColors.blue, linearTrackColor: PColors.line),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
