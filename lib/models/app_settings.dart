import 'package:shared_preferences/shared_preferences.dart';

enum TimeframeFilter { h1, h24, d7, d30, all }

enum PriceMetricMode { best, avg5 }

class AppSettings {
  const AppSettings({
    this.intervalMinutes = 5,
    this.languageCode = 'ar',
    this.filterOutliers = true,
    this.autoCheckUpdates = true,
    this.githubRepo = defaultGithubRepo,
  });

  static const String defaultGithubRepo = 'aliazizdbab/usdt-lyd-p2p-tracker';
  static const List<int> availableIntervals = [1, 2, 5, 10, 15, 30, 60];

  final int intervalMinutes;
  final String languageCode;
  final bool filterOutliers;
  final bool autoCheckUpdates;
  final String githubRepo;

  bool get isArabic => languageCode == 'ar';

  AppSettings copyWith({
    int? intervalMinutes,
    String? languageCode,
    bool? filterOutliers,
    bool? autoCheckUpdates,
    String? githubRepo,
  }) =>
      AppSettings(
        intervalMinutes: intervalMinutes ?? this.intervalMinutes,
        languageCode: languageCode ?? this.languageCode,
        filterOutliers: filterOutliers ?? this.filterOutliers,
        autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
        githubRepo: githubRepo ?? this.githubRepo,
      );

  static const _kInterval = 'interval_minutes';
  static const _kLanguage = 'language_code';
  static const _kFilterOutliers = 'filter_outliers';
  static const _kAutoCheckUpdates = 'auto_check_updates';
  static const _kGithubRepo = 'github_repo';

  static Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(
      intervalMinutes: prefs.getInt(_kInterval) ?? 5,
      languageCode: prefs.getString(_kLanguage) ?? 'ar',
      filterOutliers: prefs.getBool(_kFilterOutliers) ?? true,
      autoCheckUpdates: prefs.getBool(_kAutoCheckUpdates) ?? true,
      githubRepo: prefs.getString(_kGithubRepo) ?? defaultGithubRepo,
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kInterval, intervalMinutes);
    await prefs.setString(_kLanguage, languageCode);
    await prefs.setBool(_kFilterOutliers, filterOutliers);
    await prefs.setBool(_kAutoCheckUpdates, autoCheckUpdates);
    await prefs.setString(_kGithubRepo, githubRepo);
  }
}
