import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/price_snapshot.dart';
import '../services/chart_series_processor.dart';
import '../services/timezone_service.dart';
import '../theme/app_theme.dart';

class PriceChartCard extends StatefulWidget {
  const PriceChartCard({
    super.key,
    required this.strings,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.snapshots,
    required this.isBuyChart,
    required this.timeframe,
    required this.metricMode,
    required this.onTimeframeChanged,
    required this.onMetricModeChanged,
    this.walletAvgBuyPrice,
    this.showWalletAvgBuy = false,
    this.onToggleWalletAvgBuy,
  });

  final AppStrings strings;
  final String title;
  final String subtitle;
  final Color accentColor;
  final List<PriceSnapshot> snapshots;
  final bool isBuyChart;
  final TimeframeFilter timeframe;
  final PriceMetricMode metricMode;
  final ValueChanged<TimeframeFilter> onTimeframeChanged;
  final ValueChanged<PriceMetricMode> onMetricModeChanged;
  final double? walletAvgBuyPrice;
  final bool showWalletAvgBuy;
  final VoidCallback? onToggleWalletAvgBuy;

  @override
  State<PriceChartCard> createState() => _PriceChartCardState();
}

class _PriceChartCardState extends State<PriceChartCard> {
  double _zoom = 1.0; // 1.0 = full window, up to 6.0
  double _pan = 1.0; // 0.0 = start, 1.0 = latest

  double _valueFor(PriceSnapshot s) {
    if (widget.isBuyChart) {
      return widget.metricMode == PriceMetricMode.best
          ? s.buyBestPrice
          : s.buyAvgPrice;
    }
    return widget.metricMode == PriceMetricMode.best
        ? s.sellBestPrice
        : s.sellAvgPrice;
  }

  String _timeframeLabel(TimeframeFilter tf) {
    switch (tf) {
      case TimeframeFilter.h1:
        return '1H';
      case TimeframeFilter.h24:
        return '24H';
      case TimeframeFilter.d7:
        return '7D';
      case TimeframeFilter.d30:
        return '30D';
      case TimeframeFilter.all:
        return widget.strings.isArabic ? 'الكل' : 'All';
    }
  }

