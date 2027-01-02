import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/chart_drawing.dart';
import '../theme/app_theme.dart';

class ProChartIndicators {
  const ProChartIndicators({
    this.emaSma = false,
    this.boll = false,
    this.rsi = false,
    this.macd = false,
    this.autoSr = false,
  });

  final bool emaSma;
  final bool boll;
  final bool rsi;
  final bool macd;
  final bool autoSr;

  ProChartIndicators copyWith({
    bool? emaSma,
    bool? boll,
    bool? rsi,
    bool? macd,
    bool? autoSr,
  }) =>
      ProChartIndicators(
        emaSma: emaSma ?? this.emaSma,
        boll: boll ?? this.boll,
        rsi: rsi ?? this.rsi,
        macd: macd ?? this.macd,
        autoSr: autoSr ?? this.autoSr,
      );

  Map<String, bool> toJsMap() => {
        'emaSma': emaSma,
        'boll': boll,
        'rsi': rsi,
        'macd': macd,
        'autoSr': autoSr,
      };
}

class ProChartToolbar extends StatelessWidget {
  const ProChartToolbar({
    super.key,
    required this.strings,
    required this.activeTool,
    required this.indicators,
    required this.hasDrawings,
    required this.lastHlinePrice,
    required this.onToolChanged,
    required this.onIndicatorsChanged,
    required this.onUndo,
    required this.onClear,
    required this.onFit,
    this.onHlineToAlert,
    this.onFullscreen,
    this.showWalletAvgBuy = false,
    this.walletAvgBuyPrice,
    this.onToggleWalletAvgBuy,
    this.magnetEnabled = false,
    this.onToggleMagnet,
    this.compactFullscreen = false,
  });

  final AppStrings strings;
  final DrawingTool activeTool;
  final ProChartIndicators indicators;
  final bool hasDrawings;
  final double? lastHlinePrice;
  final ValueChanged<DrawingTool> onToolChanged;
  final ValueChanged<ProChartIndicators> onIndicatorsChanged;
  final VoidCallback onUndo;
  final VoidCallback onClear;
  final VoidCallback onFit;
  final ValueChanged<double>? onHlineToAlert;
  final VoidCallback? onFullscreen;
  final bool showWalletAvgBuy;
  final double? walletAvgBuyPrice;
  final VoidCallback? onToggleWalletAvgBuy;
  final bool magnetEnabled;
  final VoidCallback? onToggleMagnet;
  final bool compactFullscreen;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final isDrawMode = activeTool != DrawingTool.none;

