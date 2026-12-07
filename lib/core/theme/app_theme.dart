import 'package:flutter/material.dart';

/// 应用语义色彩令牌，同时支持亮色模式与暗色模式。
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.background,
    required this.sidebar,
    required this.listPane,
    required this.surface,
    required this.surfaceHigh,
    required this.surfaceHighest,
    required this.inputFill,
    required this.border,
    required this.borderStrong,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.tertiary,
    required this.onBackground,
    required this.onSurfaceVariant,
    required this.muted,
    required this.warning,
    required this.star,
    required this.error,
    required this.success,
    required this.avatarAccent,
  });

  final Color background;
  final Color sidebar;
  final Color listPane;
  final Color surface;
  final Color surfaceHigh;
  final Color surfaceHighest;
  final Color inputFill;
  final Color border;
  final Color borderStrong;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color tertiary;
  final Color onBackground;
  final Color onSurfaceVariant;
  final Color muted;
  final Color warning;
  final Color star;
  final Color error;
  final Color success;
  final Color avatarAccent;

  static const dark = AppColors(
    background: Color(0xFF031427),
    sidebar: Color(0xFF0B1C30),
    listPane: Color(0xFF07182B),
    surface: Color(0xFF102034),
    surfaceHigh: Color(0xFF1B2B3F),
    surfaceHighest: Color(0xFF26364A),
    inputFill: Color(0xFF1B2B3F),
    border: Color(0xFF1A2B40),
    borderStrong: Color(0xFF26364A),
    primary: Color(0xFF6BD8CB),
    onPrimary: Color(0xFF003732),
    primaryContainer: Color(0xFF29A195),
    tertiary: Color(0xFF7BD0FF),
    onBackground: Color(0xFFD3E4FE),
    onSurfaceVariant: Color(0xFFBCC9C6),
    muted: Color(0xFF879391),
    warning: Color(0xFFFBBF24),
    star: Color(0xFFFCD34D),
    error: Color(0xFFFFB4AB),
    success: Color(0xFF4ADE80),
    avatarAccent: Color(0xFFA78BFA),
  );

  static const light = AppColors(
    background: Color(0xFFF3F6FA),
    sidebar: Color(0xFFECF1F6),
    listPane: Color(0xFFF8FAFC),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFE2EBF4),
    surfaceHighest: Color(0xFFD2E2F0),
    inputFill: Color(0xFFF1F5F9),
    border: Color(0xFFDCE4EE),
    borderStrong: Color(0xFFC5D2E0),
    primary: Color(0xFF096E65),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFF0F9B8E),
    tertiary: Color(0xFF026AA2),
    onBackground: Color(0xFF0F2033),
    onSurfaceVariant: Color(0xFF3E5063),
    muted: Color(0xFF5A6B7F),
    warning: Color(0xFFD97706),
    star: Color(0xFFD99B00),
    error: Color(0xFFBA1A1A),
    success: Color(0xFF15803D),
    avatarAccent: Color(0xFF7C3AED),
  );

  @override
  AppColors copyWith({
    Color? background,
    Color? sidebar,
    Color? listPane,
    Color? surface,
    Color? surfaceHigh,
    Color? surfaceHighest,
    Color? inputFill,
    Color? border,
    Color? borderStrong,
    Color? primary,
    Color? onPrimary,
    Color? primaryContainer,
    Color? tertiary,
    Color? onBackground,
    Color? onSurfaceVariant,
    Color? muted,
    Color? warning,
    Color? star,
    Color? error,
    Color? success,
    Color? avatarAccent,
  }) {
    return AppColors(
      background: background ?? this.background,
      sidebar: sidebar ?? this.sidebar,
      listPane: listPane ?? this.listPane,
      surface: surface ?? this.surface,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      surfaceHighest: surfaceHighest ?? this.surfaceHighest,
      inputFill: inputFill ?? this.inputFill,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      tertiary: tertiary ?? this.tertiary,
      onBackground: onBackground ?? this.onBackground,
      onSurfaceVariant: onSurfaceVariant ?? this.onSurfaceVariant,
      muted: muted ?? this.muted,
      warning: warning ?? this.warning,
      star: star ?? this.star,
      error: error ?? this.error,
      success: success ?? this.success,
      avatarAccent: avatarAccent ?? this.avatarAccent,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) {
      return this;
    }
    return AppColors(
      background: Color.lerp(background, other.background, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      listPane: Color.lerp(listPane, other.listPane, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t)!,
      surfaceHighest: Color.lerp(surfaceHighest, other.surfaceHighest, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      primaryContainer: Color.lerp(
        primaryContainer,
        other.primaryContainer,
        t,
      )!,
      tertiary: Color.lerp(tertiary, other.tertiary, t)!,
      onBackground: Color.lerp(onBackground, other.onBackground, t)!,
      onSurfaceVariant: Color.lerp(
        onSurfaceVariant,
        other.onSurfaceVariant,
        t,
      )!,
      muted: Color.lerp(muted, other.muted, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      star: Color.lerp(star, other.star, t)!,
      error: Color.lerp(error, other.error, t)!,
      success: Color.lerp(success, other.success, t)!,
      avatarAccent: Color.lerp(avatarAccent, other.avatarAccent, t)!,
    );
  }
}

class AppTheme {
  static AppColors colorsOf(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppColors>() ??
        (theme.brightness == Brightness.dark ? AppColors.dark : AppColors.light);
  }

  static ThemeData light() => _buildTheme(Brightness.light, AppColors.light);

  static ThemeData dark() => _buildTheme(Brightness.dark, AppColors.dark);

  static ThemeData _buildTheme(Brightness brightness, AppColors colors) {
    final scheme = ColorScheme.fromSeed(
      seedColor: colors.primary,
      brightness: brightness,
      primary: colors.primary,
      onPrimary: colors.onPrimary,
      surface: colors.surface,
      onSurface: colors.onBackground,
      onSurfaceVariant: colors.onSurfaceVariant,
      tertiary: colors.tertiary,
      error: colors.error,
      outline: colors.borderStrong,
      outlineVariant: colors.border,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: colors.background,
      canvasColor: colors.surface,
      dividerColor: colors.border,
      colorScheme: scheme,
      fontFamily: 'Manrope',
      extensions: <ThemeExtension<dynamic>>[colors],
      appBarTheme: AppBarTheme(
        backgroundColor: colors.background,
        foregroundColor: colors.onBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      dividerTheme: DividerThemeData(color: colors.border),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.borderStrong),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.inputFill,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(colors.borderStrong),
        radius: const Radius.circular(999),
        thickness: WidgetStateProperty.all(6),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        indicatorColor: colors.surfaceHighest,
        surfaceTintColor: Colors.transparent,
      ),
    );
  }
}
