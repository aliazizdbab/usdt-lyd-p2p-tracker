import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/price_snapshot.dart';
import '../theme/app_theme.dart';

enum TvSideMode { both, buy, sell }

enum TvStyleMode { candles, area }

class TradingViewChartCard extends StatefulWidget {
  const TradingViewChartCard({
    super.key,
    required this.strings,
    required this.snapshots,
    required this.timeframe,
    required this.metricMode,
    required this.onTimeframeChanged,
    required this.onMetricModeChanged,
    this.isFullscreen = false,
    this.onOpenFullscreen,
    this.initialSide = TvSideMode.both,
    this.initialStyle = TvStyleMode.candles,
    this.initialShowEma = true,
    this.initialShowSpread = true,
  });

  final AppStrings strings;
  final List<PriceSnapshot> snapshots;
  final TimeframeFilter timeframe;
  final PriceMetricMode metricMode;
  final ValueChanged<TimeframeFilter> onTimeframeChanged;
  final ValueChanged<PriceMetricMode> onMetricModeChanged;
  final bool isFullscreen;
  final void Function(
    TvSideMode side,
    TvStyleMode style,
    bool showEma,
    bool showSpread,
  )? onOpenFullscreen;
  final TvSideMode initialSide;
  final TvStyleMode initialStyle;
  final bool initialShowEma;
  final bool initialShowSpread;

  @override
  State<TradingViewChartCard> createState() => _TradingViewChartCardState();
}

class _TradingViewChartCardState extends State<TradingViewChartCard> {
  static String? _cachedLibJs;

  late final WebViewController _controller;
  late TvSideMode _sideMode;
  late TvStyleMode _styleMode;
  late bool _showEma;
  late bool _showSpread;

  bool _pageReady = false;
  bool _loadingHtml = true;

