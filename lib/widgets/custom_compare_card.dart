import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/lydollar_models.dart';
import '../models/price_series_key.dart';
import '../models/price_snapshot.dart';
import '../screens/asset_detail_chart_screen.dart';
import '../theme/app_theme.dart';

class CustomCompareCard extends StatelessWidget {
  const CustomCompareCard({
    super.key,
    required this.strings,
    required this.latestP2p,
    required this.libyaSummaries,
    this.bySourceSummaries = const [],
    required this.pinnedKeys,
    required this.onKeysChanged,
  });

  final AppStrings strings;
  final PriceSnapshot? latestP2p;
  final List<LydollarAssetSummary> libyaSummaries;
  final List<LydollarAssetSummary> bySourceSummaries;
  final List<String> pinnedKeys;
  final ValueChanged<List<String>> onKeysChanged;

  static const List<String> p2pKeys = PriceSeriesKey.p2pKeys;

  LydollarAssetSummary? _findLibya(String rawKey) {
    final parsed = PriceSeriesKey.parse(rawKey);
    if (parsed.source != null) {
      for (final s in bySourceSummaries) {
        if (s.assetKey == parsed.assetKey && s.latestSource == parsed.source) {
          return s;
        }
      }
    }
    for (final s in libyaSummaries) {
      if (s.assetKey == parsed.assetKey) return s;
    }
    for (final s in bySourceSummaries) {
      if (s.assetKey == parsed.assetKey) return s;
    }
    return null;
  }

  void _removeKey(String key) {
    final next = pinnedKeys.where((k) => k != key).toList();
    onKeysChanged(next);
  }

