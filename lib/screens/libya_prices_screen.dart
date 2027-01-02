import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/lydollar_models.dart';
import '../models/price_series_key.dart';
import '../models/price_snapshot.dart';
import '../theme/app_theme.dart';
import 'asset_detail_chart_screen.dart';

class LibyaPricesScreen extends StatefulWidget {
  const LibyaPricesScreen({
    super.key,
    required this.strings,
    required this.summaries,
    this.bySourceSummaries = const [],
    required this.isSyncing,
    required this.onRefresh,
    required this.onLoadOlder,
    this.latestP2pSnapshot,
    this.onCreateCustomChart,
    this.defaultSource = 'auto',
  });

  final AppStrings strings;
  final List<LydollarAssetSummary> summaries;
  final List<LydollarAssetSummary> bySourceSummaries;
  final bool isSyncing;
  final Future<void> Function() onRefresh;
  final Future<int> Function() onLoadOlder;
  final PriceSnapshot? latestP2pSnapshot;
  final ValueChanged<String>? onCreateCustomChart;
  final String defaultSource;

  @override
  State<LibyaPricesScreen> createState() => _LibyaPricesScreenState();
}

class _LibyaPricesScreenState extends State<LibyaPricesScreen> {
  LydollarCategory? _filter;
  String? _sourceFilter;
  bool _userOverrodeSource = false;
  bool _groupBySource = false;
  bool _loadingOlder = false;

  @override
  void initState() {
    super.initState();
    _sourceFilter = widget.defaultSource == 'auto' ? null : widget.defaultSource;
  }

