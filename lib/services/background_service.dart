import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../models/app_settings.dart';
import 'binance_p2p_service.dart';
import 'cloud_history_service.dart';
import 'database_service.dart';

const String kPeriodicFetchTask = 'ly.p2p.usdt_lyd_tracker.periodic_fetch';
const String kPeriodicFetchUniqueName = 'usdt_lyd_p2p_periodic_sync';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      DartPluginRegistrant.ensureInitialized();

      final settings = await AppSettings.load();
      final p2pService = BinanceP2PService();
      final cloudService = CloudHistoryService();
      try {
        // 1. Sync 24/7 cloud history first so missed intervals are backfilled.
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

        // 2. Capture fresh live Binance P2P snapshot directly.
        final snapshot = await p2pService.fetchSnapshot(
          filterOutliers: settings.filterOutliers,
          maxRetries: 2,
        );
        await DatabaseService.instance.upsertLiveSnapshot(snapshot);
      } finally {
        p2pService.dispose();
        cloudService.dispose();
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
  /// intervals (default 5 minutes) and also syncs with the 24/7 GitHub cloud
  /// history collector.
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
