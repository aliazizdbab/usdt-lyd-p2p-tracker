import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/app_settings.dart';
import 'screens/dashboard_screen.dart';
import 'services/background_service.dart';
import 'services/binance_p2p_service.dart';
import 'services/database_service.dart';
import 'services/live_monitor_bridge.dart';
import 'services/lydollar_service.dart';
import 'services/notification_service.dart';
import 'services/timezone_service.dart';
import 'theme/app_theme.dart';

/// Headless Dart entrypoint invoked by Android's `LiveMonitorService` when
/// the user enables Fast 1-Minute Live Monitoring.
@pragma('vm:entry-point')
Future<void> liveMonitorMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await NotificationService.instance.initialize();
  var isRunning = false;

  Future<void> runTick() async {
    if (isRunning) return;
    isRunning = true;
    final p2p = BinanceP2PService();
    final lydollar = LydollarService();
    try {
      final settings = await AppSettings.load();
  AppTimezone.setActive(settings.timezoneId);
      try {
        await lydollar.syncLatestPageOnly();
      } catch (e) {
        debugPrint('LiveMonitor @lydollar warning: $e');
      }
      final snap = await p2p.fetchSnapshot(
        filterOutliers: settings.filterOutliers,
        maxRetries: 2,
      );
      await DatabaseService.instance.upsertLiveSnapshot(snap);
      await evaluateAndNotifyAlerts(latest: snap, settings: settings);

      final lyTime = snap.timestampLibya.length >= 16
          ? snap.timestampLibya.substring(11, 16)
          : snap.timestampLibya;
      final title = settings.isArabic
          ? 'USDT/LYD مباشر ($lyTime)'
          : 'USDT/LYD Live ($lyTime)';
      final body = settings.isArabic
          ? 'شراء: ${snap.buyBestPrice.toStringAsFixed(2)} د.ل  |  بيع: ${snap.sellBestPrice.toStringAsFixed(2)} د.ل  |  الفرق: ${snap.spread.toStringAsFixed(2)}'
          : 'Buy: ${snap.buyBestPrice.toStringAsFixed(2)}  |  Sell: ${snap.sellBestPrice.toStringAsFixed(2)}  |  Spread: ${snap.spread.toStringAsFixed(2)}';
      await LiveMonitorBridge.updateNotification(title: title, body: body);
    } catch (e) {
      debugPrint('LiveMonitor tick error: $e');
    } finally {
      p2p.dispose();
      lydollar.dispose();
      isRunning = false;
    }
  }

  await runTick();
  Timer.periodic(const Duration(seconds: 30), (_) => unawaited(runTick()));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  final settings = await AppSettings.load();
  AppTimezone.setActive(settings.timezoneId);

  await NotificationService.instance.initialize();

  try {
    await BackgroundService.initialize();
    await BackgroundService.schedulePeriodicFetch(settings.intervalMinutes);
  } catch (e) {
    debugPrint('WorkManager init warning: $e');
  }

  if (settings.fastMonitorEnabled) {
    unawaited(LiveMonitorBridge.start());
  }

  runApp(UsdtLydApp(initialSettings: settings));
}

class UsdtLydApp extends StatefulWidget {
  const UsdtLydApp({super.key, required this.initialSettings});

  final AppSettings initialSettings;

  @override
  State<UsdtLydApp> createState() => _UsdtLydAppState();
}

class _UsdtLydAppState extends State<UsdtLydApp> {
  late AppSettings _settings;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Binance P2P Libya',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme(),
      darkTheme: AppTheme.darkTheme(),
      themeMode: ThemeMode.dark,
      builder: (context, child) {
        return Directionality(
          textDirection: _settings.isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: DashboardScreen(
        initialSettings: _settings,
        onSettingsChanged: (next) {
          if (mounted) {
            setState(() => _settings = next);
          }
        },
      ),
    );
  }
}
