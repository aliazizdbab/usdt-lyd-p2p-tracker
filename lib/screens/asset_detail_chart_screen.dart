import 'dart:convert';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/lydollar_models.dart';
import '../models/price_snapshot.dart';
import '../services/database_service.dart';
import '../theme/app_theme.dart';

class AssetDetailChartScreen extends StatefulWidget {
  const AssetDetailChartScreen({
    super.key,
    required this.strings,
    required this.summary,
  });

  final AppStrings strings;
  final LydollarAssetSummary summary;

  @override
  State<AssetDetailChartScreen> createState() => _AssetDetailChartScreenState();
}

class _AssetDetailChartScreenState extends State<AssetDetailChartScreen> {
  static String? _cachedLibJs;

  final DatabaseService _db = DatabaseService.instance;
  late final WebViewController _tvController;

  TimeframeFilter _timeframe = TimeframeFilter.all;
  bool _useTradingView = false;
  bool _tvCandles = false;
  bool _compareP2P = false;
  bool _tvPageReady = false;
  bool _tvLoading = true;
  bool _loading = true;

  List<LydollarRatePoint> _history = const [];
  List<PriceSnapshot> _p2pHistory = const [];

  bool get _canCompareP2P =>
      widget.summary.unit == 'LYD' &&
      widget.summary.category != LydollarCategory.metals;