  @override
  void didUpdateWidget(covariant LibyaPricesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.defaultSource != widget.defaultSource) {
      _userOverrodeSource = false;
      _sourceFilter =
          widget.defaultSource == 'auto' ? null : widget.defaultSource;
    } else if (!_userOverrodeSource && _sourceFilter == null && widget.defaultSource != 'auto') {
      _sourceFilter = widget.defaultSource;
    }
  }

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

  List<String> _availableSources() {
    final present = <String>{};
    if (widget.latestP2pSnapshot != null) {
      present.add(PriceSeriesKey.binanceP2pSource);
    }
    final srcPool = widget.bySourceSummaries.isNotEmpty
        ? widget.bySourceSummaries
        : widget.summaries;
    for (final s in srcPool) {
      if (s.latestSource.isNotEmpty) present.add(s.latestSource);
    }
    final ordered = <String>[];
    for (final src in PriceSeriesKey.orderedSources) {
      if (present.contains(src)) ordered.add(src);
    }
    for (final src in present) {
      if (!ordered.contains(src)) ordered.add(src);
    }
    return ordered;
  }

  void _openAssetDetail(LydollarAssetSummary item, {String? sourceFilter}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AssetDetailChartScreen(
          strings: widget.strings,
          summary: item,
          sourceFilter: sourceFilter,
        ),
      ),
    );
  }

  Widget _buildP2pCardsGrid(AppStrings s, PriceSnapshot? p2p) {
    final lyd = s.isArabic ? 'د.ل' : 'LYD';
    final items = <(String, String, double?, Color)>[
      ('p2p_buy', PriceSeriesKey.p2pLabel('p2p_buy', isArabic: s.isArabic), p2p?.buyBestPrice, AppColors.buyGreen),
      ('p2p_sell', PriceSeriesKey.p2pLabel('p2p_sell', isArabic: s.isArabic), p2p?.sellBestPrice, AppColors.sellRed),
      ('p2p_buy_avg', PriceSeriesKey.p2pLabel('p2p_buy_avg', isArabic: s.isArabic), p2p?.buyAvgPrice, AppColors.buyGreen),
      ('p2p_sell_avg', PriceSeriesKey.p2pLabel('p2p_sell_avg', isArabic: s.isArabic), p2p?.sellAvgPrice, AppColors.sellRed),
      ('p2p_spread', PriceSeriesKey.p2pLabel('p2p_spread', isArabic: s.isArabic), p2p?.spread, AppColors.binanceGold),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.35,
      ),
      itemCount: items.length,
      itemBuilder: (_, idx) {
        final it = items[idx];
        return InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: widget.onCreateCustomChart == null
              ? null
              : () => widget.onCreateCustomChart!(it.$1),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: it.$4.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        it.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    if (widget.onCreateCustomChart != null)
                      Icon(
                        Icons.add_chart_rounded,
                        size: 15,
                        color: AppColors.binanceGold,
                      ),
                  ],
                ),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(
                        it.$3 == null ? '--' : it.$3!.toStringAsFixed(2),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: it.$4,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      lyd,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.binanceGoldSoft,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    'Binance P2P',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: AppColors.binanceGold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildGrid(
    AppStrings s,
    List<LydollarAssetSummary> list, {
    required bool passSourceFilter,
  }) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.00,
      ),
      itemCount: list.length,
      itemBuilder: (_, idx) {
        final item = list[idx];
        final pinKey = passSourceFilter
            ? PriceSeriesKey.compose(item.assetKey, item.latestSource)
            : item.assetKey;
        return _PriceCard(
          strings: s,
          summary: item,
          onTap: () => _openAssetDetail(
            item,
            sourceFilter: passSourceFilter ? item.latestSource : null,
          ),
          onPinChart: widget.onCreateCustomChart == null
              ? null
              : () => widget.onCreateCustomChart!(pinKey),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final sources = _availableSources();
    final bySourcePool = widget.bySourceSummaries.isNotEmpty
        ? widget.bySourceSummaries
        : widget.summaries;

    final isP2pOnly = _sourceFilter == PriceSeriesKey.binanceP2pSource;
    final baseList = _sourceFilter != null
        ? bySourcePool.where((e) => e.latestSource == _sourceFilter).toList()
        : (_groupBySource ? bySourcePool : widget.summaries);

    final filtered = _filter == null
        ? baseList
        : baseList.where((e) => e.category == _filter).toList();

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
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (_sourceFilter == null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() => _groupBySource = !_groupBySource),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _groupBySource
                            ? AppColors.binanceGoldSoft
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _groupBySource
                              ? AppColors.binanceGold
                              : AppColors.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.workspaces_outline,
                            size: 13,
                            color: _groupBySource
                                ? AppColors.binanceGold
                                : AppColors.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            s.groupBySource,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: _groupBySource
                                  ? AppColors.binanceGold
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (widget.isSyncing)
                SizedBox(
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

          // Source Filter Strip
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _SourceChip(
                  label: s.allSources,
                  color: AppColors.binanceGold,
                  selected: _sourceFilter == null,
                  onTap: () => setState(() {
                    _userOverrodeSource = true;
                    _sourceFilter = null;
                  }),
                ),
                for (final src in sources) ...[
                  const SizedBox(width: 6),
                  _SourceChip(
                    label: PriceSeriesKey.sourceLabel(src, isArabic: s.isArabic),
                    color: PriceSeriesKey.sourceColor(src),
                    selected: _sourceFilter == src,
                    onTap: () => setState(() {
                      _userOverrodeSource = true;
                      _sourceFilter = src;
                    }),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Category chips (hidden when Binance P2P source is active)
          if (!isP2pOnly) ...[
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
          ] else
            const SizedBox(height: 4),

          if (isP2pOnly)
            _buildP2pCardsGrid(s, widget.latestP2pSnapshot)
          else if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.currency_exchange_rounded,
                    size: 40,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.noLydollarDataYet,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ],
              ),
            )
          else if (_sourceFilter == null && _groupBySource)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.latestP2pSnapshot != null && _filter == null) ...[
                  _SourceSectionHeader(
                    source: PriceSeriesKey.binanceP2pSource,
                    count: 5,
                    isArabic: s.isArabic,
                  ),
                  const SizedBox(height: 8),
                  _buildP2pCardsGrid(s, widget.latestP2pSnapshot),
                  const SizedBox(height: 14),
                ],
                for (final src in sources.where((e) => e != PriceSeriesKey.binanceP2pSource)) ...[
                  Builder(
                    builder: (_) {
                      final items =
                          filtered.where((e) => e.latestSource == src).toList();
                      if (items.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _SourceSectionHeader(
                              source: src,
                              count: items.length,
                              isArabic: s.isArabic,
                            ),
                            const SizedBox(height: 8),
                            _buildGrid(s, items, passSourceFilter: true),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            )
          else
            _buildGrid(
              s,
              filtered,
              passSourceFilter: _sourceFilter != null,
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
                ? SizedBox(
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
    this.onPinChart,
  });

  final AppStrings strings;
  final LydollarAssetSummary summary;
  final VoidCallback onTap;
  final VoidCallback? onPinChart;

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
    final srcColor = PriceSeriesKey.sourceColor(summary.latestSource);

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
            Row(
              children: [
                Expanded(
                  child: Text(
                    summary.labelFor(isArabic: strings.isArabic),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                if (onPinChart != null)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: onPinChart,
                    child: Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        Icons.add_chart_rounded,
                        size: 15,
                        color: AppColors.binanceGold,
                      ),
                    ),
                  ),
              ],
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
                    style: TextStyle(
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
                  style: TextStyle(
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
                      color: srcColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: srcColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      LydollarRatePoint.sourceLabel(
                        summary.latestSource,
                        isArabic: strings.isArabic,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        color: srcColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  shortTime,
                  style: TextStyle(fontSize: 9.0, color: AppColors.textMuted),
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
              Icon(
                Icons.hub_rounded,
                size: 16,
                color: AppColors.binanceGold,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  strings.triangularIndexTitle,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (premiumSummary != null)
                Text(
                  strings.tapPremiumForChart,
                  style: TextStyle(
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
            style: TextStyle(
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
                style: TextStyle(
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
                  style: TextStyle(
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

class _SourceChip extends StatelessWidget {
  const _SourceChip({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.2) : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? color : AppColors.border,
          ),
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
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: selected ? color : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceSectionHeader extends StatelessWidget {
  const _SourceSectionHeader({
    required this.source,
    required this.count,
    required this.isArabic,
  });

  final String source;
  final int count;
  final bool isArabic;

  @override
  Widget build(BuildContext context) {
    final color = PriceSeriesKey.sourceColor(source);
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          PriceSeriesKey.sourceLabel(source, isArabic: isArabic),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '$count',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
