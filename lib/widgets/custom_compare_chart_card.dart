import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/lydollar_models.dart';
import '../models/price_snapshot.dart';
import '../services/database_service.dart';
import '../theme/app_theme.dart';
import 'custom_compare_card.dart';

class CustomCompareChartCard extends StatefulWidget {
  const CustomCompareChartCard({
    super.key,
    required this.strings,
    required this.latestP2p,
    required this.libyaSummaries,
    required this.selectedKeys,
    required this.onKeysChanged,
    required this.dataVersion,
  });

  final AppStrings strings;
  final PriceSnapshot? latestP2p;
  final List<LydollarAssetSummary> libyaSummaries;
  final List<String> selectedKeys;
  final ValueChanged<List<String>> onKeysChanged;
  final int dataVersion;

  static const int maxSeries = 6;

  static const List<Color> palette = [
    AppColors.buyGreen,
    AppColors.sellRed,
    AppColors.binanceGold,
    AppColors.infoBlue,
    Color(0xFFA855F7),
    Color(0xFF14B8A6),
  ];

  /// Normalizes a series of (x, y) points to percentage change from the first
  /// positive value, allowing different-scale assets (e.g. USD vs Gold) to be
  /// compared cleanly on the same chart.
  static List<({double x, double y})> normalizeToPercent(
    List<({double x, double y})> raw,
  ) {
    if (raw.isEmpty) return const [];
    double? base;
    for (final pt in raw) {
      if (pt.y > 0) {
        base = pt.y;
        break;
      }
    }
    if (base == null || base <= 0) return const [];
    return raw
        .map((pt) => (x: pt.x, y: ((pt.y - base!) / base) * 100.0))
        .toList();
  }

  @override
  State<CustomCompareChartCard> createState() => _CustomCompareChartCardState();
}