  void _openCustomizeSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Directionality(
        textDirection: strings.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: _CustomizeCompareSheet(
          strings: strings,
          latestP2p: latestP2p,
          libyaSummaries: libyaSummaries,
          bySourceSummaries: bySourceSummaries,
          initialKeys: pinnedKeys,
          onKeysChanged: onKeysChanged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final lyd = s.isArabic ? 'د.ل' : 'LYD';
    final p2pBuyRef = latestP2p?.buyBestPrice ?? 0.0;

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
                Icons.compare_arrows_rounded,
                size: 18,
                color: AppColors.binanceGold,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.customCompareTitle,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _openCustomizeSheet(context),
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
          if (pinnedKeys.isEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _openCustomizeSheet(context),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  s.emptyCompareHint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 8.0;
                final tileWidth = (constraints.maxWidth - spacing) / 2;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: pinnedKeys.map((key) {
                    final tileData = _buildTileData(
                      key: key,
                      s: s,
                      lyd: lyd,
                      p2pBuyRef: p2pBuyRef,
                    );
                    if (tileData == null) {
                      return SizedBox(
                        width: tileWidth,
                        child: _CompareTile(
                          label: key,
                          value: '--',
                          unit: lyd,
                          accent: AppColors.textMuted,
                          onRemove: () => _removeKey(key),
                        ),
                      );
                    }
                    return SizedBox(
                      width: tileWidth,
                      child: _CompareTile(
                        label: tileData.label,
                        value: tileData.value,
                        unit: tileData.unit,
                        deltaText: tileData.deltaText,
                        sourceText: tileData.sourceText,
                        accent: tileData.accent,
                        onRemove: () => _removeKey(key),
                        onTap: tileData.summary == null
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => AssetDetailChartScreen(
                                      strings: s,
                                      summary: tileData.summary!,
                                      sourceFilter:
                                          PriceSeriesKey.parse(key).source,
                                    ),
                                  ),
                                );
                              },
                      ),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }

  _CompareTileData? _buildTileData({
    required String key,
    required AppStrings s,
    required String lyd,
    required double p2pBuyRef,
  }) {
    final p = latestP2p;
    switch (key) {
      case 'p2p_buy':
        return _CompareTileData(
          label: s.isArabic ? 'شراء P2P (أفضل)' : 'P2P Buy (Best)',
          value: p == null ? '--' : p.buyBestPrice.toStringAsFixed(2),
          unit: lyd,
          accent: AppColors.buyGreen,
          sourceText: 'Binance P2P',
        );
      case 'p2p_sell':
        return _CompareTileData(
          label: s.isArabic ? 'بيع P2P (أفضل)' : 'P2P Sell (Best)',
          value: p == null ? '--' : p.sellBestPrice.toStringAsFixed(2),
          unit: lyd,
          accent: AppColors.sellRed,
          sourceText: 'Binance P2P',
        );
      case 'p2p_buy_avg':
        return _CompareTileData(
          label: s.isArabic ? 'شراء P2P (متوسط 5)' : 'P2P Buy (Avg 5)',
          value: p == null ? '--' : p.buyAvgPrice.toStringAsFixed(2),
          unit: lyd,
          accent: AppColors.buyGreen,
          sourceText: 'Binance P2P',
        );
      case 'p2p_sell_avg':
        return _CompareTileData(
          label: s.isArabic ? 'بيع P2P (متوسط 5)' : 'P2P Sell (Avg 5)',
          value: p == null ? '--' : p.sellAvgPrice.toStringAsFixed(2),
          unit: lyd,
          accent: AppColors.sellRed,
          sourceText: 'Binance P2P',
        );
      case 'p2p_spread':
        return _CompareTileData(
          label: s.isArabic ? 'سبريد P2P' : 'P2P Spread',
          value: p == null ? '--' : p.spread.toStringAsFixed(2),
          unit: lyd,
          deltaText: p == null ? null : '${p.spreadPercent.toStringAsFixed(2)}%',
          accent: AppColors.binanceGold,
          sourceText: 'Binance P2P',
        );
    }

    final summary = _findLibya(key);
    if (summary == null) return null;

    String? deltaText;
    if (summary.unit == 'LYD' &&
        summary.latestPrice >= 3.0 &&
        summary.latestPrice <= 30.0 &&
        p2pBuyRef > 0) {
      final diff = summary.latestPrice - p2pBuyRef;
      final pct = (diff / p2pBuyRef) * 100.0;
      final sign = diff >= 0 ? '+' : '';
      deltaText = '$sign${diff.toStringAsFixed(2)} ($sign${pct.toStringAsFixed(1)}%)';
    }

    final parsedKey = PriceSeriesKey.parse(key);
    final accent = switch (parsedKey.assetKey) {
      'usd_cash' ||
      'usd_cash_tripoli' ||
      'usd_cash_benghazi' ||
      'usd_cash_zliten' =>
        AppColors.buyGreen,
      'usd_check' ||
      'usd_check_bcd' ||
      'usd_check_jumhouria' ||
      'usd_check_wahda' =>
        AppColors.infoBlue,
      'cbl_sell' || 'cbl_buy' => AppColors.sellRed,
      _ => AppColors.binanceGold,
    };

    return _CompareTileData(
      label: summary.labelFor(isArabic: s.isArabic),
      value: summary.latestPrice.toStringAsFixed(
        summary.latestPrice >= 100 ? 0 : 2,
      ),
      unit: summary.unit,
      deltaText: deltaText,
      sourceText: LydollarRatePoint.sourceLabel(
        parsedKey.source ?? summary.latestSource,
        isArabic: s.isArabic,
      ),
      accent: accent,
      summary: summary,
    );
  }
}

class _CompareTileData {
  const _CompareTileData({
    required this.label,
    required this.value,
    required this.unit,
    required this.accent,
    this.deltaText,
    this.sourceText,
    this.summary,
  });

  final String label;
  final String value;
  final String unit;
  final Color accent;
  final String? deltaText;
  final String? sourceText;
  final LydollarAssetSummary? summary;
}

class _CompareTile extends StatelessWidget {
  const _CompareTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.accent,
    required this.onRemove,
    this.deltaText,
    this.sourceText,
    this.onTap,
  });

