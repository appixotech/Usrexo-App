import 'package:flutter/material.dart';

class UsrexoColors {
  static const navy = Color(0xFF102A43);
  static const navyDeep = Color(0xFF0B2138);
  static const navySoft = Color(0xFFEBF1F7);
  static const orange = Color(0xFFF28C28);
  static const orangeDeep = Color(0xFFD97210);
  static const orangeSoft = Color(0xFFFFF3E6);
  static const ivory = Color(0xFFFAF7F2);
  static const ivoryBorder = Color(0xFFE6DFD3);
  static const white = Color(0xFFFFFFFF);
}

class UsrexoTheme {
  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: UsrexoColors.ivory,
      colorScheme: ColorScheme.fromSeed(
        seedColor: UsrexoColors.navy,
        primary: UsrexoColors.navy,
        secondary: UsrexoColors.orange,
        surface: UsrexoColors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: UsrexoColors.white,
        foregroundColor: UsrexoColors.navy,
        elevation: 0,
        centerTitle: false,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: UsrexoColors.navy,
          foregroundColor: UsrexoColors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: UsrexoColors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: UsrexoColors.ivoryBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: UsrexoColors.ivoryBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: UsrexoColors.navy, width: 1.5),
        ),
      ),
    );
  }
}
