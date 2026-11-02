import 'package:flutter/material.dart';

class AppColors {
  AppColors._();
  static const background = Color(0xFFFFFFFF);
  static const surface = Color(0xFFF4F6FA);
  static const border = Color(0xFFE5E9F1);
  static const primary = Color(0xFF1F5FD6);
  static const primarySoft = Color(0xFFE8F0FE);
  static const navy = Color(0xFF0B1B3A);
  static const muted = Color(0xFF5E6C86);
  static const danger = Color(0xFFD32F2F);
  static const dangerSoft = Color(0xFFFDECEC);
  static const success = Color(0xFF1B8A5A);
  static const successSoft = Color(0xFFE6F5EE);
  static const amber = Color(0xFFF5A623);
  static const shadow = Color(0x0F0B1B3A);
}

class AppText {
  AppText._();
  static const h1 = TextStyle(
    fontSize: 26, fontWeight: FontWeight.w700, color: AppColors.navy,
    letterSpacing: -0.4, height: 1.2,
  );
  static const h2 = TextStyle(
    fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.navy,
    letterSpacing: -0.2, height: 1.25,
  );
  static const title = TextStyle(
    fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.navy, height: 1.3,
  );
  static const body = TextStyle(
    fontSize: 15, fontWeight: FontWeight.w400, color: AppColors.navy, height: 1.45,
  );
  static const caption = TextStyle(
    fontSize: 12.5, fontWeight: FontWeight.w500, color: AppColors.muted, height: 1.35,
  );
  static const label = TextStyle(
    fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted, letterSpacing: 0.2,
  );
}

class AppTheme {
  AppTheme._();

  /// The app is light-mode only; there is intentionally no dark theme.
  static ThemeData get light {
    const scheme = ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: Colors.white,
      secondary: AppColors.primary,
      onSecondary: Colors.white,
      surface: AppColors.background,
      onSurface: AppColors.navy,
      error: AppColors.danger,
      onError: Colors.white,
      outline: AppColors.border,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      canvasColor: AppColors.background,
      dividerColor: AppColors.border,
      splashFactory: InkRipple.splashFactory,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.navy,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
