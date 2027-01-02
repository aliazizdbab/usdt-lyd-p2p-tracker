import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum AppThemeId {
  dark('dark'),
  light('light'),
  gold('gold'),
  silver('silver'),
  gray('gray');

  const AppThemeId(this.id);
  final String id;

  static AppThemeId fromId(String? raw) {
    for (final v in AppThemeId.values) {
      if (v.id == raw) return v;
    }
    return AppThemeId.dark;
  }

  String label({required bool isArabic}) => switch (this) {
        AppThemeId.dark => isArabic ? 'داكن' : 'Dark',
        AppThemeId.light => isArabic ? 'فاتح' : 'Light',
        AppThemeId.gold => isArabic ? 'ذهبي' : 'Gold',
        AppThemeId.silver => isArabic ? 'فضي' : 'Silver',
        AppThemeId.gray => isArabic ? 'رمادي' : 'Gray',
      };
}

class AppThemePalette {
  const AppThemePalette({
    required this.id,
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.binanceGold,
    required this.binanceGoldSoft,
    required this.buyGreen,
    required this.buyGreenSoft,
    required this.sellRed,
    required this.sellRedSoft,
    required this.infoBlue,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.chartBgHex,
    required this.chartSurfaceHex,
    required this.chartGridHex,
    required this.chartBorderHex,
    required this.chartTextHex,
    required this.previewSwatch,
  });

  final AppThemeId id;
  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color binanceGold;
  final Color binanceGoldSoft;
  final Color buyGreen;
  final Color buyGreenSoft;
  final Color sellRed;
  final Color sellRedSoft;
  final Color infoBlue;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final String chartBgHex;
  final String chartSurfaceHex;
  final String chartGridHex;
  final String chartBorderHex;
  final String chartTextHex;
  final Color previewSwatch;

  bool get isLight => brightness == Brightness.light;

  static const AppThemePalette dark = AppThemePalette(
    id: AppThemeId.dark,
    brightness: Brightness.dark,
    background: Color(0xFF0B0E14),
    surface: Color(0xFF141923),
    surfaceElevated: Color(0xFF1C2331),
    border: Color(0xFF263042),
    binanceGold: Color(0xFFF0B90B),
    binanceGoldSoft: Color(0x33F0B90B),
    buyGreen: Color(0xFF0ECB81),
    buyGreenSoft: Color(0x280ECB81),
    sellRed: Color(0xFFF6465D),
    sellRedSoft: Color(0x28F6465D),
    infoBlue: Color(0xFF3B82F6),
    textPrimary: Color(0xFFECEFF4),
    textSecondary: Color(0xFF8E9AAF),
    textMuted: Color(0xFF606D85),
    chartBgHex: '#131722',
    chartSurfaceHex: '#1E222D',
    chartGridHex: 'rgba(42,46,57,0.45)',
    chartBorderHex: '#2A2E39',
    chartTextHex: '#9598A1',
    previewSwatch: Color(0xFF141923),
  );

