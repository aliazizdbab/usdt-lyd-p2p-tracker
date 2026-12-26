import 'package:shared_preferences/shared_preferences.dart';

enum TimeframeFilter { h1, h24, d7, d30, all }

enum PriceMetricMode { best, avg5 }

enum ChartViewMode { classic, tradingView }

class AppSettings {
  const AppSettings({
    this.intervalMinutes = 5,
    this.languageCode = 'ar',
    this.filterOutliers = true,
    this.autoCheckUpdates = true,
    this.githubRepo = defaultGithubRepo,
    this.chartViewMode = ChartViewMode.classic,
    this.autoBackupToDrive = true,
  });

  static const String defaultGithubRepo = 'aliazizdbab/usdt-lyd-p2p-tracker';
  static const List<int> availableIntervals = [1, 2, 5, 10, 15, 30, 60];

  final int intervalMinutes;
  final String languageCode;
  final bool filterOutliers;
  final bool autoCheckUpdates;
  final String githubRepo;
  final ChartViewMode chartViewMode;
  final bool autoBackupToDrive;

  bool get isArabic => languageCode == 'ar';

  AppSettings copyWith({
    int? intervalMinutes,
    String? languageCode,
    bool? filterOutliers,
    bool? autoCheckUpdates,
    String? githubRepo,
    ChartViewMode? chartViewMode,
    bool? autoBackupToDrive,
  }) =>
      AppSettings(
        intervalMinutes: intervalMinutes ?? this.intervalMinutes,
        languageCode: languageCode ?? this.languageCode,
        filterOutliers: filterOutliers ?? this.filterOutliers,
        autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
        githubRepo: githubRepo ?? this.githubRepo,
        chartViewMode: chartViewMode ?? this.chartViewMode,
        autoBackupToDrive: autoBackupToDrive ?? this.autoBackupToDrive,
      );

  Map<String, dynamic> toBackupJson() => {
        'interval_minutes': intervalMinutes,
        'language_code': languageCode,
        'filter_outliers': filterOutliers,
        'auto_check_updates': autoCheckUpdates,
        'chart_view_mode':
            chartViewMode == ChartViewMode.tradingView ? 'tradingview' : 'classic',
        'auto_backup_to_drive': autoBackupToDrive,
      };

  AppSettings mergeFromBackupJson(Map<String, dynamic> json) {
    final modeStr = json['chart_view_mode'] as String?;
    return copyWith(
      intervalMinutes: (json['interval_minutes'] as num?)?.toInt(),
      languageCode: json['language_code'] as String?,
      filterOutliers: json['filter_outliers'] as bool?,
      autoCheckUpdates: json['auto_check_updates'] as bool?,
      chartViewMode: modeStr == null
          ? null
          : (modeStr == 'tradingview'
              ? ChartViewMode.tradingView
              : ChartViewMode.classic),
      autoBackupToDrive: json['auto_backup_to_drive'] as bool?,
    );
  }

  static const _kInterval = 'interval_minutes';
  static const _kLanguage = 'language_code';
  static const _kFilterOutliers = 'filter_outliers';
  static const _kAutoCheckUpdates = 'auto_check_updates';
  static const _kGithubRepo = 'github_repo';
  static const _kChartViewMode = 'chart_view_mode';
  static const _kAutoBackupToDrive = 'auto_backup_to_drive';

  static Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final rawMode = prefs.getString(_kChartViewMode);
    final mode = rawMode == 'tradingview'
        ? ChartViewMode.tradingView
        : ChartViewMode.classic;
    return AppSettings(
      intervalMinutes: prefs.getInt(_kInterval) ?? 5,
      languageCode: prefs.getString(_kLanguage) ?? 'ar',
      filterOutliers: prefs.getBool(_kFilterOutliers) ?? true,
      autoCheckUpdates: prefs.getBool(_kAutoCheckUpdates) ?? true,
      githubRepo: prefs.getString(_kGithubRepo) ?? defaultGithubRepo,
      chartViewMode: mode,
      autoBackupToDrive: prefs.getBool(_kAutoBackupToDrive) ?? true,
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kInterval, intervalMinutes);
    await prefs.setString(_kLanguage, languageCode);
    await prefs.setBool(_kFilterOutliers, filterOutliers);
    await prefs.setBool(_kAutoCheckUpdates, autoCheckUpdates);
    await prefs.setString(_kGithubRepo, githubRepo);
    await prefs.setString(
      _kChartViewMode,
      chartViewMode == ChartViewMode.tradingView ? 'tradingview' : 'classic',
    );
    await prefs.setBool(_kAutoBackupToDrive, autoBackupToDrive);
  }
}
