import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/lydollar_models.dart';
import '../models/price_snapshot.dart';
import '../theme/app_theme.dart';
import 'asset_detail_chart_screen.dart';

class LibyaPricesScreen extends StatefulWidget {
  const LibyaPricesScreen({
    super.key,
    required this.strings,
    required this.summaries,
    required this.isSyncing,
    required this.onRefresh,
    required this.onLoadOlder,
    this.latestP2pSnapshot,
  });

  final AppStrings strings;
  final List<LydollarAssetSummary> summaries;
  final bool isSyncing;
  final Future<void> Function() onRefresh;
  final Future<int> Function() onLoadOlder;
  final PriceSnapshot? latestP2pSnapshot;

  @override
  State<LibyaPricesScreen> createState() => _LibyaPricesScreenState();
}

class _LibyaPricesScreenState extends State<LibyaPricesScreen> {
  LydollarCategory? _filter;
  bool _loadingOlder = false;

  Future<void> _handleLoadOlder() async {
    if (_loadingOlder) return;
    setState(() => _loadingOlder = true);
    try {
      final count = await widget.onLoadOlder();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.strings.loadedOlderSuccess(count))),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final filtered = _filter == null
        ? widget.summaries
        : widget.summaries.where((e) => e.category == _filter).toList();

    return RefreshIndicator(
      color: AppColors.binanceGold,
      backgroundColor: AppColors.surfaceElevated,
      onRefresh: widget.onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  s.libyaPricesTitle,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (widget.isSyncing)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.binanceGold,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          _TriangularIndexCard(
            strings: s,
            summaries: widget.summaries,
            latestP2pSnapshot: widget.latestP2pSnapshot,
          ),
          const SizedBox(height: 12),

          // Category chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _CatChip(
                  label: s.catAll,
                  selected: _filter == null,
                  onTap: () => setState(() => _filter = null),
                ),
                const SizedBox(width: 6),
                _CatChip(
                  label: s.catCurrencies,
                  selected: _filter == LydollarCategory.currency,
                  onTap: () => setState(() => _filter = LydollarCategory.currency),
                ),
                const SizedBox(width: 6),
                _CatChip(
                  label: s.catOfficial,
                  selected: _filter == LydollarCategory.official,
                  onTap: () => setState(() => _filter = LydollarCategory.official),
                ),
                const SizedBox(width: 6),
                _CatChip(
                  label: s.catMetals,
                  selected: _filter == LydollarCategory.metals,
                  onTap: () => setState(() => _filter = LydollarCategory.metals),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.currency_exchange_rounded,
                    size: 40,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.noLydollarDataYet,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                ],
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.00,
              ),
              itemCount: filtered.length,
              itemBuilder: (_, idx) {
                final item = filtered[idx];
                return _PriceCard(
                  strings: s,
                  summary: item,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AssetDetailChartScreen(
                          strings: s,
                          summary: item,
                        ),
                      ),
                    );
                  },
                );
              },
            ),

          const SizedBox(height: 14),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.binanceGold,
              side: BorderSide(
                color: AppColors.binanceGold.withValues(alpha: 0.7),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _loadingOlder ? null : _handleLoadOlder,
            icon: _loadingOlder
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.binanceGold,
                    ),
                  )
                : const Icon(Icons.history_rounded, size: 18),
            label: Text(
              _loadingOlder ? s.loadingOlderMsg : s.loadOlderHistoryBtn,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({
    required this.strings,
    required this.summary,
    required this.onTap,
  });

  final AppStrings strings;
  final LydollarAssetSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pct = summary.deltaPrevPercent;
    final isUp = (pct ?? 0) >= 0;
    final accent = pct == null
        ? AppColors.binanceGold
        : (isUp ? AppColors.buyGreen : AppColors.sellRed);
    final shortTime = summary.latestLibya.length >= 16
        ? summary.latestLibya.substring(5, 16)
        : summary.latestLibya;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              summary.labelFor(isArabic: strings.isArabic),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    summary.latestPrice.toStringAsFixed(
                      summary.latestPrice >= 100 ? 0 : 2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      color: AppColors.textPrimary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  summary.unit,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.binanceGold,
                  ),
                ),
              ],
            ),
            if (pct != null) ...[
              const SizedBox(height: 3),
              Text(
                '${isUp ? '▲ +' : '▼ '}${pct.toStringAsFixed(2)}%',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ],
            const Spacer(),
            SizedBox(
              height: 30,
              width: double.infinity,
              child: CustomPaint(
                painter: _SparklinePainter(
                  values: summary.sparkline,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: AppColors.border.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Text(
                      LydollarRatePoint.sourceLabel(
                        summary.latestSource,
                        isArabic: strings.isArabic,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  shortTime,
                  style: const TextStyle(fontSize: 9.0, color: AppColors.textMuted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({required this.values, required this.color});
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) {
      final p = Paint()
        ..color = color.withValues(alpha: 0.45)
        ..strokeWidth = 1.5;
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        p,
      );
      return;
    }

    final minV = values.reduce(math.min);
    final maxV = values.reduce(math.max);
    final range = (maxV - minV).abs();
    final path = Path();

    for (var i = 0; i < values.length; i++) {
      final x = (i / (values.length - 1)) * size.width;
      final norm = range < 1e-6 ? 0.5 : (values[i] - minV) / range;
      final y = size.height - (norm * (size.height - 4)) - 2;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final linePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

class _TriangularIndexCard extends StatelessWidget {
  const _TriangularIndexCard({
    required this.strings,
    required this.summaries,
    required this.latestP2pSnapshot,
  });

  final AppStrings strings;
  final List<LydollarAssetSummary> summaries;
  final PriceSnapshot? latestP2pSnapshot;

  LydollarAssetSummary? _find(String key) {
    for (final s in summaries) {
      if (s.assetKey == key) return s;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cash = _find('usd_cash');
    final check = _find('usd_check');
    final premiumSummary = _find('check_premium');
    final cblSell = _find('cbl_sell');
    final p2pBuy = latestP2pSnapshot?.buyBestPrice;

    final cashV = cash?.latestPrice;
    final checkV = check?.latestPrice;
    final cblV = cblSell?.latestPrice;

    final checkPremium = (cashV != null && checkV != null && cashV > 0)
        ? (checkV - cashV)
        : premiumSummary?.latestPrice;
    final checkPremiumPct =
        (checkPremium != null && cashV != null && cashV > 0)
            ? (checkPremium / cashV) * 100.0
            : null;

    final p2pDiff = (p2pBuy != null && cashV != null && cashV > 0)
        ? (p2pBuy - cashV)
        : null;
    final p2pDiffPct = (p2pDiff != null && cashV != null && cashV > 0)
        ? (p2pDiff / cashV) * 100.0
        : null;

    final officialGap = (cashV != null && cblV != null && cblV > 0)
        ? (cashV - cblV)
        : null;
    final officialGapPct = (officialGap != null && cblV != null && cblV > 0)
        ? (officialGap / cblV) * 100.0
        : null;

    final ar = strings.isArabic;
    final lyd = ar ? 'د.ل' : 'LYD';

    String fmtRate(double? v) => v == null ? '--' : v.toStringAsFixed(2);
    String fmtSpread(double? v, double? pct) {
      if (v == null) return '--';
      final sign = v >= 0 ? '+' : '';
      final pctStr = pct == null ? '' : ' ($sign${pct.toStringAsFixed(1)}%)';
      return '$sign${v.toStringAsFixed(2)} $lyd$pctStr';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.binanceGold.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.hub_rounded,
                size: 16,
                color: AppColors.binanceGold,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  strings.triangularIndexTitle,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (premiumSummary != null)
                Text(
                  strings.tapPremiumForChart,
                  style: const TextStyle(
                    fontSize: 9.5,
                    color: AppColors.textMuted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _TriTile(
                  label: strings.triCashLabel,
                  value: fmtRate(cashV),
                  unit: lyd,
                  color: AppColors.buyGreen,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TriTile(
                  label: strings.triCheckLabel,
                  value: fmtRate(checkV),
                  unit: lyd,
                  color: AppColors.infoBlue,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TriTile(
                  label: strings.triUsdtLabel,
                  value: fmtRate(p2pBuy),
                  unit: lyd,
                  color: AppColors.binanceGold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: premiumSummary == null
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AssetDetailChartScreen(
                                strings: strings,
                                summary: premiumSummary,
                              ),
                            ),
                          );
                        },
                  child: _SpreadPill(
                    label: strings.triCheckPremiumLabel,
                    value: fmtSpread(checkPremium, checkPremiumPct),
                    accent: AppColors.infoBlue,
                    clickable: premiumSummary != null,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _SpreadPill(
                  label: strings.triP2pVsCashLabel,
                  value: fmtSpread(p2pDiff, p2pDiffPct),
                  accent: AppColors.binanceGold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _SpreadPill(
            label: strings.triParallelVsOfficialLabel,
            value: fmtSpread(officialGap, officialGapPct),
            accent: AppColors.sellRed,
            fullWidth: true,
          ),
        ],
      ),
    );
  }
}

class _TriTile extends StatelessWidget {
  const _TriTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
  });

  final String label;
  final String value;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Text(
                unit,
                style: const TextStyle(
                  fontSize: 9,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpreadPill extends StatelessWidget {
  const _SpreadPill({
    required this.label,
    required this.value,
    required this.accent,
    this.clickable = false,
    this.fullWidth = false,
  });

  final String label;
  final String value;
  final Color accent;
  final bool clickable;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: fullWidth ? double.infinity : null,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          if (clickable)
            Icon(Icons.show_chart_rounded, size: 15, color: accent),
        ],
      ),
    );
  }
}

class _CatChip extends StatelessWidget {
  const _CatChip({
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
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.binanceGoldSoft : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.binanceGold : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.binanceGold : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