  static const AppThemePalette light = AppThemePalette(
    id: AppThemeId.light,
    brightness: Brightness.light,
    background: Color(0xFFF4F6FA),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFEBF0F6),
    border: Color(0xFFD5DCE6),
    binanceGold: Color(0xFFC98F00),
    binanceGoldSoft: Color(0x26C98F00),
    buyGreen: Color(0xFF059669),
    buyGreenSoft: Color(0x22059669),
    sellRed: Color(0xFFDC2626),
    sellRedSoft: Color(0x20DC2626),
    infoBlue: Color(0xFF2563EB),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF64748B),
    chartBgHex: '#FFFFFF',
    chartSurfaceHex: '#F1F5F9',
    chartGridHex: 'rgba(148,163,184,0.28)',
    chartBorderHex: '#CBD5E1',
    chartTextHex: '#475569',
    previewSwatch: Color(0xFFFFFFFF),
  );

  static const AppThemePalette gold = AppThemePalette(
    id: AppThemeId.gold,
    brightness: Brightness.dark,
    background: Color(0xFF141008),
    surface: Color(0xFF1F190C),
    surfaceElevated: Color(0xFF2B2210),
    border: Color(0xFF4B3A18),
    binanceGold: Color(0xFFF6C445),
    binanceGoldSoft: Color(0x36F6C445),
    buyGreen: Color(0xFF10B981),
    buyGreenSoft: Color(0x2810B981),
    sellRed: Color(0xFFF43F5E),
    sellRedSoft: Color(0x28F43F5E),
    infoBlue: Color(0xFF60A5FA),
    textPrimary: Color(0xFFFCF6E5),
    textSecondary: Color(0xFFC8B68A),
    textMuted: Color(0xFF8F7E59),
    chartBgHex: '#17120A',
    chartSurfaceHex: '#241C0E',
    chartGridHex: 'rgba(246,196,69,0.12)',
    chartBorderHex: '#4A3918',
    chartTextHex: '#C8B68A',
    previewSwatch: Color(0xFFF0B90B),
  );

  static const AppThemePalette silver = AppThemePalette(
    id: AppThemeId.silver,
    brightness: Brightness.light,
    background: Color(0xFFE4E8EF),
    surface: Color(0xFFF3F5F9),
    surfaceElevated: Color(0xFFD9DFE9),
    border: Color(0xFFB5BFCF),
    binanceGold: Color(0xFF475569),
    binanceGoldSoft: Color(0x26475569),
    buyGreen: Color(0xFF047857),
    buyGreenSoft: Color(0x22047857),
    sellRed: Color(0xFFB91C1C),
    sellRedSoft: Color(0x20B91C1C),
    infoBlue: Color(0xFF1D4ED8),
    textPrimary: Color(0xFF111827),
    textSecondary: Color(0xFF374151),
    textMuted: Color(0xFF6B7280),
    chartBgHex: '#EEF1F6',
    chartSurfaceHex: '#E1E6EF',
    chartGridHex: 'rgba(100,116,139,0.22)',
    chartBorderHex: '#B5BFCF',
    chartTextHex: '#334155',
    previewSwatch: Color(0xFFC0C8D4),
  );

  static const AppThemePalette gray = AppThemePalette(
    id: AppThemeId.gray,
    brightness: Brightness.dark,
    background: Color(0xFF1E2024),
    surface: Color(0xFF282B31),
    surfaceElevated: Color(0xFF333740),
    border: Color(0xFF454B57),
    binanceGold: Color(0xFFEAB308),
    binanceGoldSoft: Color(0x30EAB308),
    buyGreen: Color(0xFF22C55E),
    buyGreenSoft: Color(0x2822C55E),
    sellRed: Color(0xFFEF4444),
    sellRedSoft: Color(0x28EF4444),
    infoBlue: Color(0xFF60A5FA),
    textPrimary: Color(0xFFF3F4F6),
    textSecondary: Color(0xFFAEB5C2),
    textMuted: Color(0xFF7D8594),
    chartBgHex: '#212429',
    chartSurfaceHex: '#2B2F36',
    chartGridHex: 'rgba(156,163,175,0.16)',
    chartBorderHex: '#454B57',
    chartTextHex: '#AEB5C2',
    previewSwatch: Color(0xFF5A6270),
  );

  static AppThemePalette forId(AppThemeId id) => switch (id) {
        AppThemeId.dark => dark,
        AppThemeId.light => light,
        AppThemeId.gold => gold,
        AppThemeId.silver => silver,
        AppThemeId.gray => gray,
      };
}

class AppColors {
  static AppThemePalette _active = AppThemePalette.dark;

  static AppThemePalette get palette => _active;
  static AppThemeId get activeThemeId => _active.id;
  static bool get isLight => _active.isLight;

  static void applyPalette(AppThemePalette p) {
    _active = p;
  }

  static Color get background => _active.background;
  static Color get surface => _active.surface;
  static Color get surfaceElevated => _active.surfaceElevated;
  static Color get border => _active.border;

  static Color get binanceGold => _active.binanceGold;
  static Color get binanceGoldSoft => _active.binanceGoldSoft;

  static Color get buyGreen => _active.buyGreen;
  static Color get buyGreenSoft => _active.buyGreenSoft;

  static Color get sellRed => _active.sellRed;
  static Color get sellRedSoft => _active.sellRedSoft;

  static Color get infoBlue => _active.infoBlue;

  static Color get textPrimary => _active.textPrimary;
  static Color get textSecondary => _active.textSecondary;
  static Color get textMuted => _active.textMuted;
}

class AppTheme {
  static void apply(String themeId) {
    final p = AppThemePalette.forId(AppThemeId.fromId(themeId));
    AppColors.applyPalette(p);
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            p.isLight ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: p.background,
        systemNavigationBarIconBrightness:
            p.isLight ? Brightness.dark : Brightness.light,
      ),
    );
  }

  static Map<String, dynamic> chartThemePayload() {
    final p = AppColors.palette;
    return {
      'isLight': p.isLight,
      'bg': p.chartBgHex,
      'surface': p.chartSurfaceHex,
      'grid': p.chartGridHex,
      'border': p.chartBorderHex,
      'text': p.chartTextHex,
    };
  }

  static ThemeData themeData([String themeId = 'dark']) {
    final p = AppThemePalette.forId(AppThemeId.fromId(themeId));
    AppColors.applyPalette(p);

    final scheme = p.isLight
        ? ColorScheme.light(
            primary: p.binanceGold,
            onPrimary: Colors.white,
            secondary: p.buyGreen,
            onSecondary: Colors.white,
            error: p.sellRed,
            surface: p.surface,
            onSurface: p.textPrimary,
          )
        : ColorScheme.dark(
            primary: p.binanceGold,
            onPrimary: p.background,
            secondary: p.buyGreen,
            onSecondary: p.background,
            error: p.sellRed,
            surface: p.surface,
            onSurface: p.textPrimary,
          );

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.background,
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: p.border, width: 1),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      dividerTheme: DividerThemeData(
        color: p.border,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.surfaceElevated,
        contentTextStyle: TextStyle(color: p.textPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: p.border),
        ),
      ),
    );
  }

  static ThemeData darkTheme() => themeData('dark');
}
