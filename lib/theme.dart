import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Brand colours, taken from the store's own plugins and theme.
class Brand {
  static const plum = Color(0xFF4A1D3D);
  static const plumDark = Color(0xFF2E1026);
  static const gold = Color(0xFFB8925A);
  static const sand = Color(0xFFE9D9BD);
  static const cream = Color(0xFFFBF7F2);
  static const blush = Color(0xFFF5ECE6);
  static const line = Color(0xFFEADFD8);
  static const ink = Color(0xFF2A2024);
  static const muted = Color(0xFF7A6E72);
  static const green = Color(0xFF2F7A55);
  static const red = Color(0xFF9B1C1C);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Brand.plum,
      primary: Brand.plum,
      secondary: Brand.gold,
      surface: Colors.white,
      error: Brand.red,
    ),
    scaffoldBackgroundColor: Brand.cream,
  );
  final text = GoogleFonts.interTextTheme(base.textTheme).apply(
    bodyColor: Brand.ink,
    displayColor: Brand.ink,
  );
  return base.copyWith(
    textTheme: text.copyWith(
      headlineSmall: GoogleFonts.cormorantGaramond(
          fontSize: 26, fontWeight: FontWeight.w600, color: Brand.ink),
      titleLarge: GoogleFonts.cormorantGaramond(
          fontSize: 22, fontWeight: FontWeight.w600, color: Brand.ink),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: Brand.ink,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: true,
      titleTextStyle: GoogleFonts.cormorantGaramond(
          fontSize: 22, fontWeight: FontWeight.w700, color: Brand.plum),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.plum,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, letterSpacing: .5),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Brand.plum,
        minimumSize: const Size.fromHeight(50),
        side: const BorderSide(color: Brand.plum),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderSide: BorderSide(color: Brand.line)),
      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Brand.line)),
      focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Brand.plum)),
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    chipTheme: base.chipTheme.copyWith(
      selectedColor: Brand.plum,
      side: const BorderSide(color: Brand.line),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Brand.blush,
      labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
    ),
    dividerTheme: const DividerThemeData(color: Brand.line, space: 1),
  );
}