    if (compactFullscreen) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (onToggleWalletAvgBuy != null) ...[
              _ToggleChip(
                label: walletAvgBuyPrice != null && walletAvgBuyPrice! > 0
                    ? '${s.walletAvgBuyShort} ${walletAvgBuyPrice!.toStringAsFixed(2)}'
                    : s.walletAvgBuyShort,
                active: showWalletAvgBuy,
                color: AppColors.buyGreen,
                onTap: onToggleWalletAvgBuy!,
              ),
              const SizedBox(width: 5),
            ],
            _ToggleChip(
              label: s.indEmaSma,
              active: indicators.emaSma,
              color: const Color(0xFF38BDF8),
              onTap: () => onIndicatorsChanged(
                indicators.copyWith(emaSma: !indicators.emaSma),
              ),
            ),
            const SizedBox(width: 5),
            _ToggleChip(
              label: s.indBollinger,
              active: indicators.boll,
              color: const Color(0xFF38BDF8),
              onTap: () => onIndicatorsChanged(
                indicators.copyWith(boll: !indicators.boll),
              ),
            ),
            const SizedBox(width: 5),
            _ToggleChip(
              label: s.indRsi,
              active: indicators.rsi,
              color: const Color(0xFFA855F7),
              onTap: () => onIndicatorsChanged(
                indicators.copyWith(rsi: !indicators.rsi),
              ),
            ),
            const SizedBox(width: 5),
            _ToggleChip(
              label: s.indMacd,
              active: indicators.macd,
              color: const Color(0xFFF59E0B),
              onTap: () => onIndicatorsChanged(
                indicators.copyWith(macd: !indicators.macd),
              ),
            ),
            const SizedBox(width: 5),
            _ToggleChip(
              label: s.indAutoSr,
              active: indicators.autoSr,
              color: AppColors.binanceGold,
              onTap: () => onIndicatorsChanged(
                indicators.copyWith(autoSr: !indicators.autoSr),
              ),
            ),
            const SizedBox(width: 6),
            _ToolMiniChip(
              label: 'Fit',
              icon: Icons.fit_screen_rounded,
              selected: false,
              onTap: onFit,
            ),
            if (lastHlinePrice != null && onHlineToAlert != null) ...[
              const SizedBox(width: 5),
              _ToolMiniChip(
                label: '${s.hlineToAlertBtn} (${lastHlinePrice!.toStringAsFixed(2)})',
                icon: Icons.notifications_active_outlined,
                selected: true,
                onTap: () => onHlineToAlert!(lastHlinePrice!),
              ),
            ],
          ],
        ),
      );
    }

    final tools = <(DrawingTool, String, IconData)>[
      (DrawingTool.hline, s.toolHline, Icons.horizontal_rule_rounded),
      (DrawingTool.trendline, s.toolTrendline, Icons.show_chart_rounded),
      (DrawingTool.ruler, s.toolRuler, Icons.straighten_rounded),
      (DrawingTool.fibRet, s.toolFibRet, Icons.stacked_line_chart_rounded),
      (DrawingTool.fibExt, s.toolFibExt, Icons.trending_up_rounded),
      (DrawingTool.channel, s.toolChannel, Icons.view_stream_rounded),
      (DrawingTool.box, s.toolBox, Icons.crop_square_rounded),
      (DrawingTool.note, s.toolNote, Icons.sticky_note_2_outlined),
      (DrawingTool.eraser, s.eraserToolLabel, Icons.cleaning_services_rounded),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Mode row + Fit + Fullscreen
        Row(
          children: [
            _MiniModePill(
              label: s.modeNavigate,
              icon: Icons.pan_tool_alt_rounded,
              selected: !isDrawMode,
              onTap: () => onToolChanged(DrawingTool.none),
            ),
            const SizedBox(width: 6),
            _MiniModePill(
              label: s.modeDraw,
              icon: Icons.edit_rounded,
              selected: isDrawMode,
              onTap: () => onToolChanged(
                isDrawMode ? DrawingTool.none : DrawingTool.hline,
              ),
            ),
            const Spacer(),
            if (onToggleMagnet != null)
              IconButton(
                tooltip: s.magnetMode,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: Icon(
                  Icons.adjust_rounded,
                  size: 18,
                  color: magnetEnabled
                      ? const Color(0xFF2962FF)
                      : AppColors.textMuted,
                ),
                onPressed: onToggleMagnet,
              ),
            IconButton(
              tooltip: 'Fit',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              icon: Icon(
                Icons.fit_screen_rounded,
                size: 18,
                color: AppColors.textSecondary,
              ),
              onPressed: onFit,
            ),
            if (onFullscreen != null)
              IconButton(
                tooltip: s.tvFullscreen,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: Icon(
                  Icons.fullscreen_rounded,
                  size: 20,
                  color: AppColors.binanceGold,
                ),
                onPressed: onFullscreen,
              ),
          ],
        ),
        const SizedBox(height: 6),

        // Indicators row
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              if (onToggleWalletAvgBuy != null) ...[
                _ToggleChip(
                  label: walletAvgBuyPrice != null && walletAvgBuyPrice! > 0
                      ? '${s.walletAvgBuyShort} ${walletAvgBuyPrice!.toStringAsFixed(2)}'
                      : s.walletAvgBuyShort,
                  active: showWalletAvgBuy,
                  color: AppColors.buyGreen,
                  onTap: onToggleWalletAvgBuy!,
                ),
                const SizedBox(width: 5),
              ],
              _ToggleChip(
                label: s.indEmaSma,
                active: indicators.emaSma,
                color: const Color(0xFF38BDF8),
                onTap: () => onIndicatorsChanged(
                  indicators.copyWith(emaSma: !indicators.emaSma),
                ),
              ),
              const SizedBox(width: 5),
              _ToggleChip(
                label: s.indBollinger,
                active: indicators.boll,
                color: const Color(0xFF38BDF8),
                onTap: () => onIndicatorsChanged(
                  indicators.copyWith(boll: !indicators.boll),
                ),
              ),
              const SizedBox(width: 5),
              _ToggleChip(
                label: s.indRsi,
                active: indicators.rsi,
                color: const Color(0xFFA855F7),
                onTap: () => onIndicatorsChanged(
                  indicators.copyWith(rsi: !indicators.rsi),
                ),
              ),
              const SizedBox(width: 5),
              _ToggleChip(
                label: s.indMacd,
                active: indicators.macd,
                color: const Color(0xFFF59E0B),
                onTap: () => onIndicatorsChanged(
                  indicators.copyWith(macd: !indicators.macd),
                ),
              ),
              const SizedBox(width: 5),
              _ToggleChip(
                label: s.indAutoSr,
                active: indicators.autoSr,
                color: AppColors.binanceGold,
                onTap: () => onIndicatorsChanged(
                  indicators.copyWith(autoSr: !indicators.autoSr),
                ),
              ),
            ],
          ),
        ),

        // Drawing tool strip when in Draw Mode (or when drawings exist)
        if (isDrawMode || hasDrawings) ...[
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in tools) ...[
                  _ToolMiniChip(
                    label: t.$2,
                    icon: t.$3,
                    selected: activeTool == t.$1,
                    onTap: () => onToolChanged(t.$1),
                  ),
                  const SizedBox(width: 5),
                ],
                if (hasDrawings) ...[
                  _ToolMiniChip(
                    label: s.undoBtn,
                    icon: Icons.undo_rounded,
                    selected: false,
                    onTap: onUndo,
                  ),
                  const SizedBox(width: 5),
                  _ToolMiniChip(
                    label: s.clearDrawingsBtn,
                    icon: Icons.delete_outline_rounded,
                    selected: false,
                    danger: true,
                    onTap: onClear,
                  ),
                ],
                if (lastHlinePrice != null && onHlineToAlert != null) ...[
                  const SizedBox(width: 5),
                  _ToolMiniChip(
                    label: '${s.hlineToAlertBtn} (${lastHlinePrice!.toStringAsFixed(2)})',
                    icon: Icons.notifications_active_outlined,
                    selected: true,
                    onTap: () => onHlineToAlert!(lastHlinePrice!),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _MiniModePill extends StatelessWidget {
  const _MiniModePill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.binanceGold : AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppColors.binanceGold : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: selected ? AppColors.background : AppColors.textSecondary,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: selected ? AppColors.background : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToggleChip extends StatelessWidget {
  const _ToggleChip({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.18) : AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: active ? color : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: active ? color : AppColors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _ToolMiniChip extends StatelessWidget {
  const _ToolMiniChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.danger = false,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final fg = danger
        ? AppColors.sellRed
        : (selected ? AppColors.binanceGold : AppColors.textSecondary);
    final bg = danger
        ? AppColors.sellRedSoft
        : (selected ? AppColors.binanceGoldSoft : AppColors.surfaceElevated);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: fg.withValues(alpha: selected || danger ? 0.7 : 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> promptChartNoteDialog(
  BuildContext context,
  AppStrings s,
) async {
  final ctrl = TextEditingController();
  final res = await showDialog<String>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          s.noteDialogTitle,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: s.noteDialogHint,
            filled: true,
            fillColor: AppColors.surfaceElevated,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.binanceGold,
              foregroundColor: AppColors.background,
            ),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(s.saveAlert),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
  return (res != null && res.isNotEmpty) ? res : null;
}
