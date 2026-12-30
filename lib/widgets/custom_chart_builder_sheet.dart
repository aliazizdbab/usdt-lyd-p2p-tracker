import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/lydollar_models.dart';
import '../models/pinned_custom_chart.dart';
import '../models/price_series_key.dart';
import '../models/price_snapshot.dart';
import '../theme/app_theme.dart';
import 'custom_compare_chart_card.dart';

class CustomChartBuilderSheet extends StatefulWidget {
  const CustomChartBuilderSheet({
    super.key,
    required this.strings,
    required this.latestP2p,
    required this.combinedSummaries,
    required this.bySourceSummaries,
    this.existing,
    this.initialKeys,
  });

  final AppStrings strings;
  final PriceSnapshot? latestP2p;
  final List<LydollarAssetSummary> combinedSummaries;
  final List<LydollarAssetSummary> bySourceSummaries;
  final PinnedCustomChart? existing;
  final List<String>? initialKeys;

  @override
  State<CustomChartBuilderSheet> createState() =>
      _CustomChartBuilderSheetState();
}

class _CustomChartBuilderSheetState extends State<CustomChartBuilderSheet> {
  late final TextEditingController _titleCtrl;
  late List<String> _selectedKeys;
  late TimeframeFilter _timeframe;
  late bool _percentMode;
  late bool _overlapOnly;
  late bool _isPinned;
  String _activeSourceTab = PriceSeriesKey.binanceP2pSource;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _titleCtrl = TextEditingController(text: ex?.title ?? '');
    _selectedKeys = List<String>.from(
      ex?.seriesKeys ?? widget.initialKeys ?? const [],
    );
    _timeframe = ex?.timeframe ?? TimeframeFilter.d7;
    _percentMode = ex?.percentMode ?? false;
    _overlapOnly = ex?.overlapOnly ?? true;
    _isPinned = ex?.isPinned ?? true;

