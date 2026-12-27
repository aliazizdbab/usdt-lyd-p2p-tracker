import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/app_strings.dart';
import '../models/alert_rule.dart';
import '../models/app_settings.dart';
import '../models/chart_drawing.dart';
import '../models/price_snapshot.dart';
import '../services/chart_series_processor.dart';
import '../services/database_service.dart';
import '../theme/app_theme.dart';
import 'pro_chart_toolbar.dart';
import 'pro_tradingview_html.dart';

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
    this.initialShowEma = false,
    this.initialShowSpread = false,
    this.walletAvgBuyPrice,
    this.showWalletAvgBuy = false,
    this.onToggleWalletAvgBuy,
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
  final double? walletAvgBuyPrice;
  final bool showWalletAvgBuy;
  final VoidCallback? onToggleWalletAvgBuy;

  static const String chartKey = 'p2p_main';

  @override
  State<TradingViewChartCard> createState() => _TradingViewChartCardState();
}

class _TradingViewChartCardState extends State<TradingViewChartCard> {
  static String? _cachedLibJs;

  final DatabaseService _db = DatabaseService.instance;
  late final WebViewController _controller;

  late TvSideMode _sideMode;
  late TvStyleMode _styleMode;
  late bool _showSpread;
  late ProChartIndicators _indicators;
  DrawingTool _activeTool = DrawingTool.none;
  List<ChartDrawing> _drawings = const [];

  bool _pageReady = false;
  bool _loadingHtml = true;

