import 'package:flutter/material.dart';

import '../models/chart_drawing.dart';
import '../theme/app_theme.dart';

/// Shared TradingView Studio vertical left drawing rail used across all charts
/// in fullscreen mode (`TradingViewChartCard`, `AssetDetailChartScreen`,
/// `CustomCompareChartCard`, and Pinned Custom Charts).
class TradingViewStudioLeftRail extends StatelessWidget {
  const TradingViewStudioLeftRail({
    super.key,
    required this.activeTool,
    required this.magnetEnabled,
    required this.hasDrawings,
    required this.onToolChanged,
    required this.onToggleMagnet,
    required this.onUndo,
    required this.onClear,
    this.onRotateToggle,
  });

  final DrawingTool activeTool;
  final bool magnetEnabled;
  final bool hasDrawings;
  final ValueChanged<DrawingTool> onToolChanged;
  final VoidCallback onToggleMagnet;
  final VoidCallback onUndo;
  final VoidCallback onClear;
  final VoidCallback? onRotateToggle;

  @override
  Widget build(BuildContext context) {
    const items = <(DrawingTool, IconData)>[
      (DrawingTool.none, Icons.pan_tool_alt_rounded),
      (DrawingTool.hline, Icons.horizontal_rule_rounded),
      (DrawingTool.trendline, Icons.show_chart_rounded),
      (DrawingTool.ruler, Icons.straighten_rounded),
      (DrawingTool.fibRet, Icons.stacked_line_chart_rounded),
      (DrawingTool.fibExt, Icons.trending_up_rounded),
      (DrawingTool.channel, Icons.view_stream_rounded),
      (DrawingTool.box, Icons.crop_square_rounded),
      (DrawingTool.note, Icons.sticky_note_2_outlined),
      (DrawingTool.eraser, Icons.cleaning_services_rounded),
    ];

    return Container(
      width: 38,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            for (final it in items)
              _StudioRailIcon(
                icon: it.$2,
                active: activeTool == it.$1,
                activeColor: it.$1 == DrawingTool.eraser
                    ? AppColors.sellRed
                    : const Color(0xFF2962FF),
                onTap: () => onToolChanged(it.$1),
              ),
            Divider(height: 10, color: AppColors.border),
            _StudioRailIcon(
              icon: Icons.adjust_rounded,
              active: magnetEnabled,
              activeColor: const Color(0xFF2962FF),
              onTap: onToggleMagnet,
            ),
            if (onRotateToggle != null)
              _StudioRailIcon(
                icon: Icons.screen_rotation_rounded,
                active: false,
                onTap: onRotateToggle!,
              ),
            if (hasDrawings) ...[
              _StudioRailIcon(
                icon: Icons.undo_rounded,
                active: false,
                onTap: onUndo,
              ),
              _StudioRailIcon(
                icon: Icons.delete_outline_rounded,
                active: false,
                activeColor: const Color(0xFFF23645),
                onTap: onClear,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StudioRailIcon extends StatelessWidget {
  const _StudioRailIcon({
    required this.icon,
    required this.active,
    required this.onTap,
    this.activeColor = const Color(0xFF2962FF),
  });

  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: active
                ? activeColor.withValues(alpha: 0.22)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(
            icon,
            size: 17,
            color: active ? activeColor : const Color(0xFF9598A1),
          ),
        ),
      ),
    );
  }
}