    if (_selectedKeys.isNotEmpty) {
      final firstParsed = PriceSeriesKey.parse(_selectedKeys.first);
      if (firstParsed.isP2p) {
        _activeSourceTab = PriceSeriesKey.binanceP2pSource;
      } else if (firstParsed.source != null) {
        _activeSourceTab = firstParsed.source!;
      } else {
        _activeSourceTab = 'all';
      }
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  void _toggleKey(String key) {
    setState(() {
      _error = null;
      if (_selectedKeys.contains(key)) {
        _selectedKeys.remove(key);
      } else if (_selectedKeys.length < CustomCompareChartCard.maxSeries) {
        _selectedKeys.add(key);
      } else {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                widget.strings.isArabic
                    ? 'الحد الأقصى ${CustomCompareChartCard.maxSeries} أسعار في الشارت الواحد'
                    : 'Maximum ${CustomCompareChartCard.maxSeries} series per chart',
              ),
            ),
          );
      }
    });
  }

  String _labelFor(String key) {
    final pool = widget.bySourceSummaries.isNotEmpty
        ? [...widget.bySourceSummaries, ...widget.combinedSummaries]
        : widget.combinedSummaries;
    return PriceSeriesKey.labelForKey(
      key,
      pool,
      isArabic: widget.strings.isArabic,
      includeSourceSuffix: true,
      compact: true,
    );
  }

  String _autoTitle() {
    if (_selectedKeys.isEmpty) return widget.strings.customCompareChartTitle;
    if (_selectedKeys.length == 1) return _labelFor(_selectedKeys.first);
    return _selectedKeys.take(2).map(_labelFor).join(' vs ');
  }

  void _save() {
    if (_selectedKeys.isEmpty) {
      setState(() => _error = widget.strings.selectAtLeastOnePrice);
      return;
    }
    final title = _titleCtrl.text.trim().isNotEmpty
        ? _titleCtrl.text.trim()
        : _autoTitle();
    final ex = widget.existing;
    final chart = PinnedCustomChart(
      id: ex?.id,
      title: title,
      seriesKeys: List<String>.from(_selectedKeys),
      timeframe: _timeframe,
      percentMode: _percentMode,
      overlapOnly: _overlapOnly,
      isPinned: _isPinned,
      sortOrder: ex?.sortOrder ?? 0,
      createdUtc: ex?.createdUtc ?? DateTime.now().toUtc(),
    );
    Navigator.pop(context, chart);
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
    final maxH = MediaQuery.of(context).size.height * 0.88;

    final sourceTabs = <String>[
      PriceSeriesKey.binanceP2pSource,
      PriceSeriesKey.notifLiveSource,
      PriceSeriesKey.lydollarSource,
      PriceSeriesKey.almashhadSource,
      PriceSeriesKey.dollar2daySource,
      PriceSeriesKey.derivedSource,
      'all',
    ];

    final activeLibyaList = _activeSourceTab == 'all'
        ? widget.combinedSummaries
        : widget.bySourceSummaries
            .where((e) => e.latestSource == _activeSourceTab)
            .toList();

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 10,
            bottom: 16 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.existing != null
                          ? s.editCustomChartTitle
                          : s.createCustomChartBtn,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                  ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 4),
                      TextField(
                        controller: _titleCtrl,
                        decoration: InputDecoration(
                          labelText: s.chartTitleLabel,
                          hintText: s.chartTitleHint,
                          prefixIcon: const Icon(Icons.title_rounded),
                          filled: true,
                          fillColor: AppColors.surfaceElevated,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Quick Presets
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: () {
                                setState(() {
                                  _selectedKeys = [
                                    'usd_cash@lydollar',
                                    'usd_cash@almashhad',
                                    'usd_cash@dollar2day',
                                    'p2p_buy',
                                  ];
                                  if (_titleCtrl.text.trim().isEmpty) {
                                    _titleCtrl.text = s.presetCashAcrossSources;
                                  }
                                  _error = null;
                                });
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.buyGreen,
                                side: BorderSide(
                                  color: AppColors.buyGreen.withValues(alpha: 0.6),
                                ),
                              ),
                              icon: const Icon(Icons.compare_rounded, size: 15),
                              label: Text(
                                s.presetCashAcrossSources,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () {
                                setState(() {
                                  _selectedKeys = [
                                    'p2p_buy',
                                    'p2p_sell',
                                    'usd_cash@lydollar',
                                    'usd_check@lydollar',
                                  ];
                                  if (_titleCtrl.text.trim().isEmpty) {
                                    _titleCtrl.text = s.presetP2pVsSources;
                                  }
                                  _error = null;
                                });
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.binanceGold,
                                side: BorderSide(
                                  color: AppColors.binanceGold.withValues(alpha: 0.6),
                                ),
                              ),
                              icon: const Icon(Icons.auto_graph_rounded, size: 15),
                              label: Text(
                                s.presetP2pVsSources,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Selected Series Preview Chips
                      if (_selectedKeys.isNotEmpty) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (var i = 0; i < _selectedKeys.length; i++)
                              Builder(
                                builder: (_) {
                                  final k = _selectedKeys[i];
                                  final c = CustomCompareChartCard.palette[
                                      i % CustomCompareChartCard.palette.length];
                                  return InputChip(
                                    label: Text(
                                      _labelFor(k),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: c,
                                      ),
                                    ),
                                    backgroundColor: c.withValues(alpha: 0.14),
                                    side: BorderSide(color: c.withValues(alpha: 0.5)),
                                    deleteIconColor: c,
                                    onDeleted: () => _toggleKey(k),
                                  );
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],

                      // Source Tabs
                      Text(
                        '${s.filterBySource} (${_selectedKeys.length}/${CustomCompareChartCard.maxSeries})',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final src in sourceTabs)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: 6),
                                child: ChoiceChip(
                                  label: Text(
                                    PriceSeriesKey.sourceLabel(
                                      src == 'all' ? null : src,
                                      isArabic: s.isArabic,
                                    ),
                                  ),
                                  selected: _activeSourceTab == src,
                                  selectedColor: PriceSeriesKey.sourceColor(
                                    src == 'all' ? null : src,
                                  ).withValues(alpha: 0.2),
                                  labelStyle: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: _activeSourceTab == src
                                        ? PriceSeriesKey.sourceColor(
                                            src == 'all' ? null : src,
                                          )
                                        : AppColors.textSecondary,
                                  ),
                                  onSelected: (_) =>
                                      setState(() => _activeSourceTab = src),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Source Items
                      if (_activeSourceTab == PriceSeriesKey.binanceP2pSource)
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: PriceSeriesKey.p2pKeys.map((key) {
                            final selected = _selectedKeys.contains(key);
                            final live = PriceSeriesKey.livePriceForKey(
                              key,
                              latestP2p: widget.latestP2p,
                            );
                            final pStr = live != null
                                ? ' (${live.toStringAsFixed(2)})'
                                : '';
                            return FilterChip(
                              label: Text(
                                '${PriceSeriesKey.p2pLabel(key, isArabic: s.isArabic)}$pStr',
                              ),
                              selected: selected,
                              selectedColor: AppColors.binanceGoldSoft,
                              checkmarkColor: AppColors.binanceGold,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? AppColors.binanceGold
                                    : AppColors.textPrimary,
                              ),
                              onSelected: (_) => _toggleKey(key),
                            );
                          }).toList(),
                        )
                      else if (activeLibyaList.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            s.noDataYet,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        )
                      else
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: activeLibyaList.map((item) {
                            final key = _activeSourceTab == 'all'
                                ? item.assetKey
                                : PriceSeriesKey.compose(
                                    item.assetKey,
                                    _activeSourceTab,
                                  );
                            final selected = _selectedKeys.contains(key);
                            final color = _activeSourceTab == 'all'
                                ? AppColors.infoBlue
                                : PriceSeriesKey.sourceColor(_activeSourceTab);
                            final priceStr = item.latestPrice.toStringAsFixed(
                              item.latestPrice >= 100 ? 0 : 2,
                            );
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
                              onSelected: (_) => _toggleKey(key),
                            );
                          }).toList(),
                        ),
                      const SizedBox(height: 14),

                      // Default Timeframe
                      Row(
                        children: [
                          for (final tf in TimeframeFilter.values) ...[
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => setState(() => _timeframe = tf),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: _timeframe == tf
                                        ? AppColors.binanceGold
                                        : AppColors.surfaceElevated,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    _tfLabel(tf),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: _timeframe == tf
                                          ? AppColors.background
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (tf != TimeframeFilter.all)
                              const SizedBox(width: 4),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Options
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        activeTrackColor: AppColors.binanceGold,
                        title: Text(
                          s.scalePercentMode,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        value: _percentMode,
                        onChanged: (v) => setState(() => _percentMode = v),
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        activeTrackColor: AppColors.buyGreen,
                        title: Text(
                          s.pinToHomeLabel,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        value: _isPinned,
                        onChanged: (v) => setState(() => _isPinned = v),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _error!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.sellRed,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.binanceGold,
                  foregroundColor: AppColors.background,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _save,
                icon: const Icon(Icons.push_pin_rounded, size: 18),
                label: Text(
                  s.save,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
