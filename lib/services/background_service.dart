import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import '../models/app_settings.dart';
import 'binance_p2p_service.dart';
import 'database_service.dart';

const String kPeriodicFetchTask = 'ly.p2p.usdt_lyd_tracker.periodic_fetch';
const String kPeriodicFetchUniqueName = 'usdt_lyd_p2p_periodic_sync';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      final settings = await AppSettings.load();
      final service = BinanceP2PService();
      try {
        final snapshot = await service.fetchSnapshot(
          filterOutliers: settings.filterOutliers,
          maxRetries: 2,
        );
        await DatabaseService.instance.insertSnapshot(snapshot);
      } finally {
        service.dispose();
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
  /// intervals such as 1, 2, 5, or 10 minutes.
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
