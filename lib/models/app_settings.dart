import 'package:shared_preferences/shared_preferences.dart';

import '../services/timezone_service.dart';

enum TimeframeFilter { h1, h24, d7, d30, all }

enum PriceMetricMode { best, avg5 }

enum ChartViewMode { classic, tradingView }

class AppSettings {
  const AppSettings({
    this.intervalMinutes = 1,
    this.refreshSeconds = 10,
    this.languageCode = 'ar',
    this.filterOutliers = true,
    this.autoCheckUpdates = true,
    this.githubRepo = defaultGithubRepo,
    this.chartViewMode = ChartViewMode.tradingView,
    this.autoBackupToDrive = true,
    this.quietHoursEnabled = false,
    this.quietStartHour = 23,
    this.quietEndHour = 7,
    this.fastMonitorEnabled = false,
    this.keepScreenOn = false,
    this.pinnedCompareKeys = defaultPinnedCompareKeys,
    this.compareChartKeys = defaultCompareChartKeys,
    this.calcCommEnabled = false,
    this.calcCommSide = 'buy',
    this.calcCommMode = 'percent',
    this.calcCommCurrency = 'lyd',
    this.calcCommValue = 1.0,
    this.showWalletAvgBuyLine = true,
    this.timezoneId = AppTimezone.autoId,
    this.themeId = 'dark',
    this.defaultPriceSource = 'auto',
  });

  static const String defaultGithubRepo = 'aliazizdbab/usdt-lyd-p2p-tracker';
  static const List<String> defaultPinnedCompareKeys = [
    'p2p_buy',
    'p2p_sell',
    'usd_cash',
    'usd_check',
    'cbl_sell',
  ];
  static const List<String> defaultCompareChartKeys = [
    'p2p_buy',
    'p2p_sell',
    'usd_cash',
    'usd_check',
  ];
  static const List<int> availableIntervals = [1, 2, 5, 10, 15, 30, 60];
  static const List<int> availableRefreshSeconds = [
    5,
    10,
    15,
    30,
    60,
    120,
    300,
    900,
  ];

  final int intervalMinutes;
  final int refreshSeconds;
  final String languageCode;
  final bool filterOutliers;
  final bool autoCheckUpdates;
  final String githubRepo;
  final ChartViewMode chartViewMode;
  final bool autoBackupToDrive;
  final bool quietHoursEnabled;
  final int quietStartHour;
  final int quietEndHour;
  final bool fastMonitorEnabled;
  final bool keepScreenOn;
  final List<String> pinnedCompareKeys;
  final List<String> compareChartKeys;
  final bool calcCommEnabled;
  final String calcCommSide;
  final String calcCommMode;
  final String calcCommCurrency;
  final double calcCommValue;
  final bool showWalletAvgBuyLine;
  final String timezoneId;
  final String themeId;
  final String defaultPriceSource;

  bool get isArabic => languageCode == 'ar';

  AppSettings copyWith({
    int? intervalMinutes,
    int? refreshSeconds,
    String? languageCode,
    bool? filterOutliers,
    bool? autoCheckUpdates,
    String? githubRepo,
    ChartViewMode? chartViewMode,
    bool? autoBackupToDrive,
    bool? quietHoursEnabled,
    int? quietStartHour,
    int? quietEndHour,
    bool? fastMonitorEnabled,
    bool? keepScreenOn,
    List<String>? pinnedCompareKeys,
    List<String>? compareChartKeys,
    bool? calcCommEnabled,
    String? calcCommSide,
    String? calcCommMode,
    String? calcCommCurrency,
    double? calcCommValue,
    bool? showWalletAvgBuyLine,
    String? timezoneId,
    String? themeId,
    String? defaultPriceSource,
  }) =>
      AppSettings(
        intervalMinutes: intervalMinutes ?? this.intervalMinutes,
        refreshSeconds: refreshSeconds ?? this.refreshSeconds,
        languageCode: languageCode ?? this.languageCode,
        filterOutliers: filterOutliers ?? this.filterOutliers,
        autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
        githubRepo: githubRepo ?? this.githubRepo,
        chartViewMode: chartViewMode ?? this.chartViewMode,
        autoBackupToDrive: autoBackupToDrive ?? this.autoBackupToDrive,
        quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
        quietStartHour: quietStartHour ?? this.quietStartHour,
        quietEndHour: quietEndHour ?? this.quietEndHour,
        fastMonitorEnabled: fastMonitorEnabled ?? this.fastMonitorEnabled,
        keepScreenOn: keepScreenOn ?? this.keepScreenOn,
        pinnedCompareKeys: pinnedCompareKeys ?? this.pinnedCompareKeys,
        compareChartKeys: compareChartKeys ?? this.compareChartKeys,
        calcCommEnabled: calcCommEnabled ?? this.calcCommEnabled,
        calcCommSide: calcCommSide ?? this.calcCommSide,
        calcCommMode: calcCommMode ?? this.calcCommMode,
        calcCommCurrency: calcCommCurrency ?? this.calcCommCurrency,
        calcCommValue: calcCommValue ?? this.calcCommValue,
        showWalletAvgBuyLine:
            showWalletAvgBuyLine ?? this.showWalletAvgBuyLine,
        timezoneId: timezoneId ?? this.timezoneId,
        themeId: themeId ?? this.themeId,
        defaultPriceSource: defaultPriceSource ?? this.defaultPriceSource,
      );

