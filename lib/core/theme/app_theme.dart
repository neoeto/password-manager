import 'package:flutter/material.dart';

class AppTheme {
  static const background = Color(0xFF031427);
  static const surface = Color(0xFF102034);
  static const surfaceHigh = Color(0xFF1B2B3F);
  static const surfaceHighest = Color(0xFF26364A);
  static const primary = Color(0xFF6BD8CB);
  static const primaryContainer = Color(0xFF29A195);
  static const onBackground = Color(0xFFD3E4FE);
  static const onSurfaceVariant = Color(0xFFBCC9C6);
  static const error = Color(0xFFFFB4AB);

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
      primary: primary,
      surface: surface,
      error: error,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: scheme,
      fontFamily: 'Manrope',
      cardTheme: const CardThemeData(
        color: surface,
        margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: surfaceHighest,
      ),
    );
  }
}
