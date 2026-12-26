import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/app_settings.dart';
import 'screens/dashboard_screen.dart';
import 'services/background_service.dart';
import 'theme/app_theme.dart';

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

  try {
    await BackgroundService.initialize();
    await BackgroundService.schedulePeriodicFetch(settings.intervalMinutes);
  } catch (e) {
    debugPrint('WorkManager init warning: $e');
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
