import 'package:material_ui/material_ui.dart';

/// Colors sampled from the ForkCast design.
abstract final class C {
  static const cream = Color(0xFFFFF4E2);
  static const maroon = Color(0xFF8C1C40);
  static const maroonLight = Color(0xFFA9344F);
  static const maroonDeep = Color(0xFF6B1230);
  static const gold = Color(0xFFFEC627);
  static const sun = Color(0xFFFFD866);
  static const butter = Color(0xFFFEE9A8);
  static const paleSun = Color(0xFFFFF0B7);
  static const ink = Color(0xFF2A1019);
  static const inkSoft = Color(0xFF4A2A35);
  static const muted = Color(0xFF5C434B);
  static const onInkMuted = Color(0xFFE3CBD3);
  static const line = Color(0xFFE9DBC9);
  static const track = Color(0xFFF3E7D9);
  static const blush = Color(0xFFF8E1E9);
  static const pink = Color(0xFFF4B7C6);
  static const rose = Color(0xFFE98AA0);
  static const sand = Color(0xFFF2C08B);
  static const green = Color(0xFF306B3B);
  static const palm = Color(0xFF3F7F4B);
  static const greenText = Color(0xFF1F5A2B);
  static const mint = Color(0xFFE6F3E9);
  static const mintLine = Color(0xFFBBDDC3);
  static const brown = Color(0xFF7A4B00);
  static const brownText = Color(0xFF634000);
  static const faded = Color(0xFFF6EFE7);
  static const redText = Color(0xFF8A1515);
  static const redFill = Color(0xFFFBE3E3);
}

/// Headings: Fredoka One, emboldened as in the design.
TextStyle display(double size, {Color color = C.ink}) => TextStyle(
    fontFamily: 'FredokaOne',
    fontSize: size,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
    height: 1.15,
    color: color);

TextStyle text(double size, {Color color = C.ink, int weight = 500, double height = 1.4}) =>
    TextStyle(
        fontFamily: 'Nunito',
        fontSize: size,
        height: height,
        letterSpacing: 0,
        color: color,
        fontWeight: FontWeight.values[weight ~/ 100 - 1],
        fontVariations: [FontVariation('wght', weight.toDouble())]);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: C.maroon,
    primary: C.maroon,
    onPrimary: Colors.white,
    secondary: C.gold,
    onSecondary: C.ink,
    surface: C.cream,
    onSurface: C.ink,
    error: C.redText,
  );
  OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: C.cream,
    fontFamily: 'Nunito',
    snackBarTheme: SnackBarThemeData(
      backgroundColor: C.ink,
      contentTextStyle: text(15, color: Colors.white, weight: 600),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.cream,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      titleTextStyle: display(22),
      contentTextStyle: text(16),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      hintStyle: text(15, color: const Color(0xFF6F6266)),
      errorStyle: text(13, color: C.redText, weight: 700),
      errorMaxLines: 3,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      enabledBorder: border(C.ink, 2),
      focusedBorder: border(C.maroon, 2.5),
      errorBorder: border(C.redText, 2),
      focusedErrorBorder: border(C.redText, 2.5),
    ),
  );
}