  @override
  void initState() {
    super.initState();
    _sideMode = widget.initialSide;
    _styleMode = widget.initialStyle;
    _showEma = widget.initialShowEma;
    _showSpread = widget.initialShowSpread;

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.surface)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _pageReady = true;
            if (mounted) {
              setState(() => _loadingHtml = false);
            }
            _pushDataToChart();
          },
        ),
      );

    _loadBundledChart();
  }

  Future<void> _loadBundledChart() async {
    _cachedLibJs ??= await rootBundle.loadString(
      'assets/js/lightweight-charts.standalone.production.js',
    );
    final html = _buildTradingViewHtml(_cachedLibJs!);
    await _controller.loadHtmlString(html);
  }

  @override
  void didUpdateWidget(covariant TradingViewChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshots != widget.snapshots ||
        oldWidget.timeframe != widget.timeframe ||
        oldWidget.metricMode != widget.metricMode ||
        oldWidget.strings.isArabic != widget.strings.isArabic) {
      _pushDataToChart();
    }
  }

  String _timeframeCode(TimeframeFilter tf) {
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
        return 'ALL';
    }
  }

  String _timeframeLabel(TimeframeFilter tf) {
    if (tf == TimeframeFilter.all) {
      return widget.strings.isArabic ? 'الكل' : 'All';
    }
    return _timeframeCode(tf);
  }

  Future<void> _pushDataToChart() async {
    if (!_pageReady) return;
    final payload = {
      'side': _sideMode.name,
      'style': _styleMode.name,
      'showEma': _showEma,
      'showSpread': _showSpread,
      'timeframe': _timeframeCode(widget.timeframe),
      'metric': widget.metricMode == PriceMetricMode.best ? 'best' : 'avg5',
      'lyd': widget.strings.lyd,
      'labels': {
        'buy': widget.strings.tvBuy,
        'sell': widget.strings.tvSell,
        'spread': widget.strings.tvSpreadHist,
        'ema': widget.strings.tvEma,
      },
      'points': widget.snapshots
          .map(
            (s) => {
              // Offset by +2h so TradingView UTC time axis displays Libya Time (UTC+2).
              't': (s.timestampUtc.millisecondsSinceEpoch ~/ 1000) + 7200,
              'bb': s.buyBestPrice,
              'ba': s.buyAvgPrice,
              'sb': s.sellBestPrice,
              'sa': s.sellAvgPrice,
              'sp': s.spread,
            },
          )
          .toList(),
    };

    final encoded = jsonEncode(payload);
    try {
      await _controller.runJavaScript('window.renderP2PChart($encoded);');
    } catch (_) {}
  }

  Future<void> _fitZoom() async {
    if (!_pageReady) return;
    try {
      await _controller.runJavaScript('window.fitP2PChart();');
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final hasData = widget.snapshots.isNotEmpty;

    double? minV;
    double? maxV;
    double? lastV;
    if (hasData) {
      final vals = widget.snapshots.map((snap) {
        if (_sideMode == TvSideMode.sell) {
          return widget.metricMode == PriceMetricMode.best
              ? snap.sellBestPrice
              : snap.sellAvgPrice;
        }
        return widget.metricMode == PriceMetricMode.best
            ? snap.buyBestPrice
            : snap.buyAvgPrice;
      }).toList();
      minV = vals.reduce(math.min);
      maxV = vals.reduce(math.max);
      lastV = vals.last;
    }

    final chartWidget = Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            color: const Color(0xFF10151F),
            child: WebViewWidget(
              controller: _controller,
              gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                Factory<OneSequenceGestureRecognizer>(
                  () => EagerGestureRecognizer(),
                ),
              },
            ),
          ),
        ),
        if (_loadingHtml)
          const Center(
            child: CircularProgressIndicator(
              color: AppColors.binanceGold,
              strokeWidth: 2.2,
            ),
          ),
        if (!_loadingHtml && !hasData)
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                s.noDataYet,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ),
          ),
      ],
    );

    if (widget.isFullscreen) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: _buildToolbar(s),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: chartWidget,
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.binanceGold.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.binanceGoldSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.candlestick_chart_rounded,
                  size: 18,
                  color: AppColors.binanceGold,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            s.tvTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.binanceGold,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'PRO',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: AppColors.background,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.tvSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: s.tvFitZoom,
                visualDensity: VisualDensity.compact,
                onPressed: _fitZoom,
                icon: const Icon(
                  Icons.fit_screen_rounded,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
              ),
              if (widget.onOpenFullscreen != null)
                IconButton(
                  tooltip: s.tvFullscreen,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => widget.onOpenFullscreen!(
                    _sideMode,
                    _styleMode,
                    _showEma,
                    _showSpread,
                  ),
                  icon: const Icon(
                    Icons.fullscreen_rounded,
                    size: 22,
                    color: AppColors.binanceGold,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _buildToolbar(s),
          if (hasData && minV != null && maxV != null && lastV != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                _MiniStat(
                  label: s.minLabel,
                  value: minV.toStringAsFixed(2),
                ),
                const SizedBox(width: 8),
                _MiniStat(
                  label: s.maxLabel,
                  value: maxV.toStringAsFixed(2),
                ),
                const SizedBox(width: 8),
                _MiniStat(
                  label: _sideMode == TvSideMode.sell ? s.tvSell : s.tvBuy,
                  value: '${lastV.toStringAsFixed(2)} ${s.lyd}',
                  highlight: true,
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 360,
            child: chartWidget,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.touch_app_rounded,
                size: 13,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  s.tvGestureHint,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(AppStrings s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Row 1: Side selector + Style selector (Candles vs Area) + Overlays
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _PillChip(
                label: s.tvBoth,
                selected: _sideMode == TvSideMode.both,
                color: AppColors.binanceGold,
                onTap: () {
                  setState(() => _sideMode = TvSideMode.both);
                  _pushDataToChart();
                },
              ),
              const SizedBox(width: 6),
              _PillChip(
                label: s.tvBuy,
                selected: _sideMode == TvSideMode.buy,
                color: AppColors.buyGreen,
                onTap: () {
                  setState(() => _sideMode = TvSideMode.buy);
                  _pushDataToChart();
                },
              ),
              const SizedBox(width: 6),
              _PillChip(
                label: s.tvSell,
                selected: _sideMode == TvSideMode.sell,
                color: AppColors.sellRed,
                onTap: () {
                  setState(() => _sideMode = TvSideMode.sell);
                  _pushDataToChart();
                },
              ),
              if (_sideMode != TvSideMode.both) ...[
                const SizedBox(width: 10),
                _PillChip(
                  label: s.tvCandles,
                  icon: Icons.candlestick_chart_rounded,
                  selected: _styleMode == TvStyleMode.candles,
                  color: AppColors.binanceGold,
                  onTap: () {
                    setState(() => _styleMode = TvStyleMode.candles);
                    _pushDataToChart();
                  },
                ),
                const SizedBox(width: 6),
                _PillChip(
                  label: s.tvArea,
                  icon: Icons.area_chart_rounded,
                  selected: _styleMode == TvStyleMode.area,
                  color: AppColors.binanceGold,
                  onTap: () {
                    setState(() => _styleMode = TvStyleMode.area);
                    _pushDataToChart();
                  },
                ),
              ],
              const SizedBox(width: 10),
              _PillChip(
                label: s.tvEma,
                selected: _showEma,
                color: const Color(0xFF38BDF8),
                onTap: () {
                  setState(() => _showEma = !_showEma);
                  _pushDataToChart();
                },
              ),
              const SizedBox(width: 6),
              _PillChip(
                label: s.tvSpreadHist,
                selected: _showSpread,
                color: AppColors.binanceGold,
                onTap: () {
                  setState(() => _showSpread = !_showSpread);
                  _pushDataToChart();
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Row 2: Timeframes + Best/Top-5 toggle
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: TimeframeFilter.values.map((tf) {
                    final selected = tf == widget.timeframe;
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 5),
                      child: _PillChip(
                        label: _timeframeLabel(tf),
                        selected: selected,
                        color: AppColors.binanceGold,
                        onTap: () => widget.onTimeframeChanged(tf),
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
                  _MiniToggle(
                    label: s.bestLabel,
                    selected: widget.metricMode == PriceMetricMode.best,
                    onTap: () => widget.onMetricModeChanged(PriceMetricMode.best),
                  ),
                  _MiniToggle(
                    label: s.avg5,
                    selected: widget.metricMode == PriceMetricMode.avg5,
                    onTap: () => widget.onMetricModeChanged(PriceMetricMode.avg5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _buildTradingViewHtml(String lightweightChartsJs) {
    return '''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no" />
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; }
  html, body {
    width: 100%;
    height: 100%;
    overflow: hidden;
    background: #10151F;
    color: #ECEFF4;
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    touch-action: none;
  }
  #chart-root {
    position: relative;
    width: 100%;
    height: 100%;
  }
  #legend {
    position: absolute;
    top: 8px;
    left: 10px;
    z-index: 10;
    pointer-events: none;
    background: rgba(16, 21, 31, 0.78);
    border: 1px solid rgba(38, 48, 66, 0.85);
    border-radius: 8px;
    padding: 5px 9px;
    font-size: 11px;
    line-height: 1.45;
    max-width: calc(100% - 76px);
    backdrop-filter: blur(4px);
  }
  .leg-title {
    font-weight: 700;
    color: #F0B90B;
    font-size: 11px;
    margin-bottom: 2px;
  }
  .leg-row {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
    font-variant-numeric: tabular-nums;
  }
  .g { color: #0ECB81; font-weight: 700; }
  .r { color: #F6465D; font-weight: 700; }
  .y { color: #F0B90B; font-weight: 700; }
  .b { color: #38BDF8; font-weight: 700; }
  .m { color: #8E9AAF; }
</style>
</head>
<body>
<div id="chart-root">
  <div id="legend"><div class="leg-title">USDT/LYD • Binance P2P</div></div>
</div>
<script>
$lightweightChartsJs
</script>
<script>
(function() {
  const container = document.getElementById('chart-root');
  const legendEl = document.getElementById('legend');

  const chart = LightweightCharts.createChart(container, {
    width: container.clientWidth,
    height: container.clientHeight,
    layout: {
      background: { type: 'solid', color: '#10151F' },
      textColor: '#8E9AAF',
      fontSize: 11,
    },
    grid: {
      vertLines: { color: 'rgba(38, 48, 66, 0.45)', style: 1 },
      horzLines: { color: 'rgba(38, 48, 66, 0.45)', style: 1 },
    },
    crosshair: {
      mode: LightweightCharts.CrosshairMode.Normal,
      vertLine: {
        color: 'rgba(240, 185, 11, 0.65)',
        width: 1,
        style: 2,
        labelBackgroundColor: '#F0B90B',
      },
      horzLine: {
        color: 'rgba(240, 185, 11, 0.65)',
        width: 1,
        style: 2,
        labelBackgroundColor: '#F0B90B',
      },
    },
    rightPriceScale: {
      borderColor: '#263042',
      scaleMargins: { top: 0.14, bottom: 0.24 },
    },
    timeScale: {
      borderColor: '#263042',
      timeVisible: true,
      secondsVisible: false,
      rightOffset: 4,
      barSpacing: 10,
      minBarSpacing: 3,
    },
    watermark: {
      visible: true,
      fontSize: 20,
      horzAlign: 'center',
      vertAlign: 'center',
      color: 'rgba(240, 185, 11, 0.08)',
      text: 'USDT/LYD • BINANCE P2P',
    },
    handleScroll: {
      mouseWheel: true,
      pressedMouseMove: true,
      horzTouchDrag: true,
      vertTouchDrag: false,
    },
    handleScale: {
      axisPressedMouseMove: true,
      mouseWheel: true,
      pinch: true,
    },
  });

  let activeSeries = [];
  let stateMeta = { lyd: 'LYD', labels: { buy: 'Buy', sell: 'Sell', spread: 'Spread', ema: 'EMA' } };
  let seriesRefs = {};
  let defaultLegendHtml = '';

  function clearSeries() {
    for (const s of activeSeries) {
      try { chart.removeSeries(s); } catch (_) {}
    }
    activeSeries = [];
    seriesRefs = {};
  }

  function pad2(n) { return String(n).padStart(2, '0'); }

  function formatLibyaTime(tsSec) {
    const d = new Date(tsSec * 1000);
    return pad2(d.getUTCMonth() + 1) + '/' + pad2(d.getUTCDate()) + ' ' +
           pad2(d.getUTCHours()) + ':' + pad2(d.getUTCMinutes());
  }

  function dedupAscending(items) {
    const map = new Map();
    for (const item of items) {
      if (item && Number.isFinite(item.time)) {
        map.set(Math.floor(item.time), item);
      }
    }
    const keys = Array.from(map.keys()).sort((a, b) => a - b);
    return keys.map(k => ({ ...map.get(k), time: k }));
  }

  function computeEma(lineData, period) {
    if (!lineData.length) return [];
    const k = 2 / (period + 1);
    const out = [];
    let prev = lineData[0].value;
    for (let i = 0; i < lineData.length; i++) {
      const val = i === 0 ? lineData[0].value : (lineData[i].value * k + prev * (1 - k));
      prev = val;
      out.push({ time: lineData[i].time, value: Number(val.toFixed(4)) });
    }
    return out;
  }

  function buildCandles(points, pickFn, timeframe) {
    if (!points.length) return [];
    let bucketSec = 600; // 10 min default
    if (timeframe === '1H') bucketSec = 300;
    else if (timeframe === '24H') bucketSec = 1800;
    else if (timeframe === '7D') bucketSec = 7200;
    else if (timeframe === '30D') bucketSec = 21600;
    else if (timeframe === 'ALL') bucketSec = 21600;

    // If few total points exist, keep fine granularity so every snapshot is visible
    if (points.length <= 40) {
      bucketSec = 60;
    }

    const buckets = new Map();
    for (const p of points) {
      const price = pickFn(p);
      if (!Number.isFinite(price)) continue;
      const bt = Math.floor(p.t / bucketSec) * bucketSec;
      let b = buckets.get(bt);
      if (!b) {
        b = { time: bt, open: price, high: price, low: price, close: price };
        buckets.set(bt, b);
      } else {
        b.high = Math.max(b.high, price);
        b.low = Math.min(b.low, price);
        b.close = price;
      }
    }

    const keys = Array.from(buckets.keys()).sort((a, b) => a - b);
    const candles = [];
    let prevClose = null;
    for (const k of keys) {
      const c = buckets.get(k);
      if (prevClose !== null && c.open === c.close && c.high === c.low) {
        c.open = prevClose;
        c.high = Math.max(c.high, c.open, c.close);
        c.low = Math.min(c.low, c.open, c.close);
      }
      prevClose = c.close;
      candles.push(c);
    }
    return candles;
  }

  function fmt(v) {
    return Number.isFinite(v) ? v.toFixed(2) : '--';
  }

  function buildLegendFromMap(timeSec, buyVal, sellVal, candleVal, emaVal, spreadVal) {
    const L = stateMeta.labels || {};
    const lyd = stateMeta.lyd || 'LYD';
    let parts = [];
    if (candleVal) {
      parts.push('<span class="m">O</span> <span class="y">' + fmt(candleVal.open) + '</span>');
      parts.push('<span class="m">H</span> <span class="g">' + fmt(candleVal.high) + '</span>');
      parts.push('<span class="m">L</span> <span class="r">' + fmt(candleVal.low) + '</span>');
      parts.push('<span class="m">C</span> <span class="y">' + fmt(candleVal.close) + '</span>');
    } else {
      if (Number.isFinite(buyVal)) {
        parts.push('<span class="m">' + (L.buy || 'Buy') + ':</span> <span class="g">' + fmt(buyVal) + ' ' + lyd + '</span>');
      }
      if (Number.isFinite(sellVal)) {
        parts.push('<span class="m">' + (L.sell || 'Sell') + ':</span> <span class="r">' + fmt(sellVal) + ' ' + lyd + '</span>');
      }
    }
    if (Number.isFinite(emaVal)) {
      parts.push('<span class="m">' + (L.ema || 'EMA') + ':</span> <span class="b">' + fmt(emaVal) + '</span>');
    }
    if (Number.isFinite(spreadVal)) {
      parts.push('<span class="m">' + (L.spread || 'Spread') + ':</span> <span class="y">' + fmt(spreadVal) + '</span>');
    }
    const timeLabel = Number.isFinite(timeSec) ? ' • ' + formatLibyaTime(timeSec) : '';
    return '<div class="leg-title">USDT/LYD • Binance P2P' + timeLabel + '</div>' +
           '<div class="leg-row">' + parts.join('') + '</div>';
  }

  chart.subscribeCrosshairMove((param) => {
    if (!param || !param.time || !param.seriesData || param.seriesData.size === 0) {
      if (defaultLegendHtml) legendEl.innerHTML = defaultLegendHtml;
      return;
    }
    const buyD = seriesRefs.buy ? param.seriesData.get(seriesRefs.buy) : null;
    const sellD = seriesRefs.sell ? param.seriesData.get(seriesRefs.sell) : null;
    const candleD = seriesRefs.candle ? param.seriesData.get(seriesRefs.candle) : null;
    const emaD = seriesRefs.ema ? param.seriesData.get(seriesRefs.ema) : null;
    const spreadD = seriesRefs.spread ? param.seriesData.get(seriesRefs.spread) : null;

    legendEl.innerHTML = buildLegendFromMap(
      Number(param.time),
      buyD ? buyD.value : NaN,
      sellD ? sellD.value : NaN,
      candleD || null,
      emaD ? emaD.value : NaN,
      spreadD ? spreadD.value : NaN
    );
  });

  window.renderP2PChart = function(cfg) {
    clearSeries();
    stateMeta = cfg || stateMeta;
    const points = Array.isArray(cfg.points) ? cfg.points : [];
    if (!points.length) {
      legendEl.innerHTML = '<div class="leg-title">USDT/LYD • Binance P2P</div>';
      return;
    }

    const useBest = cfg.metric !== 'avg5';
    const pickBuy = (p) => useBest ? p.bb : p.ba;
    const pickSell = (p) => useBest ? p.sb : p.sa;

    const buyLine = dedupAscending(points.map(p => ({ time: p.t, value: pickBuy(p) })));
    const sellLine = dedupAscending(points.map(p => ({ time: p.t, value: pickSell(p) })));
    const spreadHist = dedupAscending(points.map(p => ({
      time: p.t,
      value: Math.max(0, Number(p.sp || 0)),
      color: (p.sp || 0) >= 0 ? 'rgba(240, 185, 11, 0.42)' : 'rgba(246, 70, 93, 0.42)',
    })));

    let lastCandle = null;
    let emaBase = buyLine;

    if (cfg.side === 'both') {
      const buyS = chart.addAreaSeries({
        lineColor: '#0ECB81',
        topColor: 'rgba(14, 203, 129, 0.24)',
        bottomColor: 'rgba(14, 203, 129, 0.01)',
        lineWidth: 2.2,
        priceFormat: { type: 'price', precision: 2, minMove: 0.01 },
      });
      buyS.setData(buyLine);
      activeSeries.push(buyS);
      seriesRefs.buy = buyS;

      const sellS = chart.addAreaSeries({
        lineColor: '#F6465D',
        topColor: 'rgba(246, 70, 93, 0.16)',
        bottomColor: 'rgba(246, 70, 93, 0.01)',
        lineWidth: 2.2,
        priceFormat: { type: 'price', precision: 2, minMove: 0.01 },
      });
      sellS.setData(sellLine);
      activeSeries.push(sellS);
      seriesRefs.sell = sellS;
      emaBase = buyLine;
    } else {
      const isBuy = cfg.side === 'buy';
      const lineData = isBuy ? buyLine : sellLine;
      emaBase = lineData;
      const accent = isBuy ? '#0ECB81' : '#F6465D';

      if (cfg.style === 'candles') {
        const candles = buildCandles(points, isBuy ? pickBuy : pickSell, cfg.timeframe);
        const candleS = chart.addCandlestickSeries({
          upColor: '#0ECB81',
          downColor: '#F6465D',
          borderUpColor: '#0ECB81',
          borderDownColor: '#F6465D',
          wickUpColor: '#0ECB81',
          wickDownColor: '#F6465D',
          priceFormat: { type: 'price', precision: 2, minMove: 0.01 },
        });
        candleS.setData(candles);
        activeSeries.push(candleS);
        seriesRefs.candle = candleS;
        lastCandle = candles.length ? candles[candles.length - 1] : null;
      } else {
        const areaS = chart.addAreaSeries({
          lineColor: accent,
          topColor: isBuy ? 'rgba(14, 203, 129, 0.30)' : 'rgba(246, 70, 93, 0.30)',
          bottomColor: 'rgba(16, 21, 31, 0.01)',
          lineWidth: 2.4,
          priceFormat: { type: 'price', precision: 2, minMove: 0.01 },
        });
        areaS.setData(lineData);
        activeSeries.push(areaS);
        if (isBuy) seriesRefs.buy = areaS;
        else seriesRefs.sell = areaS;
      }
    }

    let lastEma = NaN;
    if (cfg.showEma && emaBase.length >= 2) {
      const emaData = computeEma(emaBase, 7);
      const emaS = chart.addLineSeries({
        color: '#38BDF8',
        lineWidth: 1.5,
        lineStyle: 0,
        crosshairMarkerVisible: false,
        priceLineVisible: false,
        lastValueVisible: false,
      });
      emaS.setData(emaData);
      activeSeries.push(emaS);
      seriesRefs.ema = emaS;
      lastEma = emaData[emaData.length - 1].value;
    }

    let lastSpread = NaN;
    if (cfg.showSpread && spreadHist.length) {
      const histS = chart.addHistogramSeries({
        priceScaleId: 'spread',
        priceFormat: { type: 'price', precision: 2, minMove: 0.01 },
        lastValueVisible: false,
        priceLineVisible: false,
      });
      chart.priceScale('spread').applyOptions({
        scaleMargins: { top: 0.80, bottom: 0.0 },
        visible: false,
      });
      histS.setData(spreadHist);
      activeSeries.push(histS);
      seriesRefs.spread = histS;
      lastSpread = spreadHist[spreadHist.length - 1].value;
    }

    const lastBuy = buyLine.length ? buyLine[buyLine.length - 1].value : NaN;
    const lastSell = sellLine.length ? sellLine[sellLine.length - 1].value : NaN;
    const lastTs = buyLine.length ? buyLine[buyLine.length - 1].time : NaN;

    defaultLegendHtml = buildLegendFromMap(
      lastTs,
      cfg.side === 'sell' ? NaN : lastBuy,
      cfg.side === 'buy' ? NaN : lastSell,
      lastCandle,
      lastEma,
      lastSpread
    );
    legendEl.innerHTML = defaultLegendHtml;

    chart.timeScale().fitContent();
  };

  window.fitP2PChart = function() {
    chart.timeScale().fitContent();
  };

  window.addEventListener('resize', () => {
    chart.applyOptions({
      width: container.clientWidth,
      height: container.clientHeight,
    });
  });
})();
</script>
</body>
</html>''';
  }
}

class _PillChip extends StatelessWidget {
  const _PillChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.2) : AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? color : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 13,
                color: selected ? color : AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: selected ? color : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniToggle extends StatelessWidget {
  const _MiniToggle({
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
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.binanceGold.withValues(alpha: 0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.binanceGold : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.background.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
            ),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: highlight ? AppColors.binanceGold : AppColors.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
