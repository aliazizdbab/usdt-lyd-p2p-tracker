import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

class ProChartFullscreenScreen extends StatefulWidget {
  const ProChartFullscreenScreen({
    super.key,
    required this.strings,
    required this.title,
    required this.child,
  });

  final AppStrings strings;
  final String title;
  final Widget child;

  @override
  State<ProChartFullscreenScreen> createState() =>
      _ProChartFullscreenScreenState();
}

class _ProChartFullscreenScreenState extends State<ProChartFullscreenScreen> {
  bool _isLandscape = false;

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  Future<void> _toggleOrientation() async {
    final next = !_isLandscape;
    setState(() => _isLandscape = next);
    await SystemChrome.setPreferredOrientations(
      next
          ? const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : const [DeviceOrientation.portraitUp],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection:
          widget.strings.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          toolbarHeight: _isLandscape ? 42 : 48,
          title: Text(
            widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: widget.strings.rotateScreen,
              onPressed: _toggleOrientation,
              icon: Icon(
                _isLandscape
                    ? Icons.screen_lock_portrait_rounded
                    : Icons.screen_rotation_rounded,
                size: 20,
                color: AppColors.binanceGold,
              ),
            ),
          ],
        ),
        body: SafeArea(child: widget.child),
      ),
    );
  }
}
