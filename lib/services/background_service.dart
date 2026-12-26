import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../models/app_settings.dart';
import '../models/price_snapshot.dart';
import 'alert_engine.dart';
import 'binance_p2p_service.dart';
import 'cloud_history_service.dart';
import 'database_service.dart';
import 'lydollar_service.dart';
import 'notification_service.dart';
import 'wallet_calculator.dart';

const String kPeriodicFetchTask = 'ly.p2p.usdt_lyd_tracker.periodic_fetch';
const String kPeriodicFetchUniqueName = 'usdt_lyd_p2p_periodic_sync';

/// Evaluates all enabled alert rules against [latest], recent 24h snapshots,
/// and the user's current wallet summary. Persists updated rules & events, and
/// shows Android notifications for non-silenced triggers.
Future<int> evaluateAndNotifyAlerts({
  required PriceSnapshot latest,
  required AppSettings settings,
}) async {
  try {
    final db = DatabaseService.instance;
    final rules = await db.getAlertRules();
    if (rules.every((r) => !r.isEnabled)) return 0;

    final recentHistory = await db.getSnapshots(
      timeframe: TimeframeFilter.h24,
      maxPoints: null,
    );
    final txs = await db.getTransactions();
    final walletSummary = WalletCalculator.calculate(txs, latest.sellBestPrice);
    final libyaSummaries = await db.getAllLydollarAssetSummaries();
    final libyaRates = <String, double>{
      for (final s in libyaSummaries)
        if (s.assetKey == 'usd_cash' ||
            s.assetKey == 'usd_check' ||
            s.assetKey == 'check_premium')
          s.assetKey: s.latestPrice,
    };

    final matches = AlertEngine.evaluate(
      rules: rules,
      latest: latest,
      recentHistory: recentHistory,
      walletSummary: walletSummary,
      settings: settings,
      isArabic: settings.isArabic,
      libyaRates: libyaRates,
    );

    if (matches.isEmpty) return 0;

    await NotificationService.instance.initialize();
    for (final m in matches) {
      await db.updateAlertRule(m.updatedRule);
      await db.insertAlertEvent(m.event);
      if (m.shouldNotify) {
        final notifId =
            (m.updatedRule.id ?? DateTime.now().millisecondsSinceEpoch) % 100000;
        await NotificationService.instance.showAlertNotification(
          id: notifId,
          title: m.event.title,
          body: m.event.body,
        );
      }
    }
    return matches.length;
  } catch (e) {
    debugPrint('Alert evaluation error: $e');
    return 0;
  }
}

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      DartPluginRegistrant.ensureInitialized();

      final settings = await AppSettings.load();
      await NotificationService.instance.initialize();

      final p2pService = BinanceP2PService();
      final cloudService = CloudHistoryService();
      final lydollarService = LydollarService();
      try {
        try {
          await lydollarService.syncLatestPageOnly();
        } catch (e) {
          debugPrint('Background @lydollar sync warning: $e');
        }
        try {
          final cloudSnapshots = await cloudService.fetchCloudHistory(
            githubRepo: settings.githubRepo,
          );
          if (cloudSnapshots.isNotEmpty) {
            await DatabaseService.instance.mergeSnapshots(cloudSnapshots);
          }
        } catch (e) {
          debugPrint('Background cloud history sync warning: $e');
        }

        final snapshot = await p2pService.fetchSnapshot(
          filterOutliers: settings.filterOutliers,
          maxRetries: 2,
        );
        await DatabaseService.instance.upsertLiveSnapshot(snapshot);
        await evaluateAndNotifyAlerts(latest: snapshot, settings: settings);
      } finally {
        p2pService.dispose();
        cloudService.dispose();
        lydollarService.dispose();
      }
      return true;
    } catch (e) {
      debugPrint('Background P2P sync failed: $e');
      return false;
    }
  });
}

class BackgroundService {
  BackgroundService._();

  static Future<void> initialize() async {
    await Workmanager().initialize(callbackDispatcher);
  }

  /// Android WorkManager enforces a 15-minute minimum for periodic tasks.
  /// While the app is open, DashboardScreen runs an exact Timer for shorter
  /// intervals (default 5 minutes), and the optional LiveMonitorService runs
  /// a 60-second foreground monitor when enabled by the user.
  static Future<void> schedulePeriodicFetch(int requestedMinutes) async {
    final effectiveMinutes = requestedMinutes < 15 ? 15 : requestedMinutes;
    await Workmanager().registerPeriodicTask(
      kPeriodicFetchUniqueName,
      kPeriodicFetchTask,
      frequency: Duration(minutes: effectiveMinutes),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      constraints: Constraints(networkType: NetworkType.connected),
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 5),
    );
  }
}
