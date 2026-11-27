import 'package:flutter/material.dart';

// Palette carried over from the original Kosmos prototype.
const kBackground = Color(0xFF0A0C0F);
const kPanel = Color(0xFF13171D);
const kBorder = Color(0xFF29313B);
const kCrimson = Color(0xFFE34B5F);
const kGreen = Color(0xFF65D6A0);
const kBlue = Color(0xFF78AEFF);
const kMuted = Color(0xFF929CAA);

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: kCrimson,
    secondary: kGreen,
    surface: kPanel,
    error: Color(0xFFFF7777),
    onPrimary: Colors.white,
    onSecondary: kBackground,
    onSurface: Color(0xFFF1F3F6),
    onError: Colors.black,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: kBackground,
    dividerColor: kBorder,
    appBarTheme: const AppBarTheme(
      backgroundColor: kBackground,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: kPanel,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: kBorder),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: kPanel,
      indicatorColor: kCrimson.withValues(alpha: 0.25),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: kPanel,
      showDragHandle: true,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kBackground,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kBorder),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kCrimson,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFFE3E7ED),
        side: const BorderSide(color: kBorder),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}
