import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/lydollar_models.dart';
import '../models/pinned_custom_chart.dart';
import '../models/price_snapshot.dart';
import '../models/wallet_transaction.dart';
import '../services/background_service.dart';
import '../services/binance_p2p_service.dart';
import '../services/cloud_history_service.dart';
import '../services/database_service.dart';
import '../services/google_drive_backup_service.dart';
import '../services/live_monitor_bridge.dart';
import '../services/lydollar_service.dart';
import '../services/market_data_service.dart';
import '../services/notification_price_parser.dart';
import '../services/receipt_ocr_bridge.dart';
import '../services/timezone_service.dart';
import '../services/update_service.dart';
import '../services/wallet_calculator.dart';
import '../theme/app_theme.dart';
import '../widgets/custom_chart_builder_sheet.dart';
import '../widgets/custom_compare_card.dart';
import '../widgets/custom_compare_chart_card.dart';
import '../widgets/history_table.dart';
import '../widgets/price_chart_card.dart';
import '../widgets/settings_sheet.dart';
import '../widgets/summary_cards.dart';
import '../widgets/timezone_picker_sheet.dart';
import '../widgets/tradingview_chart_card.dart';
import 'alerts_screen.dart';
import 'analysis_screen.dart';
import 'backup_reports_screen.dart';
import 'calculator_screen.dart';
import 'libya_prices_screen.dart';
import 'p2p_depth_screen.dart';
import 'planner_screen.dart';
import 'tradingview_fullscreen_screen.dart';
import 'wallet_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.initialSettings,
    required this.onSettingsChanged,
  });

  final AppSettings initialSettings;
  final ValueChanged<AppSettings> onSettingsChanged;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  final BinanceP2PService _p2pService = BinanceP2PService();
  final CloudHistoryService _cloudService = CloudHistoryService();
  final UpdateService _updateService = UpdateService();
  final GoogleDriveBackupService _driveService = GoogleDriveBackupService();
  final LydollarService _lydollarService = LydollarService();
  final DatabaseService _db = DatabaseService.instance;

  late AppSettings _settings;
  Timer? _countdownTimer;
  Timer? _retryTimer;
  Timer? _driveBackupDebounce;
  Timer? _lydollarTimer;
  DateTime? _lastCloudHistorySyncUtc;

  int _selectedTab = 0;
  late int _secondsRemaining;
  int _consecutiveFailures = 0;

  PriceSnapshot? _latest;
  List<PriceSnapshot> _buyHistory = const [];
  List<PriceSnapshot> _sellHistory = const [];
  List<PriceSnapshot> _tvHistory = const [];
  List<PriceSnapshot> _recent = const [];
  List<WalletTransaction> _transactions = const [];
  List<LydollarAssetSummary> _lydollarSummaries = const [];
  List<LydollarAssetSummary> _lydollarBySource = const [];
  List<LydollarNewsItem> _lydollarNews = const [];
  List<PinnedCustomChart> _pinnedCharts = const [];
  int _totalCount = 0;
  int _activeAlertsCount = 0;
  int _dbDataVersion = 0;
  bool _syncingLydollar = false;

  TimeframeFilter _buyTimeframe = TimeframeFilter.h24;
  TimeframeFilter _sellTimeframe = TimeframeFilter.h24;
  TimeframeFilter _tvTimeframe = TimeframeFilter.h24;
  PriceMetricMode _buyMetric = PriceMetricMode.best;
  PriceMetricMode _sellMetric = PriceMetricMode.best;
  PriceMetricMode _tvMetric = PriceMetricMode.best;

  bool _isRefreshing = false;
  bool _initialLoaded = false;
  String? _errorBanner;
  String _appVersion = '';
  UpdateInfo? _pendingUpdate;

  GoogleSignInAccount? _googleUser;
  String? _lastBackupUtc;
  List<String> _pendingSharedReceiptPaths = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _settings = widget.initialSettings;
    _secondsRemaining = _settings.refreshSeconds;
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _appVersion = info.version);
      }
    } catch (_) {}

    _lastBackupUtc = await GoogleDriveBackupService.getLastDriveBackupUtc();
    unawaited(
      _driveService.signInSilently().then((acc) {
        if (mounted && acc != null) {
          setState(() => _googleUser = acc);
        }
      }),
    );

    await _reloadFromDb();
    if (mounted) {
      setState(() => _initialLoaded = true);
    }

    _startCountdownTicker();
    _startLydollarTimer();
    unawaited(LiveMonitorBridge.setKeepScreenOn(_settings.keepScreenOn));

    ReceiptOcrBridge.setOnSharedImagesListener((paths) {
      if (!mounted || paths.isEmpty) return;
      setState(() {
        _selectedTab = 5;
        _pendingSharedReceiptPaths = paths;
      });
    });
    unawaited(
      ReceiptOcrBridge.consumePendingSharedImages().then((paths) {
        if (!mounted || paths.isEmpty) return;
        setState(() {
          _selectedTab = 5;
          _pendingSharedReceiptPaths = paths;
        });
      }),
    );

    // Wire live Android NotificationListenerService price capture (opt-in).
    NotificationPriceBridge.setOnLiveNotificationListener((payload) {
      unawaited(_ingestNotificationPayloads([payload]));
    });
    unawaited(_drainCapturedNotifications());

    // Immediately sync BOTH 24/7 cloud history, live Binance P2P, and @lydollar.
    unawaited(_syncAll(includeCloudHistory: true));
    unawaited(_syncLydollar());

    if (_settings.autoCheckUpdates) {
      unawaited(_checkForUpdates(silent: true));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startCountdownTicker();
      _startLydollarTimer();
      unawaited(_drainCapturedNotifications());
      _syncIfStale();
    } else if (state == AppLifecycleState.paused) {
      _countdownTimer?.cancel();
      _lydollarTimer?.cancel();
      _retryTimer?.cancel();
    }
  }

  Future<void> _syncIfStale() async {
    await _reloadFromDb();
    unawaited(_syncLydollarQuick());
    final latest = _latest;
    final age = latest == null
        ? const Duration(days: 1)
        : DateTime.now().toUtc().difference(latest.timestampUtc);
    if (age.inSeconds >= _settings.refreshSeconds) {
      unawaited(_syncAll(includeCloudHistory: _shouldSyncCloudHistory()));
    }
  }

  bool _shouldSyncCloudHistory() {
    final last = _lastCloudHistorySyncUtc;
    if (last == null) return true;
    return DateTime.now().toUtc().difference(last) >=
        const Duration(minutes: 5);
  }

  void _startLydollarTimer() {
    _lydollarTimer?.cancel();
    _lydollarTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        unawaited(_syncLydollarQuick());
      }
    });
  }

  Future<void> _syncLydollarQuick() async {
    if (_syncingLydollar) return;
    if (mounted) setState(() => _syncingLydollar = true);
    try {
      await _lydollarService.syncLatestPageOnly();
      await _reloadFromDb();
    } catch (_) {
    } finally {
      if (mounted) setState(() => _syncingLydollar = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTimer?.cancel();
    _lydollarTimer?.cancel();
    _retryTimer?.cancel();
    _driveBackupDebounce?.cancel();
    _p2pService.dispose();
    _cloudService.dispose();
    _updateService.dispose();
    _driveService.dispose();
    _lydollarService.dispose();
    ReceiptOcrBridge.setOnSharedImagesListener(null);
    NotificationPriceBridge.setOnLiveNotificationListener(null);
    super.dispose();
  }

  Future<void> _drainCapturedNotifications() async {
    try {
      final buffered = await NotificationPriceBridge.consumeBufferedNotifications();
      if (buffered.isNotEmpty) {
        await _ingestNotificationPayloads(buffered);
      }
    } catch (_) {}
  }

  Future<void> _ingestNotificationPayloads(
    List<CapturedNotificationPayload> payloads,
  ) async {
    if (payloads.isEmpty) return;
    final parsed = <LydollarRatePoint>[];
    for (final payload in payloads) {
      parsed.addAll(NotificationPriceParser.parse(payload));
    }
    if (parsed.isEmpty) return;
    await _db.upsertLydollarRates(parsed);
    await _reloadFromDb();
  }

  void _startCountdownTicker() {
    _countdownTimer?.cancel();
    if (_secondsRemaining <= 0 ||
        _secondsRemaining > _settings.refreshSeconds) {
      _secondsRemaining = _settings.refreshSeconds;
    }

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _isRefreshing) return;
      if (_secondsRemaining <= 1) {
        setState(() => _secondsRemaining = _settings.refreshSeconds);
        unawaited(_syncAll(includeCloudHistory: _shouldSyncCloudHistory()));
      } else {
        setState(() => _secondsRemaining -= 1);
      }
    });
  }

  Future<void> _reloadFromDb() async {
    final results = await Future.wait([
      _db.getLatestSnapshot(),
      _db.getSnapshots(timeframe: _buyTimeframe),
      _db.getSnapshots(timeframe: _sellTimeframe),
      _db.getSnapshots(timeframe: _tvTimeframe, maxPoints: null),
      _db.getRecentSnapshots(limit: 20),
      _db.getCount(),
      _db.getTransactions(),
      _db.getActiveAlertRuleCount(),
      _db.getAllLydollarAssetSummaries(),
      _db.getLydollarNews(limit: 40),
      _db.getLydollarAssetSummariesBySource(),
      _db.getPinnedCharts(),
    ]);

    if (!mounted) return;
    setState(() {
      _latest = results[0] as PriceSnapshot?;
      _buyHistory = results[1] as List<PriceSnapshot>;
      _sellHistory = results[2] as List<PriceSnapshot>;
      _tvHistory = results[3] as List<PriceSnapshot>;
      _recent = results[4] as List<PriceSnapshot>;
      _totalCount = results[5] as int;
      _transactions = results[6] as List<WalletTransaction>;
      _activeAlertsCount = results[7] as int;
      _lydollarSummaries = results[8] as List<LydollarAssetSummary>;
      _lydollarNews = results[9] as List<LydollarNewsItem>;
      _lydollarBySource = results[10] as List<LydollarAssetSummary>;
      _pinnedCharts = results[11] as List<PinnedCustomChart>;
      _dbDataVersion += 1;
    });
  }

  Future<void> _openCustomChartBuilder({
    PinnedCustomChart? existing,
    List<String>? initialKeys,
  }) async {
    final s = AppStrings(isArabic: _settings.isArabic);
    final saved = await showModalBottomSheet<PinnedCustomChart>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Directionality(
        textDirection: _settings.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: CustomChartBuilderSheet(
          strings: s,
          latestP2p: _latest,
          combinedSummaries: _lydollarSummaries,
          bySourceSummaries: _lydollarBySource,
          existing: existing,
          initialKeys: initialKeys,
        ),
      ),
    );
    if (saved == null) return;
    if (saved.id != null) {
      await _db.updatePinnedChart(saved);
    } else {
      await _db.insertPinnedChart(
        saved.copyWith(sortOrder: _pinnedCharts.length),
      );
    }
    await _reloadFromDb();
    _scheduleAutoDriveBackup();
    if (mounted && saved.isPinned && _selectedTab != 0) {
      setState(() => _selectedTab = 0);
    }
  }

  Future<void> _togglePinChart(PinnedCustomChart chart, bool pinned) async {
    if (chart.id == null) return;
    await _db.updatePinnedChart(chart.copyWith(isPinned: pinned));
    await _reloadFromDb();
    _scheduleAutoDriveBackup();
  }

  Future<void> _deletePinnedChart(PinnedCustomChart chart) async {
    if (chart.id == null) return;
    await _db.deletePinnedChart(chart.id!);
    await _reloadFromDb();
    _scheduleAutoDriveBackup();
  }

  Future<void> _syncLydollar() async {
    if (_syncingLydollar) return;
    if (mounted) setState(() => _syncingLydollar = true);
    try {
      await _lydollarService.syncRecent(
        githubRepo: _settings.githubRepo,
        pages: 5,
      );
      await _reloadFromDb();
    } catch (_) {
    } finally {
      if (mounted) setState(() => _syncingLydollar = false);
    }
  }

  Future<int> _loadOlderLydollar() async {
    final oldestId = await _db.getOldestLydollarMsgId();
    if (oldestId == null) {
      final res = await _lydollarService.syncRecent(
        githubRepo: _settings.githubRepo,
        pages: 5,
      );
      await _reloadFromDb();
      return res.ratesSaved;
    }
    final res = await _lydollarService.loadOlderHistory(
      beforeMsgId: oldestId,
      pages: 5,
    );
    await _reloadFromDb();
    return res.ratesSaved;
  }

  Future<void> _openBackupReports() async {
    final s = AppStrings(isArabic: _settings.isArabic);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Directionality(
          textDirection: _settings.isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              title: Text(
                s.backupCloudTooltip,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
            body: BackupReportsScreen(
              strings: s,
              settings: _settings,
              driveService: _driveService,
              googleUser: _googleUser,
              lastBackupUtc: _lastBackupUtc,
              transactions: _transactions,
              totalSnapshots: _totalCount,
              liveSellPrice: _latest?.sellBestPrice ?? 0.0,
              onSettingsChanged: _applySettings,
              onGoogleUserChanged: (acc) {
                setState(() => _googleUser = acc);
                if (acc != null) _scheduleAutoDriveBackup();
              },
              onBackupTimestampChanged: (ts) {
                setState(() => _lastBackupUtc = ts);
              },
              onDataReloadRequired: _reloadFromDb,
              onSyncFullCloudArchive: () => _syncAll(
                includeCloudHistory: true,
                forceFullCloudResync: true,
              ),
            ),
          ),
        ),
      ),
    );
    await _reloadFromDb();
  }

  void _scheduleAutoDriveBackup() {
    if (_googleUser == null || !_settings.autoBackupToDrive) return;
    _driveBackupDebounce?.cancel();
    _driveBackupDebounce = Timer(const Duration(seconds: 5), () async {
      try {
        final ts = await _driveService.backupNow(_settings);
        if (mounted) {
          setState(() => _lastBackupUtc = ts.toIso8601String());
        }
      } catch (e) {
        debugPrint('Silent Google Drive backup failed: $e');
      }
    });
  }

  Future<void> _syncAll({
    bool includeCloudHistory = true,
    bool forceFullCloudResync = false,
  }) async {
    if (_isRefreshing) return;
    _retryTimer?.cancel();

    if (mounted) {
      setState(() {
        _isRefreshing = true;
        _errorBanner = null;
      });
    }

    var cloudMerged = 0;
    String? liveError;

    final cloudFuture = includeCloudHistory
        ? () {
            _lastCloudHistorySyncUtc = DateTime.now().toUtc();
            return _cloudService
                .fetchCloudHistory(
                  githubRepo: _settings.githubRepo,
                  forceFullResync: forceFullCloudResync,
                )
                .catchError((_) => const <PriceSnapshot>[]);
          }()
        : Future.value(const <PriceSnapshot>[]);

    final liveFuture = _p2pService
        .fetchSnapshot(filterOutliers: _settings.filterOutliers)
        .then<PriceSnapshot?>((snap) => snap)
        .catchError((Object err) {
      liveError = err.toString().replaceFirst('BinanceP2PException: ', '');
      return null;
    });

    final cloudSnapshots = await cloudFuture;
    if (cloudSnapshots.isNotEmpty) {
      cloudMerged = await _db.mergeSnapshots(cloudSnapshots);
      await _reloadFromDb();
    }

    final liveSnapshot = await liveFuture;
    if (liveSnapshot != null) {
      await _db.upsertLiveSnapshot(liveSnapshot);
      await evaluateAndNotifyAlerts(
        latest: liveSnapshot,
        settings: _settings,
      );
      _consecutiveFailures = 0;
      await _reloadFromDb();
    } else if (liveError != null) {
      _consecutiveFailures++;
      if (_consecutiveFailures <= 3) {
        final retrySeconds = 10 * _consecutiveFailures;
        _retryTimer = Timer(Duration(seconds: retrySeconds), () {
          if (mounted) {
            unawaited(_syncAll(includeCloudHistory: true));
          }
        });
      }
    }

    if (mounted) {
      setState(() {
        _isRefreshing = false;
        _secondsRemaining = _settings.refreshSeconds;
        _errorBanner = liveSnapshot == null ? liveError : null;
      });

      if (cloudMerged > 1) {
        final s = AppStrings(isArabic: _settings.isArabic);
        _showSnack(s.cloudSyncedNote(cloudMerged));
      }
    }
  }

  /// Resolves Libya summaries honoring the user's Global Default Price Source
  /// setting across Home, Calculator, Analysis, Planner, and Reports (with
  /// graceful fallback for assets not quoted by the chosen source).
  List<LydollarAssetSummary> get _effectiveLibyaSummaries {
    final pref = _settings.defaultPriceSource;
    if (pref == 'auto' || pref.isEmpty || _lydollarBySource.isEmpty) {
      return _lydollarSummaries;
    }
    final preferredByKey = <String, LydollarAssetSummary>{};
    for (final s in _lydollarBySource) {
      if (s.latestSource == pref) {
        preferredByKey[s.assetKey] = s;
      }
    }
    if (preferredByKey.isEmpty) return _lydollarSummaries;
    final merged = <LydollarAssetSummary>[];
    final seen = <String>{};
    for (final item in _lydollarSummaries) {
      merged.add(preferredByKey[item.assetKey] ?? item);
      seen.add(item.assetKey);
    }
    for (final entry in preferredByKey.entries) {
      if (!seen.contains(entry.key)) merged.add(entry.value);
    }
    return merged;
  }

  Future<void> _applySettings(AppSettings next) async {
    final refreshChanged = next.refreshSeconds != _settings.refreshSeconds ||
        next.intervalMinutes != _settings.intervalMinutes;
    final keepChanged = next.keepScreenOn != _settings.keepScreenOn;
    final visualChanged = next.themeId != _settings.themeId ||
        next.defaultPriceSource != _settings.defaultPriceSource;
    AppTimezone.setActive(next.timezoneId);
    AppTheme.apply(next.themeId);
    setState(() {
      _settings = next;
      if (visualChanged) {
        _dbDataVersion += 1;
      }
      if (refreshChanged) {
        _secondsRemaining = next.refreshSeconds;
      }
    });
    widget.onSettingsChanged(next);
    await next.save();

    if (refreshChanged) {
      _startCountdownTicker();
      unawaited(BackgroundService.schedulePeriodicFetch(next.intervalMinutes));
    }
    if (keepChanged) {
      unawaited(LiveMonitorBridge.setKeepScreenOn(next.keepScreenOn));
    }
  }

  Future<void> _exportCsv() async {
    final s = AppStrings(isArabic: _settings.isArabic);
    try {
      final count = await MarketDataService.exportMarketCsvAndShare(
        subject: 'Binance P2P USDT/LYD Market Data',
      );
      if (count == 0 && mounted) {
        _showSnack(s.noDataToExport);
      }
    } catch (e) {
      if (mounted) _showSnack('$e');
    }
  }

  Future<void> _checkForUpdates({required bool silent}) async {
    final s = AppStrings(isArabic: _settings.isArabic);
    try {
      final info = await _updateService.checkForUpdates(
        githubRepo: _settings.githubRepo,
      );
      if (!mounted) return;

      if (info.hasUpdate) {
        setState(() => _pendingUpdate = info);
        if (!silent) {
          await _showUpdateDialog(info);
        }
      } else if (!silent) {
        _showSnack(s.upToDate);
      }
    } catch (_) {
      if (!silent && mounted) {
        _showSnack(s.updateCheckFailed);
      }
    }
  }

  Future<void> _showUpdateDialog(UpdateInfo info) async {
    final s = AppStrings(isArabic: _settings.isArabic);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.border),
        ),
        title: Row(
          children: [
            Icon(Icons.system_update_rounded, color: AppColors.binanceGold),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.updateAvailable(info.latestVersion),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'v${info.currentVersion} → v${info.latestVersion}',
              style: TextStyle(
                color: AppColors.binanceGold,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (info.releaseNotes.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  child: Text(
                    info.releaseNotes.trim(),
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.later),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.binanceGold,
              foregroundColor: AppColors.background,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await _updateService.launchUpdateDownload(info);
            },
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(s.downloadUpdate),
          ),
        ],
      ),
    );
  }

  Future<void> _openSettings() async {
    final s = AppStrings(isArabic: _settings.isArabic);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: _settings.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: SettingsSheet(
          settings: _settings,
          totalCount: _totalCount,
          appVersion: _appVersion,
          onSettingsChanged: _applySettings,
          onCheckUpdates: () => _checkForUpdates(silent: false),
          onClearData: () async {
            await _db.clearAll();
            await _reloadFromDb();
            if (mounted) {
              _showSnack(s.dataCleared);
            }
          },
        ),
      ),
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openTimezonePicker() async {
    final s = AppStrings(isArabic: _settings.isArabic);
    final picked = await showTimezonePickerSheet(
      context,
      strings: s,
      currentId: _settings.timezoneId,
    );
    if (picked != null && picked != _settings.timezoneId) {
      await _applySettings(_settings.copyWith(timezoneId: picked));
    }
  }

  void _toggleShowWalletAvgBuy() {
    unawaited(
      _applySettings(
        _settings.copyWith(
          showWalletAvgBuyLine: !_settings.showWalletAvgBuyLine,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(isArabic: _settings.isArabic);
    final walletAvgBuy = WalletCalculator.calculate(
      _transactions,
      _latest?.sellBestPrice ?? 0.0,
    ).avgCostLyd;
    final walletAvgBuyOpt = walletAvgBuy > 0 ? walletAvgBuy : null;

    final marketBody = RefreshIndicator(
      color: AppColors.binanceGold,
      backgroundColor: AppColors.surfaceElevated,
      onRefresh: () => Future.wait([
        _syncAll(includeCloudHistory: true),
        _syncLydollarQuick(),
      ]),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          if (_isRefreshing && _latest == null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.binanceGold,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.syncingCloudBanner,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_pendingUpdate != null) ...[
            _UpdateBanner(
              strings: s,
              info: _pendingUpdate!,
              onTap: () => _showUpdateDialog(_pendingUpdate!),
            ),
            const SizedBox(height: 12),
          ],
          if (_errorBanner != null) ...[
            _ErrorBanner(
              message: _errorBanner!,
              onRetry: () => _syncAll(includeCloudHistory: true),
            ),
            const SizedBox(height: 12),
          ],
          SummaryCards(
            strings: s,
            latest: _latest,
            isRefreshing: _isRefreshing,
            intervalMinutes: _settings.intervalMinutes,
            secondsUntilNextSync: _secondsRemaining,
            onRefresh: () => _syncAll(includeCloudHistory: true),
          ),
          const SizedBox(height: 12),
          CustomCompareCard(
            strings: s,
            latestP2p: _latest,
            libyaSummaries: _effectiveLibyaSummaries,
            bySourceSummaries: _lydollarBySource,
            pinnedKeys: _settings.pinnedCompareKeys,
            onKeysChanged: (nextKeys) {
              unawaited(
                _applySettings(_settings.copyWith(pinnedCompareKeys: nextKeys)),
              );
            },
          ),
          const SizedBox(height: 12),
          CustomCompareChartCard(
            strings: s,
            latestP2p: _latest,
            libyaSummaries: _effectiveLibyaSummaries,
            bySourceSummaries: _lydollarBySource,
            selectedKeys: _settings.compareChartKeys,
            dataVersion: _dbDataVersion,
            walletAvgBuyPrice: walletAvgBuyOpt,
            showWalletAvgBuy: _settings.showWalletAvgBuyLine,
            onToggleWalletAvgBuy: _toggleShowWalletAvgBuy,
            tzOffsetSeconds: AppTimezone.activeOffsetSeconds,
            tzLabel: AppTimezone.utcOffsetLabel(),
            onOpenTimezonePicker: () => unawaited(_openTimezonePicker()),
            onKeysChanged: (nextKeys) {
              unawaited(
                _applySettings(_settings.copyWith(compareChartKeys: nextKeys)),
              );
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                Icons.push_pin_rounded,
                size: 16,
                color: AppColors.binanceGold,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.pinnedCustomChartsTitle,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.binanceGoldSoft,
                  foregroundColor: AppColors.binanceGold,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  side: BorderSide(
                    color: AppColors.binanceGold.withValues(alpha: 0.55),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => unawaited(_openCustomChartBuilder()),
                icon: const Icon(Icons.add_chart_rounded, size: 15),
                label: Text(
                  s.createCustomChartBtn,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          for (final chart in _pinnedCharts.where((c) => c.isPinned)) ...[
            const SizedBox(height: 10),
            CustomCompareChartCard(
              key: ValueKey('pinned_chart_${chart.id}'),
              strings: s,
              latestP2p: _latest,
              libyaSummaries: _lydollarSummaries,
              bySourceSummaries: _lydollarBySource,
              selectedKeys: chart.seriesKeys,
              title: chart.title,
              customChartKey: chart.drawingChartKey,
              initialTimeframe: chart.timeframe,
              initialPercentMode: chart.percentMode,
              initialOverlapOnly: chart.overlapOnly,
              dataVersion: _dbDataVersion,
              walletAvgBuyPrice: walletAvgBuyOpt,
              showWalletAvgBuy: _settings.showWalletAvgBuyLine,
              onToggleWalletAvgBuy: _toggleShowWalletAvgBuy,
              tzOffsetSeconds: AppTimezone.activeOffsetSeconds,
              tzLabel: AppTimezone.utcOffsetLabel(),
              onOpenTimezonePicker: () => unawaited(_openTimezonePicker()),
              onKeysChanged: (nextKeys) {
                unawaited(
                  _db
                      .updatePinnedChart(chart.copyWith(seriesKeys: nextKeys))
                      .then((_) {
                    _reloadFromDb();
                    _scheduleAutoDriveBackup();
                  }),
                );
              },
              onEditChart: () =>
                  unawaited(_openCustomChartBuilder(existing: chart)),
              onUnpinChart: () => unawaited(_togglePinChart(chart, false)),
              onDeleteChart: () => unawaited(_deletePinnedChart(chart)),
            ),
          ],
          if (_pinnedCharts.any((c) => !c.isPinned)) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final chart in _pinnedCharts.where((c) => !c.isPinned))
                  ActionChip(
                    avatar: Icon(
                      Icons.push_pin_outlined,
                      size: 14,
                      color: AppColors.binanceGold,
                    ),
                    label: Text(
                      chart.title,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: () => unawaited(_togglePinChart(chart, true)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          _ChartModeSwitcher(
            strings: s,
            mode: _settings.chartViewMode,
            onChanged: (nextMode) {
              _applySettings(_settings.copyWith(chartViewMode: nextMode));
            },
          ),
          const SizedBox(height: 14),
          if (_settings.chartViewMode == ChartViewMode.tradingView)
            TradingViewChartCard(
              strings: s,
              snapshots: _tvHistory,
              timeframe: _tvTimeframe,
              metricMode: _tvMetric,
              walletAvgBuyPrice: walletAvgBuyOpt,
              showWalletAvgBuy: _settings.showWalletAvgBuyLine,
              onToggleWalletAvgBuy: _toggleShowWalletAvgBuy,
              tzOffsetSeconds: AppTimezone.activeOffsetSeconds,
              tzLabel: AppTimezone.utcOffsetLabel(),
              onOpenTimezonePicker: () => unawaited(_openTimezonePicker()),
              onTimeframeChanged: (tf) async {
                setState(() => _tvTimeframe = tf);
                final rows = await _db.getSnapshots(
                  timeframe: tf,
                  maxPoints: null,
                );
                if (mounted) setState(() => _tvHistory = rows);
              },
              onMetricModeChanged: (m) => setState(() => _tvMetric = m),
              onOpenFullscreen: (side, style, showEma, showSpread, interval) {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TradingViewFullscreenScreen(
                      strings: s,
                      initialSnapshots: _tvHistory,
                      initialTimeframe: _tvTimeframe,
                      initialMetricMode: _tvMetric,
                      initialSide: side,
                      initialStyle: style,
                      initialShowEma: showEma,
                      initialShowSpread: showSpread,
                      initialInterval: interval,
                      walletAvgBuyPrice: walletAvgBuyOpt,
                      initialShowWalletAvgBuy: _settings.showWalletAvgBuyLine,
                      tzOffsetSeconds: AppTimezone.activeOffsetSeconds,
                      tzLabel: AppTimezone.utcOffsetLabel(),
                      onOpenTimezonePicker: _openTimezonePicker,
                      onShowWalletAvgBuyChanged: (v) {
                        unawaited(
                          _applySettings(
                            _settings.copyWith(showWalletAvgBuyLine: v),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            )
          else ...[
            PriceChartCard(
              strings: s,
              title: s.buyChartTitle,
              subtitle: s.buyChartSubtitle,
              accentColor: AppColors.buyGreen,
              snapshots: _buyHistory,
              isBuyChart: true,
              timeframe: _buyTimeframe,
              metricMode: _buyMetric,
              walletAvgBuyPrice: walletAvgBuyOpt,
              showWalletAvgBuy: _settings.showWalletAvgBuyLine,
              onToggleWalletAvgBuy: _toggleShowWalletAvgBuy,
              onTimeframeChanged: (tf) async {
                setState(() => _buyTimeframe = tf);
                final rows = await _db.getSnapshots(timeframe: tf);
                if (mounted) setState(() => _buyHistory = rows);
              },
              onMetricModeChanged: (m) => setState(() => _buyMetric = m),
            ),
            const SizedBox(height: 16),
            PriceChartCard(
              strings: s,
              title: s.sellChartTitle,
              subtitle: s.sellChartSubtitle,
              accentColor: AppColors.sellRed,
              snapshots: _sellHistory,
              isBuyChart: false,
              timeframe: _sellTimeframe,
              metricMode: _sellMetric,
              walletAvgBuyPrice: walletAvgBuyOpt,
              showWalletAvgBuy: _settings.showWalletAvgBuyLine,
              onToggleWalletAvgBuy: _toggleShowWalletAvgBuy,
              onTimeframeChanged: (tf) async {
                setState(() => _sellTimeframe = tf);
                final rows = await _db.getSnapshots(timeframe: tf);
                if (mounted) setState(() => _sellHistory = rows);
              },
              onMetricModeChanged: (m) => setState(() => _sellMetric = m),
            ),
          ],
          const SizedBox(height: 16),
          HistoryTable(
            strings: s,
            recent: _recent,
            totalCount: _totalCount,
            onExportCsv: _exportCsv,
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                'assets/icon/app_icon.png',
                width: 34,
                height: 34,
                errorBuilder: (_, _, _) => Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.binanceGoldSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.currency_exchange_rounded,
                    color: AppColors.binanceGold,
                    size: 20,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.appTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: _isRefreshing
                              ? AppColors.binanceGold
                              : AppColors.buyGreen,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${s.pairSubtitle} • ${s.liveBadge}',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: s.keepScreenOnLabel,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: () {
              final nextVal = !_settings.keepScreenOn;
              unawaited(_applySettings(_settings.copyWith(keepScreenOn: nextVal)));
              _showSnack(
                s.isArabic
                    ? (nextVal ? 'تم تفعيل: إبقاء الشاشة مفتوحة' : 'تم إيقاف: إبقاء الشاشة مفتوحة')
                    : (nextVal ? 'Keep screen on: ON' : 'Keep screen on: OFF'),
              );
            },
            icon: Icon(
              _settings.keepScreenOn
                  ? Icons.wb_sunny_rounded
                  : Icons.wb_sunny_outlined,
              size: 20,
              color: _settings.keepScreenOn
                  ? AppColors.binanceGold
                  : AppColors.textMuted,
            ),
          ),
          IconButton(
            tooltip: s.backupCloudTooltip,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: _openBackupReports,
            icon: Icon(
              _googleUser != null
                  ? Icons.cloud_done_rounded
                  : Icons.cloud_sync_rounded,
              size: 20,
              color: _googleUser != null
                  ? AppColors.buyGreen
                  : AppColors.textPrimary,
            ),
          ),
          IconButton(
            tooltip: s.alertsTitle,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AlertsScreen(
                    settings: _settings,
                    latestSnapshot: _latest,
                    onSettingsChanged: _applySettings,
                    onRulesChanged: () async {
                      await _reloadFromDb();
                      _scheduleAutoDriveBackup();
                    },
                  ),
                ),
              );
              await _reloadFromDb();
            },
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  _activeAlertsCount > 0
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_outlined,
                  size: 20,
                  color: _activeAlertsCount > 0
                      ? AppColors.binanceGold
                      : AppColors.textPrimary,
                ),
                if (_activeAlertsCount > 0)
                  Positioned(
                    right: -5,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4.5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.sellRed,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _activeAlertsCount > 9 ? '9+' : '$_activeAlertsCount',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: s.language,
            onPressed: () {
              _applySettings(
                _settings.copyWith(languageCode: _settings.isArabic ? 'en' : 'ar'),
              );
            },
            icon: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                _settings.isArabic ? 'EN' : 'ع',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.binanceGold,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: s.settings,
            onPressed: _openSettings,
            icon: Icon(Icons.tune_rounded, color: AppColors.textPrimary),
          ),
        ],
      ),
      body: !_initialLoaded
          ? Center(
              child: CircularProgressIndicator(color: AppColors.binanceGold),
            )
          : IndexedStack(
              index: _selectedTab,
              children: [
                marketBody,
                P2PDepthScreen(
                  strings: s,
                  githubRepo: _settings.githubRepo,
                ),
                LibyaPricesScreen(
                  strings: s,
                  summaries: _lydollarSummaries,
                  bySourceSummaries: _lydollarBySource,
                  defaultSource: _settings.defaultPriceSource,
                  isSyncing: _syncingLydollar,
                  onRefresh: _syncLydollar,
                  onLoadOlder: _loadOlderLydollar,
                  latestP2pSnapshot: _latest,
                  onCreateCustomChart: (key) => unawaited(
                    _openCustomChartBuilder(initialKeys: [key]),
                  ),
                ),
                CalculatorScreen(
                  strings: s,
                  settings: _settings,
                  latestP2p: _latest,
                  libyaSummaries: _effectiveLibyaSummaries,
                  onSettingsChanged: (next) => unawaited(_applySettings(next)),
                  onWalletUpdated: () async {
                    await _reloadFromDb();
                    _scheduleAutoDriveBackup();
                  },
                ),
                AnalysisScreen(
                  strings: s,
                  summaries: _effectiveLibyaSummaries,
                  news: _lydollarNews,
                  liveUsdtBuy: _latest?.buyBestPrice ?? 0.0,
                  liveUsdtSell: _latest?.sellBestPrice ?? 0.0,
                  onRefresh: () async {
                    await Future.wait([
                      _syncAll(includeCloudHistory: true),
                      _syncLydollar(),
                    ]);
                  },
                ),
                WalletScreen(
                  strings: s,
                  transactions: _transactions,
                  liveSellPrice: _latest?.sellBestPrice ?? 0.0,
                  liveBuyPrice: _latest?.buyBestPrice ?? 0.0,
                  pendingImportPaths: _pendingSharedReceiptPaths,
                  onPendingImportsHandled: () {
                    if (mounted && _pendingSharedReceiptPaths.isNotEmpty) {
                      setState(() => _pendingSharedReceiptPaths = const []);
                    }
                  },
                  onTransactionsChanged: () async {
                    await _reloadFromDb();
                    _scheduleAutoDriveBackup();
                  },
                ),
                PlannerScreen(
                  strings: s,
                  transactions: _transactions,
                  latestSnapshot: _latest,
                  libyaSummaries: _effectiveLibyaSummaries,
                  onAlertsOrPlansChanged: () async {
                    await _reloadFromDb();
                    _scheduleAutoDriveBackup();
                  },
                ),
              ],
            ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border, width: 0.7)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 62,
            child: Row(
              children: [
                for (final item in [
                  (0, Icons.candlestick_chart_outlined, Icons.candlestick_chart_rounded, s.tabP2P),
                  (1, Icons.waterfall_chart_outlined, Icons.waterfall_chart_rounded, s.tabP2PDepth),
                  (2, Icons.currency_exchange_outlined, Icons.currency_exchange_rounded, s.tabPrices),
                  (3, Icons.calculate_outlined, Icons.calculate_rounded, s.tabCalculator),
                  (4, Icons.insights_outlined, Icons.insights_rounded, s.tabAnalysis),
                  (5, Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded, s.tabWallet),
                  (6, Icons.auto_graph_outlined, Icons.auto_graph_rounded, s.tabPlanner),
                ])
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        setState(() => _selectedTab = item.$1);
                        if (item.$1 == 2 || item.$1 == 3 || item.$1 == 4) {
                          unawaited(_syncLydollarQuick());
                        }
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _selectedTab == item.$1
                                  ? AppColors.binanceGoldSoft
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              _selectedTab == item.$1 ? item.$3 : item.$2,
                              size: 20,
                              color: _selectedTab == item.$1
                                  ? AppColors.binanceGold
                                  : AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.$4,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: _selectedTab == item.$1
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: _selectedTab == item.$1
                                  ? AppColors.binanceGold
                                  : AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChartModeSwitcher extends StatelessWidget {
  const _ChartModeSwitcher({
    required this.strings,
    required this.mode,
    required this.onChanged,
  });

  final AppStrings strings;
  final ChartViewMode mode;
  final ValueChanged<ChartViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final isTv = mode == ChartViewMode.tradingView;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeTab(
              label: strings.chartModeClassic,
              icon: Icons.show_chart_rounded,
              selected: !isTv,
              onTap: () => onChanged(ChartViewMode.classic),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _ModeTab(
              label: strings.chartModeTradingView,
              icon: Icons.candlestick_chart_rounded,
              selected: isTv,
              accentGold: true,
              onTap: () => onChanged(ChartViewMode.tradingView),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.accentGold = false,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final bool accentGold;

  @override
  Widget build(BuildContext context) {
    final activeBg =
        accentGold ? AppColors.binanceGold : AppColors.surfaceElevated;
    final activeFg =
        accentGold ? AppColors.background : AppColors.textPrimary;

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border:
              selected && !accentGold ? Border.all(color: AppColors.border) : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? activeFg : AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? activeFg : AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpdateBanner extends StatelessWidget {
  const _UpdateBanner({
    required this.strings,
    required this.info,
    required this.onTap,
  });

  final AppStrings strings;
  final UpdateInfo info;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.binanceGoldSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.binanceGold.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            Icon(Icons.new_releases_rounded, color: AppColors.binanceGold),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                strings.updateAvailable(info.latestVersion),
                style: TextStyle(
                  color: AppColors.binanceGold,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: AppColors.binanceGold,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.sellRedSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.sellRed.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.wifi_off_rounded, color: AppColors.sellRed, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppColors.textPrimary, fontSize: 12),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onRetry,
            icon: Icon(Icons.refresh_rounded, color: AppColors.sellRed, size: 18),
          ),
        ],
      ),
    );
  }
}