  final String label;
  final String value;
  final String unit;
  final Color accent;
  final VoidCallback onRemove;
  final String? deltaText;
  final String? sourceText;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withValues(alpha: 0.32)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onRemove,
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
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
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 3),
                Text(
                  unit,
                  style: const TextStyle(
                    fontSize: 9.5,
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if (deltaText != null || sourceText != null) ...[
              const SizedBox(height: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (deltaText != null)
                    Flexible(
                      child: Text(
                        deltaText!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  if (sourceText != null)
                    Text(
                      sourceText!,
                      style: const TextStyle(
                        fontSize: 8.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CustomizeCompareSheet extends StatefulWidget {
  const _CustomizeCompareSheet({
    required this.strings,
    required this.latestP2p,
    required this.libyaSummaries,
    this.bySourceSummaries = const [],
    required this.initialKeys,
    required this.onKeysChanged,
  });

  final AppStrings strings;
  final PriceSnapshot? latestP2p;
  final List<LydollarAssetSummary> libyaSummaries;
  final List<LydollarAssetSummary> bySourceSummaries;
  final List<String> initialKeys;
  final ValueChanged<List<String>> onKeysChanged;

  @override
  State<_CustomizeCompareSheet> createState() => _CustomizeCompareSheetState();
}

class _CustomizeCompareSheetState extends State<_CustomizeCompareSheet> {
  late List<String> _selected;
  String? _activeSource;

  @override
  void initState() {
    super.initState();
    _selected = List<String>.from(widget.initialKeys);
  }

  void _toggle(String key) {
    setState(() {
      if (_selected.contains(key)) {
        _selected.remove(key);
      } else {
        _selected.add(key);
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
                          s.customizeSheetTitle,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.customizeSheetHint,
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
              Row(
                children: [
                  OutlinedButton(
                    onPressed: () => _applyPreset(const ['p2p_buy', 'p2p_sell']),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.buyGreen,
                      side: BorderSide(
                        color: AppColors.buyGreen.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      s.p2pOnlyResetBtn,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () =>
                        _applyPreset(AppSettings.defaultPinnedCompareKeys),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.binanceGold,
                      side: BorderSide(
                        color: AppColors.binanceGold.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      s.resetDefaultBtn,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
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
                      Text(
                        'Binance P2P',
                        style: const TextStyle(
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
                        s.isArabic
                            ? 'أسعار السوق الليبي (حسب المصدر)'
                            : 'Libya Market Rates (By Source)',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.infoBlue,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final src in <String?>[
                              null,
                              PriceSeriesKey.notifLiveSource,
                              PriceSeriesKey.lydollarSource,
                              PriceSeriesKey.almashhadSource,
                              PriceSeriesKey.dollar2daySource,
                              PriceSeriesKey.derivedSource,
                            ]) ...[
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: 6),
                                child: ChoiceChip(
                                  label: Text(
                                    PriceSeriesKey.sourceLabel(
                                      src,
                                      isArabic: s.isArabic,
                                    ),
                                  ),
                                  selected: _activeSource == src,
                                  selectedColor: PriceSeriesKey.sourceColor(src)
                                      .withValues(alpha: 0.2),
                                  labelStyle: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: _activeSource == src
                                        ? PriceSeriesKey.sourceColor(src)
                                        : AppColors.textSecondary,
                                  ),
                                  onSelected: (_) =>
                                      setState(() => _activeSource = src),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: (_activeSource == null
                                ? widget.libyaSummaries
                                : widget.bySourceSummaries
                                    .where((e) => e.latestSource == _activeSource)
                                    .toList())
                            .map((item) {
                          final key = _activeSource == null
                              ? item.assetKey
                              : PriceSeriesKey.compose(
                                  item.assetKey,
                                  _activeSource,
                                );
                          final selected = _selected.contains(key);
                          final priceStr = item.latestPrice.toStringAsFixed(
                            item.latestPrice >= 100 ? 0 : 2,
                          );
                          final color = _activeSource == null
                              ? AppColors.infoBlue
                              : PriceSeriesKey.sourceColor(_activeSource);
                          return FilterChip(
                            label: Text(
                              '${item.labelFor(isArabic: s.isArabic)} ($priceStr)',
                            ),
                            selected: selected,
                            selectedColor: color.withValues(alpha: 0.2),
                            checkmarkColor: color,
                            labelStyle: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: selected ? color : AppColors.textPrimary,
                            ),
                            onSelected: (_) => _toggle(key),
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