class _CustomCompareChartCardState extends State<CustomCompareChartCard> {
  final DatabaseService _db = DatabaseService.instance;
  TimeframeFilter _timeframe = TimeframeFilter.d7;
  bool _percentMode = false;
  bool _loading = true;
  Map<String, List<({double x, double y})>> _seriesRaw = const {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant CustomCompareChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final keysChanged = !_listEquals(oldWidget.selectedKeys, widget.selectedKeys);
    final versionChanged = oldWidget.dataVersion != widget.dataVersion;
    if (keysChanged || versionChanged) {
      _loadData();
    }
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _loadData() async {
    final keys = widget.selectedKeys;
    if (keys.isEmpty) {
      if (mounted) {
        setState(() {
          _seriesRaw = const {};
          _loading = false;
        });
      }
      return;
    }

    final needsP2p = keys.any(CustomCompareCard.p2pKeys.contains);
    final libyaKeys =
        keys.where((k) => !CustomCompareCard.p2pKeys.contains(k)).toList();

    final nextData = <String, List<({double x, double y})>>{};

    if (needsP2p) {
      try {
        final snaps = await _db.getSnapshots(
          timeframe: _timeframe,
          maxPoints: 180,
        );
        for (final k in keys) {
          if (!CustomCompareCard.p2pKeys.contains(k)) continue;
          final pts = <({double x, double y})>[];
          for (final s in snaps) {
            final y = switch (k) {
              'p2p_buy' => s.buyBestPrice,
              'p2p_sell' => s.sellBestPrice,
              'p2p_buy_avg' => s.buyAvgPrice,
              'p2p_sell_avg' => s.sellAvgPrice,
              'p2p_spread' => s.spread,
              _ => s.buyBestPrice,
            };
            pts.add((x: s.timestampUtc.millisecondsSinceEpoch.toDouble(), y: y));
          }
          if (pts.isNotEmpty) nextData[k] = pts;
        }
      } catch (_) {}
    }

    await Future.wait(
      libyaKeys.map((k) async {
        try {
          final hist = await _db.getLydollarHistory(
            k,
            timeframe: _timeframe,
            maxPoints: 180,
          );
          if (hist.isNotEmpty) {
            nextData[k] = hist
                .map(
                  (p) => (
                    x: p.timestampUtc.millisecondsSinceEpoch.toDouble(),
                    y: p.price,
                  ),
                )
                .toList();
          }
        } catch (_) {}
      }),
    );

    if (!mounted) return;
    setState(() {
      _seriesRaw = nextData;
      _loading = false;
    });
  }

  String _labelForKey(String key) {
    final ar = widget.strings.isArabic;
    switch (key) {
      case 'p2p_buy':
        return ar ? 'شراء P2P' : 'P2P Buy';
      case 'p2p_sell':
        return ar ? 'بيع P2P' : 'P2P Sell';
      case 'p2p_buy_avg':
        return ar ? 'شراء (متوسط 5)' : 'P2P Buy Avg';
      case 'p2p_sell_avg':
        return ar ? 'بيع (متوسط 5)' : 'P2P Sell Avg';
      case 'p2p_spread':
        return ar ? 'سبريد P2P' : 'P2P Spread';
    }
    for (final s in widget.libyaSummaries) {
      if (s.assetKey == key) return s.labelFor(isArabic: ar);
    }
    return key;
  }

  Color _colorForIndex(int idx) =>
      CustomCompareChartCard.palette[idx % CustomCompareChartCard.palette.length];

  void _openPickerSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Directionality(
        textDirection:
            widget.strings.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: _ChartPickerSheet(
          strings: widget.strings,
          libyaSummaries: widget.libyaSummaries,
          initialKeys: widget.selectedKeys,
          onKeysChanged: widget.onKeysChanged,
        ),
      ),
    );
  }

  String _formatTime(double epochMs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs.round(), isUtc: true)
        .add(const Duration(hours: 2));
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (_timeframe == TimeframeFilter.h1 || _timeframe == TimeframeFilter.h24) {
      return '$hh:$mm';
    }
    final mo = dt.month.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    return '$mo/$dd';
  }

  String _tfLabel(TimeframeFilter tf) => switch (tf) {
        TimeframeFilter.h1 => '1H',
        TimeframeFilter.h24 => '24H',
        TimeframeFilter.d7 => '7D',
        TimeframeFilter.d30 => '30D',
        TimeframeFilter.all => widget.strings.isArabic ? 'الكل' : 'All',
      };

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final plotted = <({String key, Color color, List<({double x, double y})> pts})>[];
    var minX = double.infinity;
    var maxX = double.negativeInfinity;
    var minY = double.infinity;
    var maxY = double.negativeInfinity;

    for (var i = 0; i < widget.selectedKeys.length; i++) {
      final key = widget.selectedKeys[i];
      final raw = _seriesRaw[key];
      if (raw == null || raw.isEmpty) continue;
      final pts = _percentMode
          ? CustomCompareChartCard.normalizeToPercent(raw)
          : raw;
      if (pts.isEmpty) continue;

      for (final p in pts) {
        if (p.x < minX) minX = p.x;
        if (p.x > maxX) maxX = p.x;
        if (p.y < minY) minY = p.y;
        if (p.y > maxY) maxY = p.y;
      }
      plotted.add((key: key, color: _colorForIndex(i), pts: pts));
    }

    final hasChart = plotted.isNotEmpty && minX.isFinite && minY.isFinite;
    if (hasChart) {
      if ((maxX - minX).abs() < 1) {
        minX -= 60000;
        maxX += 60000;
      }
      final yRange = (maxY - minY).abs();
      final pad = yRange < 1e-4 ? (minY.abs() * 0.02 + 0.1) : yRange * 0.12;
      minY -= pad;
      maxY += pad;
    }

    final lineBars = plotted.map((ser) {
      return LineChartBarData(
        spots: ser.pts.map((p) => FlSpot(p.x, p.y)).toList(),
        isCurved: true,
        curveSmoothness: 0.22,
        color: ser.color,
        barWidth: 2.2,
        isStrokeCapRound: true,
        dotData: FlDotData(show: ser.pts.length <= 2),
        belowBarData: BarAreaData(show: false),
      );
    }).toList();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.multiline_chart_rounded,
                size: 18,
                color: AppColors.binanceGold,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.customCompareChartTitle,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _openPickerSheet,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.binanceGoldSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.binanceGold.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.tune_rounded,
                        size: 14,
                        color: AppColors.binanceGold,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        s.customizeBtn,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.binanceGold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Timeframe + Scale Toggle
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: TimeframeFilter.values.map((tf) {
                      final selected = _timeframe == tf;
                      return Padding(
                        padding: const EdgeInsetsDirectional.only(end: 5),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            if (_timeframe == tf) return;
                            setState(() {
                              _timeframe = tf;
                              _loading = true;
                            });
                            _loadData();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.binanceGold
                                  : AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _tfLabel(tf),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: selected
                                    ? AppColors.background
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ModeMiniBtn(
                      label: s.scalePriceMode,
                      selected: !_percentMode,
                      onTap: () => setState(() => _percentMode = false),
                    ),
                    _ModeMiniBtn(
                      label: s.scalePercentMode,
                      selected: _percentMode,
                      onTap: () => setState(() => _percentMode = true),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Legend Chips
          if (widget.selectedKeys.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: List.generate(widget.selectedKeys.length, (i) {
                final key = widget.selectedKeys[i];
                final color = _colorForIndex(i);
                final raw = _seriesRaw[key];
                String? valBadge;
                if (raw != null && raw.isNotEmpty) {
                  if (_percentMode) {
                    final norm = CustomCompareChartCard.normalizeToPercent(raw);
                    if (norm.isNotEmpty) {
                      final lastPct = norm.last.y;
                      valBadge =
                          '${lastPct >= 0 ? '+' : ''}${lastPct.toStringAsFixed(2)}%';
                    }
                  } else {
                    final lastV = raw.last.y;
                    valBadge = lastV.toStringAsFixed(lastV >= 100 ? 0 : 2);
                  }
                }
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: color.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        valBadge != null
                            ? '${_labelForKey(key)}: $valBadge'
                            : _labelForKey(key),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: color,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: () {
                          final next = widget.selectedKeys
                              .where((k) => k != key)
                              .toList();
                          widget.onKeysChanged(next);
                        },
                        child: Icon(
                          Icons.close_rounded,
                          size: 13,
                          color: color.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
            const SizedBox(height: 10),
          ],

          // Chart Area
          SizedBox(
            height: 220,
            child: _loading
                ? const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.binanceGold,
                      ),
                    ),
                  )
                : !hasChart
                    ? Center(
                        child: Text(
                          s.noChartDataYet,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      )
                    : Directionality(
                        textDirection: TextDirection.ltr,
                        child: LineChart(
                          LineChartData(
                            minX: minX,
                            maxX: maxX,
                            minY: minY,
                            maxY: maxY,
                            clipData: const FlClipData.all(),
                            gridData: FlGridData(
                              show: true,
                              drawVerticalLine: false,
                              getDrawingHorizontalLine: (_) => FlLine(
                                color: AppColors.border.withValues(alpha: 0.45),
                                strokeWidth: 0.8,
                              ),
                            ),
                            borderData: FlBorderData(show: false),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 48,
                                  getTitlesWidget: (val, meta) {
                                    final text = _percentMode
                                        ? '${val >= 0 ? '+' : ''}${val.toStringAsFixed(1)}%'
                                        : val.toStringAsFixed(
                                            val.abs() >= 100 ? 0 : 2,
                                          );
                                    return SideTitleWidget(
                                      meta: meta,
                                      child: Text(
                                        text,
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          color: AppColors.textMuted,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 22,
                                  interval: math.max(1, (maxX - minX) / 4),
                                  getTitlesWidget: (val, meta) {
                                    if (val <= minX || val >= maxX) {
                                      return const SizedBox.shrink();
                                    }
                                    return SideTitleWidget(
                                      meta: meta,
                                      child: Text(
                                        _formatTime(val),
                                        style: const TextStyle(
                                          fontSize: 9,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            lineTouchData: LineTouchData(
                              touchTooltipData: LineTouchTooltipData(
                                fitInsideHorizontally: true,
                                fitInsideVertically: true,
                                getTooltipColor: (_) => AppColors.surfaceElevated,
                                getTooltipItems: (touchedSpots) {
                                  return touchedSpots.map((spot) {
                                    final barIdx = spot.barIndex;
                                    final meta = plotted[barIdx];
                                    final label = _labelForKey(meta.key);
                                    final valStr = _percentMode
                                        ? '${spot.y >= 0 ? '+' : ''}${spot.y.toStringAsFixed(2)}%'
                                        : spot.y.toStringAsFixed(
                                            spot.y.abs() >= 100 ? 0 : 2,
                                          );
                                    final prefix = spot == touchedSpots.first
                                        ? '${_formatTime(spot.x)}\n'
                                        : '';
                                    return LineTooltipItem(
                                      '$prefix$label: $valStr',
                                      TextStyle(
                                        color: meta.color,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 10.5,
                                      ),
                                    );
                                  }).toList();
                                },
                              ),
                            ),
                            lineBarsData: lineBars,
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _ModeMiniBtn extends StatelessWidget {
  const _ModeMiniBtn({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.binanceGoldSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: selected ? AppColors.binanceGold : AppColors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _ChartPickerSheet extends StatefulWidget {
  const _ChartPickerSheet({
    required this.strings,
    required this.libyaSummaries,
    required this.initialKeys,
    required this.onKeysChanged,
  });

  final AppStrings strings;
  final List<LydollarAssetSummary> libyaSummaries;
  final List<String> initialKeys;
  final ValueChanged<List<String>> onKeysChanged;

  @override
  State<_ChartPickerSheet> createState() => _ChartPickerSheetState();
}

class _ChartPickerSheetState extends State<_ChartPickerSheet> {
  late List<String> _selected;

  @override
  void initState() {
    super.initState();
    _selected = List<String>.from(widget.initialKeys);
  }

  void _toggle(String key) {
    setState(() {
      if (_selected.contains(key)) {
        _selected.remove(key);
      } else if (_selected.length < CustomCompareChartCard.maxSeries) {
        _selected.add(key);
      } else {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                widget.strings.isArabic
                    ? 'الحد الأقصى ${CustomCompareChartCard.maxSeries} أسعار في نفس الشارت'
                    : 'Maximum ${CustomCompareChartCard.maxSeries} series on one chart',
              ),
            ),
          );
        return;
      }
    });
    widget.onKeysChanged(List<String>.from(_selected));
  }

  void _applyPreset(List<String> keys) {
    setState(() => _selected = List<String>.from(keys));
    widget.onKeysChanged(List<String>.from(_selected));
  }

  String _p2pLabel(String key) {
    final ar = widget.strings.isArabic;
    return switch (key) {
      'p2p_buy' => ar ? 'شراء P2P (أفضل)' : 'P2P Buy (Best)',
      'p2p_sell' => ar ? 'بيع P2P (أفضل)' : 'P2P Sell (Best)',
      'p2p_buy_avg' => ar ? 'شراء P2P (متوسط 5)' : 'P2P Buy (Avg 5)',
      'p2p_sell_avg' => ar ? 'بيع P2P (متوسط 5)' : 'P2P Sell (Avg 5)',
      'p2p_spread' => ar ? 'سبريد P2P' : 'P2P Spread',
      _ => key,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.80,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.selectChartPricesTitle,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.selectChartPricesHint,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.check_rounded, color: AppColors.binanceGold),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton(
                    onPressed: () => _applyPreset(
                      const ['p2p_buy', 'p2p_sell', 'usd_cash', 'usd_check'],
                    ),
                    child: Text(
                      s.isArabic ? 'P2P + كاش + صك' : 'P2P + Cash + Check',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => _applyPreset(
                      const ['usd_cash', 'usd_check', 'cbl_sell'],
                    ),
                    child: Text(
                      s.isArabic ? 'كاش + صك + رسمي' : 'Cash + Check + Official',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const Divider(height: 20),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Binance P2P',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.binanceGold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: CustomCompareCard.p2pKeys.map((key) {
                          final selected = _selected.contains(key);
                          return FilterChip(
                            label: Text(_p2pLabel(key)),
                            selected: selected,
                            selectedColor: AppColors.binanceGoldSoft,
                            checkmarkColor: AppColors.binanceGold,
                            labelStyle: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? AppColors.binanceGold
                                  : AppColors.textPrimary,
                            ),
                            onSelected: (_) => _toggle(key),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        s.isArabic ? 'أسعار السوق الليبي' : 'Libya Market Rates',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.infoBlue,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: widget.libyaSummaries.map((item) {
                          final selected = _selected.contains(item.assetKey);
                          return FilterChip(
                            label: Text(item.labelFor(isArabic: s.isArabic)),
                            selected: selected,
                            selectedColor: AppColors.infoBlue.withValues(alpha: 0.2),
                            checkmarkColor: AppColors.infoBlue,
                            labelStyle: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? AppColors.infoBlue
                                  : AppColors.textPrimary,
                            ),
                            onSelected: (_) => _toggle(item.assetKey),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