  Map<String, dynamic> toBackupJson() => {
        'interval_minutes': intervalMinutes,
        'refresh_seconds': refreshSeconds,
        'language_code': languageCode,
        'filter_outliers': filterOutliers,
        'auto_check_updates': autoCheckUpdates,
        'chart_view_mode':
            chartViewMode == ChartViewMode.tradingView ? 'tradingview' : 'classic',
        'auto_backup_to_drive': autoBackupToDrive,
        'quiet_hours_enabled': quietHoursEnabled,
        'quiet_start_hour': quietStartHour,
        'quiet_end_hour': quietEndHour,
        'keep_screen_on': keepScreenOn,
        'pinned_compare_keys': pinnedCompareKeys,
        'compare_chart_keys': compareChartKeys,
        'calc_comm_enabled': calcCommEnabled,
        'calc_comm_side': calcCommSide,
        'calc_comm_mode': calcCommMode,
        'calc_comm_currency': calcCommCurrency,
        'calc_comm_value': calcCommValue,
        'show_wallet_avg_buy_line': showWalletAvgBuyLine,
        'timezone_id': timezoneId,
        'theme_id': themeId,
        'default_price_source': defaultPriceSource,
      };

  AppSettings mergeFromBackupJson(Map<String, dynamic> json) {
    final modeStr = json['chart_view_mode'] as String?;
    return copyWith(
      intervalMinutes: (json['interval_minutes'] as num?)?.toInt(),
      refreshSeconds: (json['refresh_seconds'] as num?)?.toInt(),
      languageCode: json['language_code'] as String?,
      filterOutliers: json['filter_outliers'] as bool?,
      autoCheckUpdates: json['auto_check_updates'] as bool?,
      chartViewMode: modeStr == null
          ? null
          : (modeStr == 'tradingview'
              ? ChartViewMode.tradingView
              : ChartViewMode.classic),
      autoBackupToDrive: json['auto_backup_to_drive'] as bool?,
      quietHoursEnabled: json['quiet_hours_enabled'] as bool?,
      quietStartHour: (json['quiet_start_hour'] as num?)?.toInt(),
      quietEndHour: (json['quiet_end_hour'] as num?)?.toInt(),
      keepScreenOn: json['keep_screen_on'] as bool?,
      pinnedCompareKeys: (json['pinned_compare_keys'] is List)
          ? (json['pinned_compare_keys'] as List)
              .map((e) => '$e')
              .toList()
          : null,
      compareChartKeys: (json['compare_chart_keys'] is List)
          ? (json['compare_chart_keys'] as List)
              .map((e) => '$e')
              .toList()
          : null,
      calcCommEnabled: json['calc_comm_enabled'] as bool?,
      calcCommSide: json['calc_comm_side'] as String?,
      calcCommMode: json['calc_comm_mode'] as String?,
      calcCommCurrency: json['calc_comm_currency'] as String?,
      calcCommValue: (json['calc_comm_value'] as num?)?.toDouble(),
      showWalletAvgBuyLine: json['show_wallet_avg_buy_line'] as bool?,
      timezoneId: json['timezone_id'] as String?,
      themeId: json['theme_id'] as String?,
      defaultPriceSource: json['default_price_source'] as String?,
    );
  }

  static const _kInterval = 'interval_minutes';
  static const _kRefreshSeconds = 'refresh_seconds';
  static const _kLanguage = 'language_code';
  static const _kFilterOutliers = 'filter_outliers';
  static const _kAutoCheckUpdates = 'auto_check_updates';
  static const _kGithubRepo = 'github_repo';
  static const _kChartViewMode = 'chart_view_mode';
  static const _kAutoBackupToDrive = 'auto_backup_to_drive';
  static const _kQuietEnabled = 'quiet_hours_enabled';
  static const _kQuietStart = 'quiet_start_hour';
  static const _kQuietEnd = 'quiet_end_hour';
  static const _kFastMonitor = 'fast_monitor_enabled';
  static const _kKeepScreenOn = 'keep_screen_on';
  static const _kPinnedCompareKeys = 'pinned_compare_keys';
  static const _kCompareChartKeys = 'compare_chart_keys';
  static const _kCalcCommEnabled = 'calc_comm_enabled';
  static const _kCalcCommSide = 'calc_comm_side';
  static const _kCalcCommMode = 'calc_comm_mode';
  static const _kCalcCommCurrency = 'calc_comm_currency';
  static const _kCalcCommValue = 'calc_comm_value';
  static const _kShowWalletAvgBuyLine = 'show_wallet_avg_buy_line';
  static const _kTimezoneId = 'timezone_id';
  static const _kThemeId = 'theme_id';
  static const _kDefaultPriceSource = 'default_price_source';