  @override
  void initState() {
    super.initState();
    _tvController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0E131D))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _tvPageReady = true;
            if (mounted) setState(() => _tvLoading = false);
            _pushToTradingView();
          },
        ),
      );
    _loadData();
  }

  Future<void> _ensureTvHtml() async {
    _cachedLibJs ??= await rootBundle.loadString(
      'assets/js/lightweight-charts.standalone.production.js',
    );
    await _tvController.loadHtmlString(_buildHtml(_cachedLibJs!));
  }

  Future<void> _loadData() async {
    final results = await Future.wait([
      _db.getLydollarHistory(
        widget.summary.assetKey,
        timeframe: _timeframe,
        maxPoints: 600,
      ),
      if (_canCompareP2P)
        _db.getSnapshots(timeframe: _timeframe, maxPoints: 600)
      else
        Future.value(const <PriceSnapshot>[]),
    ]);

    if (!mounted) return;
    setState(() {
      _history = results[0] as List<LydollarRatePoint>;
      _p2pHistory = results[1] as List<PriceSnapshot>;
      _loading = false;
    });
    _pushToTradingView();
  }

  Future<void> _pushToTradingView() async {
    if (!_useTradingView || !_tvPageReady) return;
    final payload = {
      'title': widget.summary.labelFor(isArabic: widget.strings.isArabic),
      'unit': widget.summary.unit,
      'isRtl': widget.strings.isArabic,
      'candles': _tvCandles,
      'compareP2P': _compareP2P && _canCompareP2P,
      'points': _history
          .map(
            (e) => {
              't': (e.timestampUtc.millisecondsSinceEpoch ~/ 1000) + 7200,
              'v': e.price,
            },
          )
          .toList(),
      'p2p': _p2pHistory
          .map(
            (e) => {
              't': (e.timestampUtc.millisecondsSinceEpoch ~/ 1000) + 7200,
              'v': e.buyBestPrice,
            },
          )
          .toList(),
    };
    try {
      await _tvController.runJavaScript(
        'window.renderAssetChart(${jsonEncode(payload)});',
      );
    } catch (_) {}
  }

  String _tfLabel(TimeframeFilter tf) => tf == TimeframeFilter.all
      ? (widget.strings.isArabic ? 'الكل' : 'All')
      : switch (tf) {
          TimeframeFilter.h24 => '24H',
          TimeframeFilter.d7 => '7D',
          TimeframeFilter.d30 => '30D',
          _ => '1H',
        };

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final asset = widget.summary;
    final title = asset.labelFor(isArabic: s.isArabic);

    final vals = _history.map((e) => e.price).toList();
    final minV = vals.isNotEmpty ? vals.reduce(math.min) : asset.latestPrice;
    final maxV = vals.isNotEmpty ? vals.reduce(math.max) : asset.latestPrice;
    final avgV = vals.isNotEmpty
        ? vals.reduce((a, b) => a + b) / vals.length
        : asset.latestPrice;

    final deltaPct = asset.deltaPrevPercent;
    final isUp = (deltaPct ?? 0) >= 0;
    final deltaColor = isUp ? AppColors.buyGreen : AppColors.sellRed;

    return Directionality(
      textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
        ),
        body: _loading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.binanceGold),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                children: [
                  // Header Price Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              asset.latestPrice.toStringAsFixed(
                                asset.latestPrice >= 100 ? 0 : 2,
                              ),
                              style: const TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w900,
                                color: AppColors.binanceGold,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              asset.unit,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            if (deltaPct != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: deltaColor.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  '${isUp ? '▲ +' : '▼ '}${deltaPct.toStringAsFixed(2)}%',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: deltaColor,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _StatCol(
                              label: s.minLabel,
                              value: minV.toStringAsFixed(minV >= 100 ? 0 : 2),
                            ),
                            const SizedBox(width: 8),
                            _StatCol(
                              label: s.avgLabel,
                              value: avgV.toStringAsFixed(avgV >= 100 ? 0 : 2),
                            ),
                            const SizedBox(width: 8),
                            _StatCol(
                              label: s.maxLabel,
                              value: maxV.toStringAsFixed(maxV >= 100 ? 0 : 2),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Chart Mode Switcher (Classic vs TradingView Pro)
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _ModeTab(
                            label: s.chartModeClassic,
                            icon: Icons.show_chart_rounded,
                            selected: !_useTradingView,
                            onTap: () => setState(() => _useTradingView = false),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: _ModeTab(
                            label: s.chartModeTradingView,
                            icon: Icons.candlestick_chart_rounded,
                            selected: _useTradingView,
                            accentGold: true,
                            onTap: () {
                              setState(() => _useTradingView = true);
                              if (!_tvPageReady) _ensureTvHtml();
                              _pushToTradingView();
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Timeframes + P2P Overlay
                  Row(
                    children: [
                      for (final tf in [
                        TimeframeFilter.h24,
                        TimeframeFilter.d7,
                        TimeframeFilter.d30,
                        TimeframeFilter.all,
                      ])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2.5),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () {
                                setState(() => _timeframe = tf);
                                _loadData();
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _timeframe == tf
                                      ? AppColors.binanceGold.withValues(alpha: 0.2)
                                      : AppColors.surface,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _timeframe == tf
                                        ? AppColors.binanceGold
                                        : AppColors.border,
                                  ),
                                ),
                                child: Text(
                                  _tfLabel(tf),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: _timeframe == tf
                                        ? AppColors.binanceGold
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (_canCompareP2P)
                        FilterChip(
                          label: Text(s.compareWithP2P),
                          selected: _compareP2P,
                          selectedColor: AppColors.buyGreenSoft,
                          checkmarkColor: AppColors.buyGreen,
                          labelStyle: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _compareP2P
                                ? AppColors.buyGreen
                                : AppColors.textSecondary,
                          ),
                          onSelected: (v) {
                            setState(() => _compareP2P = v);
                            _pushToTradingView();
                          },
                        ),
                      if (_useTradingView)
                        FilterChip(
                          label: Text(_tvCandles ? s.tvCandles : s.tvArea),
                          selected: _tvCandles,
                          selectedColor: AppColors.binanceGoldSoft,
                          checkmarkColor: AppColors.binanceGold,
                          labelStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.binanceGold,
                          ),
                          onSelected: (v) {
                            setState(() => _tvCandles = v);
                            _pushToTradingView();
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Chart Box
                  Container(
                    height: 300,
                    padding: _useTradingView
                        ? EdgeInsets.zero
                        : const EdgeInsets.fromLTRB(10, 16, 10, 10),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: _history.isEmpty
                        ? Center(
                            child: Text(
                              s.noDataYet,
                              style: const TextStyle(color: AppColors.textMuted),
                            ),
                          )
                        : _useTradingView
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: Stack(
                                  children: [
                                    WebViewWidget(
                                      controller: _tvController,
                                      gestureRecognizers: <Factory<
                                          OneSequenceGestureRecognizer>>{
                                        Factory<OneSequenceGestureRecognizer>(
                                          () => EagerGestureRecognizer(),
                                        ),
                                      },
                                    ),
                                    if (_tvLoading)
                                      const Center(
                                        child: CircularProgressIndicator(
                                          color: AppColors.binanceGold,
                                        ),
                                      ),
                                  ],
                                ),
                              )
                            : _buildClassicChart(minV, maxV),
                  ),
                  const SizedBox(height: 16),

                  // History Table
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${s.historyTableTitle} (${_history.length})',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ..._history.reversed.take(30).map(
                          (pt) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  pt.timestampLibya.length >= 16
                                      ? pt.timestampLibya.substring(0, 16)
                                      : pt.timestampLibya,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                Text(
                                  '${pt.price.toStringAsFixed(pt.price >= 100 ? 0 : 2)} ${pt.unit}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildClassicChart(double minV, double maxV) {
    final spots = <FlSpot>[];
    for (var i = 0; i < _history.length; i++) {
      spots.add(FlSpot(i.toDouble(), _history[i].price));
    }

    final bars = <LineChartBarData>[
      LineChartBarData(
        spots: spots,
        isCurved: true,
        curveSmoothness: 0.22,
        color: AppColors.binanceGold,
        barWidth: 2.5,
        dotData: FlDotData(show: _history.length <= 18),
        belowBarData: BarAreaData(
          show: true,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.binanceGold.withValues(alpha: 0.25),
              AppColors.binanceGold.withValues(alpha: 0.01),
            ],
          ),
        ),
      ),
    ];

    var chartMinY = minV;
    var chartMaxY = maxV;

    if (_compareP2P && _canCompareP2P && _p2pHistory.isNotEmpty) {
      // Align P2P points linearly onto the same X domain for easy comparison
      final p2pSpots = <FlSpot>[];
      final count = _history.length;
      for (var i = 0; i < count; i++) {
        final targetTs = _history[i].timestampUtc;
        PriceSnapshot closest = _p2pHistory.first;
        var bestDiff =
            closest.timestampUtc.difference(targetTs).inSeconds.abs();
        for (final snap in _p2pHistory) {
          final d = snap.timestampUtc.difference(targetTs).inSeconds.abs();
          if (d < bestDiff) {
            bestDiff = d;
            closest = snap;
          }
        }
        p2pSpots.add(FlSpot(i.toDouble(), closest.buyBestPrice));
        chartMinY = math.min(chartMinY, closest.buyBestPrice);
        chartMaxY = math.max(chartMaxY, closest.buyBestPrice);
      }
      bars.add(
        LineChartBarData(
          spots: p2pSpots,
          isCurved: true,
          color: AppColors.buyGreen,
          barWidth: 2.0,
          dashArray: const [5, 4],
          dotData: const FlDotData(show: false),
        ),
      );
    }

    final range = (chartMaxY - chartMinY).abs();
    final pad = range < 0.05 ? 0.1 : range * 0.2;

    return LineChart(
      LineChartData(
        minY: math.max(0.0, chartMinY - pad),
        maxY: chartMaxY + pad,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: AppColors.border.withValues(alpha: 0.55),
            strokeWidth: 1,
            dashArray: const [4, 4],
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              interval: math.max(1.0, (_history.length / 4).ceilToDouble()),
              getTitlesWidget: (val, meta) {
                final idx = val.round();
                if (idx < 0 || idx >= _history.length) {
                  return const SizedBox.shrink();
                }
                final raw = _history[idx].timestampLibya;
                return Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    raw.length >= 10 ? raw.substring(5, 10) : raw,
                    style: const TextStyle(
                      fontSize: 9.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                );
              },
            ),
          ),
          rightTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 48,
              getTitlesWidget: (val, meta) {
                if (val == meta.min || val == meta.max) {
                  return const SizedBox.shrink();
                }
                return Text(
                  val.toStringAsFixed(val >= 100 ? 0 : 2),
                  style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                );
              },
            ),
          ),
        ),
        lineBarsData: bars,
      ),
    );
  }

  String _buildHtml(String js) {
    return '''<!DOCTYPE html>
<html><head><meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no"/>
<style>
  *{box-sizing:border-box;margin:0;padding:0;}
  html,body{width:100%;height:100%;overflow:hidden;background:#0E131D;color:#ECEFF4;font-family:-apple-system,sans-serif;touch-action:none;}
  .shell{display:flex;flex-direction:column;width:100%;height:100%;}
  #hud{flex:0 0 auto;background:#131926;border-bottom:1px solid #222C3E;padding:6px 10px;font-size:11px;}
  #cv{flex:1 1 auto;min-height:0;}
  .y{color:#F0B90B;font-weight:700;} .g{color:#0ECB81;font-weight:700;} .m{color:#8E9AAF;}
</style></head>
<body><div class="shell"><div id="hud"></div><div id="cv"></div></div>
<script>$js</script>
<script>
(function(){
  const cv=document.getElementById('cv');
  const hud=document.getElementById('hud');
  const chart=LightweightCharts.createChart(cv,{
    width:cv.clientWidth,height:cv.clientHeight,
    layout:{background:{type:'solid',color:'#0E131D'},textColor:'#8E9AAF',fontSize:11,attributionLogo:false},
    grid:{vertLines:{color:'rgba(38,48,66,.35)',style:1},horzLines:{color:'rgba(38,48,66,.35)',style:1}},
    rightPriceScale:{borderColor:'#222C3E',minimumWidth:54},
    timeScale:{borderColor:'#222C3E',timeVisible:true,secondsVisible:false,fixLeftEdge:true},
    handleScroll:{horzTouchDrag:true,vertTouchDrag:false,pressedMouseMove:true,mouseWheel:true},
    handleScale:{pinch:true,mouseWheel:true,axisPressedMouseMove:true},
  });
  let series=[];
  window.renderAssetChart=function(cfg){
    for(const s of series){try{chart.removeSeries(s);}catch(_){}}
    series=[];
    hud.setAttribute('dir',cfg.isRtl?'rtl':'ltr');
    const pts=(cfg.points||[]).map(p=>({time:Math.floor(p.t),value:Number(p.v)})).sort((a,b)=>a.time-b.time);
    const map=new Map();for(const p of pts)map.set(p.time,p);
    const clean=Array.from(map.values()).sort((a,b)=>a.time-b.time);
    if(!clean.length)return;
    const last=clean[clean.length-1];
    hud.innerHTML='<span class="y">'+cfg.title+'</span> • <span class="y">'+last.value.toFixed(last.value>=100?0:2)+' '+cfg.unit+'</span>'+(cfg.compareP2P?' • <span class="g">P2P USDT</span>':'');
    if(cfg.candles){
      const cs=[];let prev=null;
      for(const p of clean){
        const o=prev!==null?prev:p.value;
        cs.push({time:p.time,open:o,high:Math.max(o,p.value),low:Math.min(o,p.value),close:p.value});
        prev=p.value;
      }
      const s=chart.addCandlestickSeries({upColor:'#0ECB81',downColor:'#F6465D',borderUpColor:'#0ECB81',borderDownColor:'#F6465D',wickUpColor:'#0ECB81',wickDownColor:'#F6465D'});
      s.setData(cs);series.push(s);
    }else{
      const s=chart.addAreaSeries({lineColor:'#F0B90B',topColor:'rgba(240,185,11,.28)',bottomColor:'rgba(14,19,29,.02)',lineWidth:2.4});
      s.setData(clean);series.push(s);
    }
    if(cfg.compareP2P && Array.isArray(cfg.p2p) && cfg.p2p.length){
      const pm=new Map();for(const p of cfg.p2p)pm.set(Math.floor(p.t),{time:Math.floor(p.t),value:Number(p.v)});
      const pclean=Array.from(pm.values()).sort((a,b)=>a.time-b.time);
      const ps=chart.addLineSeries({color:'#0ECB81',lineWidth:2.0,lineStyle:2});
      ps.setData(pclean);series.push(ps);
    }
    chart.applyOptions({width:cv.clientWidth,height:cv.clientHeight});
    chart.timeScale().fitContent();
  };
  new ResizeObserver(()=>chart.applyOptions({width:cv.clientWidth,height:cv.clientHeight})).observe(cv);
})();
</script></body></html>''';
  }
}

class _StatCol extends StatelessWidget {
  const _StatCol({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.background.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Text(label, style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
            const SizedBox(height: 2),
            Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.accentGold = false,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final bool accentGold;

  @override
  Widget build(BuildContext context) {
    final bg = accentGold ? AppColors.binanceGold : AppColors.surfaceElevated;
    final fg = accentGold ? AppColors.background : AppColors.textPrimary;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? bg : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: selected ? fg : AppColors.textSecondary),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected ? fg : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
