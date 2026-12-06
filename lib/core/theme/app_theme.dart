import 'package:flutter/material.dart';

class AppTheme {
  static const background = Color(0xFF031427);
  static const sidebar = Color(0xFF0B1C30);
  static const listPane = Color(0xFF07182B);
  static const surface = Color(0xFF102034);
  static const surfaceHigh = Color(0xFF1B2B3F);
  static const surfaceHighest = Color(0xFF26364A);
  static const border = Color(0xFF1A2B40);
  static const borderStrong = Color(0xFF26364A);
  static const primary = Color(0xFF6BD8CB);
  static const onPrimary = Color(0xFF003732);
  static const primaryContainer = Color(0xFF29A195);
  static const tertiary = Color(0xFF7BD0FF);
  static const onBackground = Color(0xFFD3E4FE);
  static const onSurfaceVariant = Color(0xFFBCC9C6);
  static const muted = Color(0xFF879391);
  static const warning = Color(0xFFFBBF24);
  static const star = Color(0xFFFCD34D);
  static const error = Color(0xFFFFB4AB);

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
      primary: primary,
      onPrimary: onPrimary,
      surface: surface,
      tertiary: tertiary,
      error: error,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      dividerColor: border,
      colorScheme: scheme,
      fontFamily: 'Manrope',
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: borderStrong),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(borderStrong),
        radius: const Radius.circular(999),
        thickness: WidgetStateProperty.all(6),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: surfaceHighest,
      ),
    );
  }
}