  static Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final rawMode = prefs.getString(_kChartViewMode);
    final mode = rawMode == 'classic'
        ? ChartViewMode.classic
        : ChartViewMode.tradingView;
    final tzId = prefs.getString(_kTimezoneId) ?? AppTimezone.autoId;
    AppTimezone.setActive(tzId);
    return AppSettings(
      intervalMinutes: prefs.getInt(_kInterval) ?? 1,
      refreshSeconds: prefs.getInt(_kRefreshSeconds) ?? 10,
      languageCode: prefs.getString(_kLanguage) ?? 'ar',
      filterOutliers: prefs.getBool(_kFilterOutliers) ?? true,
      autoCheckUpdates: prefs.getBool(_kAutoCheckUpdates) ?? true,
      githubRepo: prefs.getString(_kGithubRepo) ?? defaultGithubRepo,
      chartViewMode: mode,
      autoBackupToDrive: prefs.getBool(_kAutoBackupToDrive) ?? true,
      quietHoursEnabled: prefs.getBool(_kQuietEnabled) ?? false,
      quietStartHour: prefs.getInt(_kQuietStart) ?? 23,
      quietEndHour: prefs.getInt(_kQuietEnd) ?? 7,
      fastMonitorEnabled: prefs.getBool(_kFastMonitor) ?? false,
      keepScreenOn: prefs.getBool(_kKeepScreenOn) ?? false,
      pinnedCompareKeys:
          prefs.getStringList(_kPinnedCompareKeys) ?? defaultPinnedCompareKeys,
      compareChartKeys:
          prefs.getStringList(_kCompareChartKeys) ?? defaultCompareChartKeys,
      calcCommEnabled: prefs.getBool(_kCalcCommEnabled) ?? false,
      calcCommSide: prefs.getString(_kCalcCommSide) ?? 'buy',
      calcCommMode: prefs.getString(_kCalcCommMode) ?? 'percent',
      calcCommCurrency: prefs.getString(_kCalcCommCurrency) ?? 'lyd',
      calcCommValue: prefs.getDouble(_kCalcCommValue) ?? 1.0,
      showWalletAvgBuyLine: prefs.getBool(_kShowWalletAvgBuyLine) ?? true,
      timezoneId: tzId,
      themeId: prefs.getString(_kThemeId) ?? 'dark',
      defaultPriceSource: prefs.getString(_kDefaultPriceSource) ?? 'auto',
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kInterval, intervalMinutes);
    await prefs.setInt(_kRefreshSeconds, refreshSeconds);
    await prefs.setString(_kLanguage, languageCode);
    await prefs.setBool(_kFilterOutliers, filterOutliers);
    await prefs.setBool(_kAutoCheckUpdates, autoCheckUpdates);
    await prefs.setString(_kGithubRepo, githubRepo);
    await prefs.setString(
      _kChartViewMode,
      chartViewMode == ChartViewMode.tradingView ? 'tradingview' : 'classic',
    );
    await prefs.setBool(_kAutoBackupToDrive, autoBackupToDrive);
    await prefs.setBool(_kQuietEnabled, quietHoursEnabled);
    await prefs.setInt(_kQuietStart, quietStartHour);
    await prefs.setInt(_kQuietEnd, quietEndHour);
    await prefs.setBool(_kFastMonitor, fastMonitorEnabled);
    await prefs.setBool(_kKeepScreenOn, keepScreenOn);
    await prefs.setStringList(_kPinnedCompareKeys, pinnedCompareKeys);
    await prefs.setStringList(_kCompareChartKeys, compareChartKeys);
    await prefs.setBool(_kCalcCommEnabled, calcCommEnabled);
    await prefs.setString(_kCalcCommSide, calcCommSide);
    await prefs.setString(_kCalcCommMode, calcCommMode);
    await prefs.setString(_kCalcCommCurrency, calcCommCurrency);
    await prefs.setDouble(_kCalcCommValue, calcCommValue);
    await prefs.setBool(_kShowWalletAvgBuyLine, showWalletAvgBuyLine);
    await prefs.setString(_kTimezoneId, timezoneId);
    await prefs.setString(_kThemeId, themeId);
    await prefs.setString(_kDefaultPriceSource, defaultPriceSource);
    AppTimezone.setActive(timezoneId);
  }
}
