import 'package:flutter/material.dart';

class AppColors {
  static const background = Color(0xFF0B0E14);
  static const surface = Color(0xFF141923);
  static const surfaceElevated = Color(0xFF1C2331);
  static const border = Color(0xFF263042);

  static const binanceGold = Color(0xFFF0B90B);
  static const binanceGoldSoft = Color(0x33F0B90B);

  static const buyGreen = Color(0xFF0ECB81);
  static const buyGreenSoft = Color(0x280ECB81);

  static const sellRed = Color(0xFFF6465D);
  static const sellRedSoft = Color(0x28F6465D);

  static const infoBlue = Color(0xFF3B82F6);

  static const textPrimary = Color(0xFFECEFF4);
  static const textSecondary = Color(0xFF8E9AAF);
  static const textMuted = Color(0xFF606D85);
}

class AppTheme {
  static ThemeData darkTheme() {
    const scheme = ColorScheme.dark(
      primary: AppColors.binanceGold,
      onPrimary: Color(0xFF0B0E14),
      secondary: AppColors.buyGreen,
      onSecondary: Color(0xFF0B0E14),
      error: AppColors.sellRed,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceElevated,
        contentTextStyle: const TextStyle(color: AppColors.textPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
    );
  }
}