  String _xLabel(PriceSnapshot s) {
    final ly = AppTimezone.toLocal(s.timestampUtc);
    String two(int n) => n.toString().padLeft(2, '0');
    if (widget.timeframe == TimeframeFilter.h1 ||
        widget.timeframe == TimeframeFilter.h24) {
      return '${two(ly.hour)}:${two(ly.minute)}';
    }
    return '${two(ly.month)}/${two(ly.day)}';
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final accentColor = widget.accentColor;
    final title = widget.title;
    final subtitle = widget.subtitle;
    final timeframe = widget.timeframe;
    final metricMode = widget.metricMode;
    final onTimeframeChanged = widget.onTimeframeChanged;
    final onMetricModeChanged = widget.onMetricModeChanged;
    final snapshots = widget.snapshots;

    final values = snapshots.map(_valueFor).toList();
    final hasData = values.isNotEmpty;

    double minV = 0;
    double maxV = 0;
    double avgV = 0;
    if (hasData) {
      minV = values.reduce(math.min);
      maxV = values.reduce(math.max);
      avgV = values.reduce((a, b) => a + b) / values.length;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 4,
                height: 36,
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasData)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${values.last.toStringAsFixed(2)} ${strings.lyd}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Evenly spaced full-width timeframe row (never clips on narrow screens)
          Row(
            children: [
              for (var i = 0; i < TimeframeFilter.values.length; i++) ...[
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onTimeframeChanged(TimeframeFilter.values[i]),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: TimeframeFilter.values[i] == timeframe
                            ? accentColor.withValues(alpha: 0.2)
                            : AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: TimeframeFilter.values[i] == timeframe
                              ? accentColor
                              : AppColors.border,
                        ),
                      ),
                      child: Text(
                        _timeframeLabel(TimeframeFilter.values[i]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: TimeframeFilter.values[i] == timeframe
                              ? accentColor
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                if (i < TimeframeFilter.values.length - 1)
                  const SizedBox(width: 5),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _MetricToggleBtn(
                    label: strings.bestLabel,
                    selected: metricMode == PriceMetricMode.best,
                    color: accentColor,
                    onTap: () => onMetricModeChanged(PriceMetricMode.best),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _MetricToggleBtn(
                    label: strings.avg5,
                    selected: metricMode == PriceMetricMode.avg5,
                    color: accentColor,
                    onTap: () => onMetricModeChanged(PriceMetricMode.avg5),
                  ),
                ),
              ],
            ),
          ),
          if (hasData) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                _StatPill(label: strings.minLabel, value: minV.toStringAsFixed(2)),
                const SizedBox(width: 8),
                _StatPill(label: strings.avgLabel, value: avgV.toStringAsFixed(2)),
                const SizedBox(width: 8),
                _StatPill(label: strings.maxLabel, value: maxV.toStringAsFixed(2)),
              ],
            ),
            if (widget.onToggleWalletAvgBuy != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: widget.onToggleWalletAvgBuy,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: widget.showWalletAvgBuy
                          ? AppColors.buyGreen.withValues(alpha: 0.16)
                          : AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: widget.showWalletAvgBuy
                            ? AppColors.buyGreen
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.horizontal_rule_rounded,
                          size: 14,
                          color: widget.showWalletAvgBuy
                              ? AppColors.buyGreen
                              : AppColors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          (widget.walletAvgBuyPrice ?? 0) > 0
                              ? '${strings.walletAvgBuyShort} ${widget.walletAvgBuyPrice!.toStringAsFixed(2)}'
                              : strings.walletAvgBuyShort,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: widget.showWalletAvgBuy
                                ? AppColors.buyGreen
                                : AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            if (values.length >= 6) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Zoom out',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    icon: const Icon(Icons.zoom_out_rounded, size: 18, color: AppColors.textSecondary),
                    onPressed: _zoom > 1.0
                        ? () => setState(() => _zoom = math.max(1.0, _zoom - 0.8))
                        : null,
                  ),
                  IconButton(
                    tooltip: 'Zoom in',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    icon: const Icon(Icons.zoom_in_rounded, size: 18, color: AppColors.binanceGold),
                    onPressed: _zoom < 6.0
                        ? () => setState(() => _zoom = math.min(6.0, _zoom + 0.8))
                        : null,
                  ),
                  if (_zoom > 1.05) ...[
                    Expanded(
                      child: Slider(
                        value: _pan.clamp(0.0, 1.0),
                        activeColor: accentColor,
                        onChanged: (v) => setState(() => _pan = v),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Reset',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      icon: const Icon(Icons.restart_alt_rounded, size: 16, color: AppColors.textMuted),
                      onPressed: () => setState(() {
                        _zoom = 1.0;
                        _pan = 1.0;
                      }),
                    ),
                  ],
                ],
              ),
            ],
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: !hasData
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.show_chart_rounded,
                          size: 40,
                          color: AppColors.textMuted.withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          strings.noDataYet,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          strings.fetchFirstHint,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  )
                : _buildChart(values, minV, maxV),
          ),
          if (values.length == 1) ...[
            const SizedBox(height: 8),
            Text(
              strings.singlePointHint,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChart(List<double> values, double minV, double maxV) {
    final strings = widget.strings;
    final accentColor = widget.accentColor;
    final snapshots = widget.snapshots;
    final livePrice = values.isNotEmpty ? values.last : 0.0;
    final isSingle = values.length == 1;
    final spots = <FlSpot>[];
    for (var i = 0; i < values.length; i++) {
      spots.add(FlSpot(i.toDouble(), values[i]));
    }

    var winStart = 0.0;
    var winEnd = (values.length - 1).toDouble();
    if (!isSingle && _zoom > 1.05) {
      final totalSpan = math.max(1.0, winEnd);
      final visSpan = math.max(2.0, totalSpan / _zoom);
      winStart = (totalSpan - visSpan) * _pan.clamp(0.0, 1.0);
      winEnd = winStart + visSpan;
    }

    final visVals = isSingle
        ? values
        : [
            for (var i = winStart.floor().clamp(0, values.length - 1);
                i <= winEnd.ceil().clamp(0, values.length - 1);
                i++)
              values[i],
          ];
    var visMin = visVals.reduce(math.min);
    var visMax = visVals.reduce(math.max);
    final avgBuy =
        (widget.showWalletAvgBuy && (widget.walletAvgBuyPrice ?? 0) > 0)
            ? widget.walletAvgBuyPrice
            : null;
    if (avgBuy != null &&
        visMax > 0 &&
        avgBuy >= visMin * 0.5 &&
        avgBuy <= visMax * 2.0) {
      visMin = math.min(visMin, avgBuy);
      visMax = math.max(visMax, avgBuy);
    }
    final range = (visMax - visMin).abs();
    final padding = range < 0.02 ? 0.08 : range * 0.22;
    final chartMinY = math.max(0.0, visMin - padding);
    final chartMaxY = visMax + padding;
    final xInterval = math.max(1.0, ((winEnd - winStart) / 4).ceilToDouble());

    final extraHLines = <HorizontalLine>[
      if (isSingle)
        HorizontalLine(
          y: values.first,
          color: accentColor.withValues(alpha: 0.55),
          strokeWidth: 1.5,
          dashArray: const [6, 4],
        ),
      if (avgBuy != null)
        HorizontalLine(
          y: avgBuy,
          color: AppColors.buyGreen,
          strokeWidth: 1.8,
          dashArray: const [6, 4],
          label: HorizontalLineLabel(
            show: true,
            alignment: Alignment.topRight,
            padding: const EdgeInsets.only(right: 6, bottom: 2),
            style: const TextStyle(
              color: AppColors.buyGreen,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              backgroundColor: Color(0xCC0E131D),
            ),
            labelResolver: (_) =>
                ' ${strings.walletAvgBuyShort}: ${avgBuy.toStringAsFixed(2)} ',
          ),
        ),
    ];

    return LineChart(
      LineChartData(
        minX: isSingle ? -0.5 : winStart,
        maxX: isSingle ? 0.5 : winEnd,
        minY: chartMinY,
        maxY: chartMaxY,
        clipData: const FlClipData.all(),
        extraLinesData: extraHLines.isNotEmpty
            ? ExtraLinesData(horizontalLines: extraHLines)
            : null,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: AppColors.border.withValues(alpha: 0.6),
            strokeWidth: 1,
            dashArray: const [4, 4],
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 48,
              getTitlesWidget: (val, meta) {
                if (val == meta.min || val == meta.max) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    val.toStringAsFixed(2),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10,
                    ),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: xInterval,
              getTitlesWidget: (val, meta) {
                if (isSingle) {
                  if (val.abs() > 0.05) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _xLabel(snapshots.first),
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10,
                      ),
                    ),
                  );
                }
                final idx = val.round();
                if (idx < 0 || idx >= snapshots.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _xLabel(snapshots[idx]),
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          handleBuiltInTouches: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.surfaceElevated,
            tooltipBorder: const BorderSide(color: AppColors.border),
            tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            getTooltipItems: (touchedSpots) => touchedSpots.map((barSpot) {
              final idx = barSpot.x.round().clamp(0, snapshots.length - 1);
              final snap = snapshots[idx];
              final delta = ChartSeriesProcessor.cursorDeltaVsLive(
                barSpot.y,
                livePrice,
              );
              final sign = delta.diff >= 0 ? '+' : '';
              return LineTooltipItem(
                '${barSpot.y.toStringAsFixed(3)} ${strings.lyd}\n',
                TextStyle(
                  color: accentColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
                children: [
                  TextSpan(
                    text:
                        '${strings.vsCurrentLabel}: $sign${delta.diff.toStringAsFixed(2)} ($sign${delta.pct.toStringAsFixed(2)}%)\n',
                    style: TextStyle(
                      color: delta.diff >= 0
                          ? AppColors.buyGreen
                          : AppColors.sellRed,
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
                  ),
                  TextSpan(
                    text: AppTimezone.formatFull(snap.timestampUtc),
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w400,
                      fontSize: 10,
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: !isSingle,
            curveSmoothness: 0.25,
            color: accentColor,
            barWidth: 2.5,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: values.length <= 20,
              getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                radius: isSingle ? 5.0 : 3.2,
                color: accentColor,
                strokeWidth: 2.0,
                strokeColor: AppColors.background,
              ),
            ),
            belowBarData: BarAreaData(
              show: !isSingle,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  accentColor.withValues(alpha: 0.28),
                  accentColor.withValues(alpha: 0.01),
                ],
              ),
            ),
          ),
        ],
      ),
      duration: const Duration(milliseconds: 280),
    );
  }
}

class _MetricToggleBtn extends StatelessWidget {
  const _MetricToggleBtn({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? color : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.background.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.65)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