  @override
  void initState() {
    super.initState();
    _sideMode = widget.initialSide;
    _styleMode = widget.initialStyle;
    _showSpread = widget.initialShowSpread;
    _indicators = ProChartIndicators(emaSma: widget.initialShowEma);

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0E131D))
      ..addJavaScriptChannel(
        'ChartBridge',
        onMessageReceived: (msg) => unawaited(_handleBridgeMessage(msg.message)),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _pageReady = true;
            if (mounted) setState(() => _loadingHtml = false);
            _pushDataToChart(autoFit: true);
            _pushDrawings();
          },
        ),
      );

    unawaited(_init());
  }

  Future<void> _init() async {
    _cachedLibJs ??= await rootBundle.loadString(
      'assets/js/lightweight-charts.standalone.production.js',
    );
    await Future.wait([
      _controller.loadHtmlString(buildProTradingViewHtml(_cachedLibJs!)),
      _loadDrawings(),
    ]);
  }

  @override
  void didUpdateWidget(covariant TradingViewChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshots != widget.snapshots ||
        oldWidget.timeframe != widget.timeframe ||
        oldWidget.metricMode != widget.metricMode ||
        oldWidget.strings.isArabic != widget.strings.isArabic) {
      _pushDataToChart(autoFit: oldWidget.timeframe != widget.timeframe);
    } else if (oldWidget.showWalletAvgBuy != widget.showWalletAvgBuy ||
        oldWidget.walletAvgBuyPrice != widget.walletAvgBuyPrice) {
      _pushDataToChart(autoFit: false);
    }
  }

  Future<void> _loadDrawings() async {
    final list = await _db.getChartDrawings(TradingViewChartCard.chartKey);
    if (!mounted) return;
    setState(() => _drawings = list);
    _pushDrawings();
  }

  Future<void> _pushDrawings() async {
    if (!_pageReady) return;
    final payload = _drawings
        .map(
          (d) => {
            'id': d.id,
            'tool': d.tool.name,
            'colorHex': d.colorHex,
            'text': d.text,
            'points': d.points.map((p) => p.toJson()).toList(),
          },
        )
        .toList();
    try {
      await _controller.runJavaScript(
        'window.setProDrawings(${jsonEncode(payload)});',
      );
    } catch (_) {}
  }

  Future<void> _handleBridgeMessage(String raw) async {
    try {
      final msg = jsonDecode(raw) as Map<String, dynamic>;
      final type = msg['type'] as String?;
      if (type == 'drawingCreated') {
        final toolName = (msg['tool'] as String?) ?? 'hline';
        final tool = DrawingTool.values.firstWhere(
          (e) => e.name == toolName,
          orElse: () => DrawingTool.hline,
        );
        final pts = ((msg['points'] as List?) ?? [])
            .whereType<Map>()
            .map((m) => ChartDrawingPoint.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        if (pts.isEmpty) return;
        await _db.insertChartDrawing(
          ChartDrawing(
            chartKey: TradingViewChartCard.chartKey,
            tool: tool,
            points: pts,
            colorHex: (msg['colorHex'] as String?) ?? tool.defaultColorHex,
            text: (msg['text'] as String?) ?? '',
            createdUtc: DateTime.now().toUtc(),
          ),
        );
        await _loadDrawings();
        if (mounted) {
          setState(() => _activeTool = DrawingTool.none);
          await _controller.runJavaScript("window.setProTool('none');");
        }
      } else if (type == 'requestNoteText' && mounted) {
        final text = await promptChartNoteDialog(context, widget.strings);
        if (text == null) return;
        final t = (msg['timeSec'] as num?)?.toInt() ?? 0;
        final p = (msg['price'] as num?)?.toDouble() ?? 0.0;
        await _db.insertChartDrawing(
          ChartDrawing(
            chartKey: TradingViewChartCard.chartKey,
            tool: DrawingTool.note,
            points: [ChartDrawingPoint(timeSec: t, price: p)],
            colorHex: DrawingTool.note.defaultColorHex,
            text: text,
            createdUtc: DateTime.now().toUtc(),
          ),
        );
        await _loadDrawings();
        if (mounted) {
          setState(() => _activeTool = DrawingTool.none);
          await _controller.runJavaScript("window.setProTool('none');");
        }
      }
    } catch (_) {}
  }

  double? get _lastHlinePrice {
    for (var i = _drawings.length - 1; i >= 0; i--) {
      if (_drawings[i].tool == DrawingTool.hline &&
          _drawings[i].points.isNotEmpty) {
        return _drawings[i].points.first.price;
      }
    }
    return null;
  }

  Future<void> _convertHlineToAlert(double price) async {
    final s = widget.strings;
    final last = widget.snapshots.isNotEmpty ? widget.snapshots.last : null;
    final isSell = _sideMode == TvSideMode.sell;
    final liveRef = last == null
        ? price
        : (isSell ? last.sellBestPrice : last.buyBestPrice);
    await _db.insertAlertRule(
      AlertRule(
        category: AlertCategory.priceTarget,
        metric: isSell ? AlertMetric.sellBest : AlertMetric.buyBest,
        condition: price >= liveRef ? AlertCondition.above : AlertCondition.below,
        threshold: double.parse(price.toStringAsFixed(2)),
        createdUtc: DateTime.now().toUtc(),
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            s.isArabic
                ? 'تم تحويل الخط إلى تنبيه عند ${price.toStringAsFixed(2)} د.ل'
                : 'Alert created at ${price.toStringAsFixed(2)} LYD',
          ),
        ),
      );
  }

  List<Map<String, dynamic>> _buildBucketedPoints() {
    if (widget.snapshots.isEmpty) return const [];
    final useBest = widget.metricMode == PriceMetricMode.best;
    final bucketSec = switch (widget.timeframe) {
      TimeframeFilter.h1 => 60,
      TimeframeFilter.h24 => 300,
      TimeframeFilter.d7 => 1800,
      TimeframeFilter.d30 => 7200,
      TimeframeFilter.all => 14400,
    };

    // Clean isolated spikes (like a single outlier ad jumping to 12.00)
    final cleanBuy = ChartSeriesProcessor.cleanSeries(
      [
        for (final s in widget.snapshots)
          TimedValue(
            timeSec: s.timestampUtc.millisecondsSinceEpoch ~/ 1000,
            value: useBest ? s.buyBestPrice : s.buyAvgPrice,
          ),
      ],
      filterOutliers: true,
    );
    final cleanSell = ChartSeriesProcessor.cleanSeries(
      [
        for (final s in widget.snapshots)
          TimedValue(
            timeSec: s.timestampUtc.millisecondsSinceEpoch ~/ 1000,
            value: useBest ? s.sellBestPrice : s.sellAvgPrice,
          ),
      ],
      filterOutliers: true,
    );
    final buyMap = <int, double>{for (final p in cleanBuy) p.timeSec: p.value};
    final sellMap = <int, double>{for (final p in cleanSell) p.timeSec: p.value};

    final buckets = <int, ({List<double> b, List<double> s})>{};
    double lastB = cleanBuy.isNotEmpty ? cleanBuy.first.value : 0.0;
    double lastS = cleanSell.isNotEmpty ? cleanSell.first.value : 0.0;

    for (final snap in widget.snapshots) {
      final rawSec = snap.timestampUtc.millisecondsSinceEpoch ~/ 1000;
      final bv = buyMap[rawSec];
      final sv = sellMap[rawSec];
      if (bv == null && sv == null) continue;
      if (bv != null) lastB = bv;
      if (sv != null) lastS = sv;
      final b = (rawSec ~/ bucketSec) * bucketSec;
      final entry = buckets.putIfAbsent(b, () => (b: <double>[], s: <double>[]));
      entry.b.add(lastB);
      entry.s.add(lastS);
    }

    final keys = buckets.keys.toList()..sort();
    return keys.map((t) {
      final pair = buckets[t]!;
      return {
        't': t,
        'bo': pair.b.first,
        'bh': pair.b.reduce(math.max),
        'bl': pair.b.reduce(math.min),
        'bc': pair.b.last,
        'so': pair.s.first,
        'sh': pair.s.reduce(math.max),
        'sl': pair.s.reduce(math.min),
        'sc': pair.s.last,
      };
    }).toList();
  }

  Future<void> _pushDataToChart({bool autoFit = false}) async {
    if (!_pageReady) return;
    final cfg = {
      'mode': 'p2p',
      'isRtl': widget.strings.isArabic,
      'title': 'USDT/LYD • Binance P2P',
      'unit': widget.strings.lyd,
      'side': _sideMode.name,
      'style': _styleMode.name,
      'showSpread': _showSpread,
      'autoFit': autoFit,
      'indicators': _indicators.toJsMap(),
      'labels': {
        'buy': widget.strings.tvBuy,
        'sell': widget.strings.tvSell,
        'vsLive': widget.strings.vsCurrentLabel,
      },
      if (widget.showWalletAvgBuy &&
          widget.walletAvgBuyPrice != null &&
          widget.walletAvgBuyPrice! > 0)
        'walletAvgBuy': {
          'price': widget.walletAvgBuyPrice,
          'label': widget.strings.walletAvgBuyShort,
        },
      'points': _buildBucketedPoints(),
    };
    try {
      await _controller.runJavaScript('window.setProChartData(${jsonEncode(cfg)});');
    } catch (_) {}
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
    final chartBox = Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0E131D),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          WebViewWidget(
            controller: _controller,
            gestureRecognizers: {
              Factory<OneSequenceGestureRecognizer>(
                () => EagerGestureRecognizer(),
              ),
            },
          ),
          if (_loadingHtml)
            const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.binanceGold,
              ),
            ),
        ],
      ),
    );

    final toolbar = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Side + Style + Spread toggles
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _Pill(
                label: s.tvBoth,
                selected: _sideMode == TvSideMode.both,
                color: AppColors.binanceGold,
                onTap: () {
                  setState(() => _sideMode = TvSideMode.both);
                  _pushDataToChart();
                },
              ),
              const SizedBox(width: 5),
              _Pill(
                label: s.tvBuy,
                selected: _sideMode == TvSideMode.buy,
                color: AppColors.buyGreen,
                onTap: () {
                  setState(() => _sideMode = TvSideMode.buy);
                  _pushDataToChart();
                },
              ),
              const SizedBox(width: 5),
              _Pill(
                label: s.tvSell,
                selected: _sideMode == TvSideMode.sell,
                color: AppColors.sellRed,
                onTap: () {
                  setState(() => _sideMode = TvSideMode.sell);
                  _pushDataToChart();
                },
              ),
              const SizedBox(width: 8),
              _Pill(
                label: s.tvCandles,
                selected: _styleMode == TvStyleMode.candles,
                color: AppColors.infoBlue,
                onTap: () {
                  setState(() {
                    _styleMode = TvStyleMode.candles;
                    if (_sideMode == TvSideMode.both) {
                      _sideMode = TvSideMode.buy;
                    }
                  });
                  _pushDataToChart();
                },
              ),
              const SizedBox(width: 5),
              _Pill(
                label: s.tvArea,
                selected: _styleMode == TvStyleMode.area,
                color: AppColors.infoBlue,
                onTap: () {
                  setState(() => _styleMode = TvStyleMode.area);
                  _pushDataToChart();
                },
              ),
              const SizedBox(width: 5),
              _Pill(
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
        const SizedBox(height: 6),
        // Timeframes
        Row(
          children: [
            for (final tf in TimeframeFilter.values) ...[
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => widget.onTimeframeChanged(tf),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: widget.timeframe == tf
                          ? AppColors.binanceGold
                          : AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _tfLabel(tf),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: widget.timeframe == tf
                            ? AppColors.background
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              if (tf != TimeframeFilter.all) const SizedBox(width: 4),
            ],
          ],
        ),
        const SizedBox(height: 6),
        ProChartToolbar(
          strings: s,
          activeTool: _activeTool,
          indicators: _indicators,
          hasDrawings: _drawings.isNotEmpty,
          lastHlinePrice: _lastHlinePrice,
          showWalletAvgBuy: widget.showWalletAvgBuy,
          walletAvgBuyPrice: widget.walletAvgBuyPrice,
          onToggleWalletAvgBuy: widget.onToggleWalletAvgBuy,
          onToolChanged: (tool) {
            setState(() => _activeTool = tool);
            unawaited(_controller.runJavaScript("window.setProTool('${tool.name}');"));
          },
          onIndicatorsChanged: (next) {
            setState(() => _indicators = next);
            _pushDataToChart(autoFit: false);
          },
          onUndo: () async {
            if (_drawings.isEmpty || _drawings.last.id == null) return;
            await _db.deleteChartDrawing(_drawings.last.id!);
            await _loadDrawings();
          },
          onClear: () async {
            await _db.clearChartDrawings(TradingViewChartCard.chartKey);
            await _loadDrawings();
          },
          onFit: () => unawaited(_controller.runJavaScript('window.fitProChart();')),
          onHlineToAlert: (p) => unawaited(_convertHlineToAlert(p)),
          onFullscreen: widget.onOpenFullscreen == null
              ? null
              : () => widget.onOpenFullscreen!(
                    _sideMode,
                    _styleMode,
                    _indicators.emaSma,
                    _showSpread,
                  ),
        ),
      ],
    );

    if (widget.isFullscreen) {
      return Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            toolbar,
            const SizedBox(height: 8),
            Expanded(child: chartBox),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.tvTitle,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          toolbar,
          const SizedBox(height: 8),
          SizedBox(
            height: (_indicators.rsi || _indicators.macd) ? 460 : 360,
            child: chartBox,
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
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
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.2) : AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? color : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: selected ? color : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
