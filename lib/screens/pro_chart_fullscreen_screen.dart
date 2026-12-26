import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

class ProChartFullscreenScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: strings.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
        body: SafeArea(child: child),
      ),
    );
  }
}
