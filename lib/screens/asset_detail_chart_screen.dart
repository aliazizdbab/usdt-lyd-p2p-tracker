import 'dart:async';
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
import '../models/chart_drawing.dart';
import '../models/lydollar_models.dart';
import '../models/price_series_key.dart';
import '../models/price_snapshot.dart';
import '../models/wallet_transaction.dart';
import '../services/chart_series_processor.dart';
import '../services/database_service.dart';
import '../services/timezone_service.dart';
import '../services/wallet_calculator.dart';
import '../theme/app_theme.dart';
import '../widgets/pro_chart_toolbar.dart';
import '../widgets/pro_tradingview_html.dart';
import '../widgets/timezone_picker_sheet.dart';
import '../widgets/tradingview_chart_card.dart';
import '../widgets/tv_studio_left_rail.dart';
import 'pro_chart_fullscreen_screen.dart';

class AssetDetailChartScreen extends StatefulWidget {
  const AssetDetailChartScreen({
    super.key,
    required this.strings,
    required this.summary,
    this.sourceFilter,
    this.isFullscreen = false,
    this.onRotateToggle,
    this.initialTimeframe = TimeframeFilter.all,
    this.initialCompareP2P = false,
    this.initialStyle = TvStyleMode.candles,
    this.initialInterval = TvCandleInterval.h1,
  });

  final AppStrings strings;
  final LydollarAssetSummary summary;
  final String? sourceFilter;
  final bool isFullscreen;
  final VoidCallback? onRotateToggle;
  final TimeframeFilter initialTimeframe;
  final bool initialCompareP2P;
  final TvStyleMode initialStyle;
  final TvCandleInterval initialInterval;

  @override
  State<AssetDetailChartScreen> createState() => _AssetDetailChartScreenState();
}

class _AssetDetailChartScreenState extends State<AssetDetailChartScreen> {
  static String? _cachedLibJs;

  final DatabaseService _db = DatabaseService.instance;
  late final WebViewController _tvController;

  late TimeframeFilter _timeframe;
  late bool _compareP2P;
  late TvStyleMode _styleMode;
  late TvCandleInterval _interval;

  bool _useTradingView = true;
  bool _tvPageReady = false;
  bool _tvLoading = true;
  bool _loading = true;
  bool _showWalletAvgBuy = false;
  double? _walletAvgBuyPrice;

  DrawingTool _activeTool = DrawingTool.none;
  bool _magnetEnabled = false;
  ProChartIndicators _indicators = const ProChartIndicators();
  List<ChartDrawing> _drawings = const [];

  List<LydollarRatePoint> _history = const [];
  List<PriceSnapshot> _p2pHistory = const [];

  String get _chartKey => widget.sourceFilter != null && widget.sourceFilter!.isNotEmpty
      ? 'asset_${widget.summary.assetKey}_${widget.sourceFilter}'
      : 'asset_${widget.summary.assetKey}';

  bool get _canCompareP2P =>
      widget.summary.unit == 'LYD' &&
      widget.summary.category != LydollarCategory.metals;

  String get _fullTitle {
    final base = widget.summary.labelFor(isArabic: widget.strings.isArabic);
    final src = widget.sourceFilter;
    if (src != null && src.isNotEmpty) {
      return '$base • ${PriceSeriesKey.sourceLabel(src, isArabic: widget.strings.isArabic)}';
    }
    return base;
  }

  @override
  void initState() {
    super.initState();
    _timeframe = widget.initialTimeframe;
    _compareP2P = widget.initialCompareP2P;
    _styleMode = widget.initialStyle;
    _interval = widget.initialInterval;

    _tvController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF131722))
      ..addJavaScriptChannel(
        'ChartBridge',
        onMessageReceived: (msg) => unawaited(_handleBridgeMessage(msg.message)),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _tvPageReady = true;
            if (mounted) setState(() => _tvLoading = false);
            _pushToTradingView(autoFit: true);
            _pushDrawings();
          },
        ),
      );
    unawaited(_initAll());
  }

  Future<void> _initAll() async {
    await Future.wait([
      _ensureTvHtml(),
      _loadData(),
      _loadDrawings(),
    ]);
  }

  Future<void> _ensureTvHtml() async {
    _cachedLibJs ??= await rootBundle.loadString(
      'assets/js/lightweight-charts.standalone.production.js',
    );
    await _tvController.loadHtmlString(buildProTradingViewHtml(_cachedLibJs!));
  }

  Future<void> _loadDrawings() async {
    final list = await _db.getChartDrawings(_chartKey);
    if (!mounted) return;
    setState(() => _drawings = list);
    _pushDrawings();
  }

  Future<void> _pushDrawings() async {
    if (!_tvPageReady) return;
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
      await _tvController.runJavaScript(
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
            chartKey: _chartKey,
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
          await _tvController.runJavaScript("window.setProTool('none');");
        }
      } else if (type == 'requestNoteText' && mounted) {
        final text = await promptChartNoteDialog(context, widget.strings);
        if (text == null) return;
        final t = (msg['timeSec'] as num?)?.toInt() ?? 0;
        final p = (msg['price'] as num?)?.toDouble() ?? 0.0;
        await _db.insertChartDrawing(
          ChartDrawing(
            chartKey: _chartKey,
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
          await _tvController.runJavaScript("window.setProTool('none');");
        }
      } else if (type == 'drawingDeleted') {
        final id = (msg['id'] as num?)?.toInt();
        if (id != null) {
          await _db.deleteChartDrawing(id);
          await _loadDrawings();
        }
      } else if (type == 'drawingUpdated') {
        final id = (msg['id'] as num?)?.toInt();
        final colorHex = msg['colorHex'] as String?;
        if (id != null && colorHex != null) {
          await _db.updateChartDrawingColor(id, colorHex);
          await _loadDrawings();
        }
      } else if (type == 'openTimezonePicker' && mounted) {
        final cur = await AppSettings.load();
        if (!mounted) return;
        final picked = await showTimezonePickerSheet(
          context,
          strings: widget.strings,
          currentId: cur.timezoneId,
        );
        if (picked != null && picked != cur.timezoneId) {
          AppTimezone.setActive(picked);
          await cur.copyWith(timezoneId: picked).save();
          if (mounted) setState(() {});
          await _pushToTradingView(autoFit: false);
        }
      }
    } catch (_) {}
  }

  Future<void> _loadData({bool autoFit = false}) async {
    final results = await Future.wait([
      _db.getLydollarHistory(
        widget.summary.assetKey,
        source: widget.sourceFilter,
        timeframe: _timeframe,
        maxPoints: 800,
      ),
      if (_canCompareP2P)
        _db.getSnapshots(timeframe: _timeframe, maxPoints: 800)
      else
        Future.value(const <PriceSnapshot>[]),
      AppSettings.load(),
      if (_canCompareP2P)
        _db.getTransactions()
      else
        Future.value(const <WalletTransaction>[]),
    ]);

    if (!mounted) return;
    final p2pRows = results[1] as List<PriceSnapshot>;
    final loadedSettings = results[2] as AppSettings;
    final txs = results[3] as List<WalletTransaction>;
    final avgBuy = _canCompareP2P
        ? WalletCalculator.calculate(
            txs,
            p2pRows.isNotEmpty ? p2pRows.last.sellBestPrice : 0.0,
          ).avgCostLyd
        : 0.0;

    setState(() {
      _history = results[0] as List<LydollarRatePoint>;
      _p2pHistory = p2pRows;
      _showWalletAvgBuy = loadedSettings.showWalletAvgBuyLine;
      if (_loading && !widget.isFullscreen) {
        _useTradingView = loadedSettings.chartViewMode == ChartViewMode.tradingView;
      }
      _walletAvgBuyPrice = avgBuy > 0 ? avgBuy : null;
      _loading = false;
    });
    _pushToTradingView(autoFit: autoFit);
  }

  void _toggleWalletAvgBuy() {
    final next = !_showWalletAvgBuy;
    setState(() => _showWalletAvgBuy = next);
    unawaited(
      AppSettings.load().then(
        (cur) => cur.copyWith(showWalletAvgBuyLine: next).save(),
      ),
    );
    unawaited(_pushToTradingView(autoFit: false));
  }

  List<Map<String, dynamic>> _buildSingleAssetOhlc() {
    if (_history.isEmpty) return const [];
    final clean = ChartSeriesProcessor.cleanSeries(
      [
        for (final pt in _history)
          TimedValue(
            timeSec: pt.timestampUtc.millisecondsSinceEpoch ~/ 1000,
            value: pt.price,
          ),
      ],
      filterOutliers: true,
    );
    if (clean.isEmpty) return const [];

    final bucketSec = _interval.bucketSec;
    final buckets = <int, List<double>>{};
    for (final p in clean) {
      final b = (p.timeSec ~/ bucketSec) * bucketSec;
      buckets.putIfAbsent(b, () => []).add(p.value);
    }
    final keys = buckets.keys.toList()..sort();
    return keys.map((t) {
      final vals = buckets[t]!;
      final o = vals.first;
      final h = vals.reduce(math.max);
      final l = vals.reduce(math.min);
      final c = vals.last;
      return {
        't': t,
        'bo': o,
        'bh': h,
        'bl': l,
        'bc': c,
        'so': o,
        'sh': h,
        'sl': l,
        'sc': c,
      };
    }).toList();
  }

  Future<void> _pushToTradingView({bool autoFit = false}) async {
    if (!_useTradingView || !_tvPageReady) return;

    final singleAssetMode = !_compareP2P || !_canCompareP2P || _p2pHistory.isEmpty;

    if (singleAssetMode) {
      final pts = _buildSingleAssetOhlc();
      final payload = {
        'mode': 'p2p',
        'side': 'buy',
        'style': _styleMode.name,
        'showSpread': false,
        'title': _fullTitle,
        'unit': widget.summary.unit,
        'intervalLabel': _interval.label,
        'isRtl': widget.strings.isArabic,
        'isFullscreen': widget.isFullscreen,
        'tzOffsetSec': AppTimezone.activeOffsetSeconds,
        'tzLabel': AppTimezone.utcOffsetLabel(),
        'autoFit': autoFit,
        'indicators': _indicators.toJsMap(),
        'labels': {
          'buy': widget.summary.labelFor(isArabic: widget.strings.isArabic),
          'sell': widget.summary.labelFor(isArabic: widget.strings.isArabic),
          'vsLive': widget.strings.vsCurrentLabel,
        },
        if (_canCompareP2P &&
            _showWalletAvgBuy &&
            _walletAvgBuyPrice != null &&
            _walletAvgBuyPrice! > 0)
          'walletAvgBuy': {
            'price': _walletAvgBuyPrice,
            'label': widget.strings.walletAvgBuyShort,
          },
        'points': pts,
      };
      try {
        await _tvController.runJavaScript(
          'window.setProChartData(${jsonEncode(payload)});',
        );
      } catch (_) {}
      return;
    }

    final rawByKey = <String, List<TimedValue>>{
      widget.summary.assetKey: _history
          .map(
            (e) => TimedValue(
              timeSec: e.timestampUtc.millisecondsSinceEpoch ~/ 1000,
              value: e.price,
            ),
          )
          .toList(),
      'p2p_buy': _p2pHistory
          .map(
            (e) => TimedValue(
              timeSec: e.timestampUtc.millisecondsSinceEpoch ~/ 1000,
              value: e.buyBestPrice,
            ),
          )
          .toList(),
    };

    final processed = ChartSeriesProcessor.processMultiSeries(
      rawByKey: rawByKey,
      overlapOnly: false,
      percentMode: false,
      filterOutliers: true,
    );

    final seriesList = <Map<String, dynamic>>[];
    final mainProc = processed[widget.summary.assetKey];
    if (mainProc != null) {
      seriesList.add({
        'key': widget.summary.assetKey,
        'label': _fullTitle,
        'color': '#F0B90B',
        'solid': mainProc.solidPoints
            .map((p) => {'time': p.timeSec, 'value': p.value})
            .toList(),
        'dashed': mainProc.dashedSegments
            .map(
              (seg) =>
                  seg.map((p) => {'time': p.timeSec, 'value': p.value}).toList(),
            )
            .toList(),
      });
    }
    final p2pProc = processed['p2p_buy'];
    if (p2pProc != null) {
      seriesList.add({
        'key': 'p2p_buy',
        'label': widget.strings.isArabic ? 'شراء P2P' : 'P2P Buy',
        'color': '#0ECB81',
        'solid': p2pProc.solidPoints
            .map((p) => {'time': p.timeSec, 'value': p.value})
            .toList(),
        'dashed': p2pProc.dashedSegments
            .map(
              (seg) =>
                  seg.map((p) => {'time': p.timeSec, 'value': p.value}).toList(),
            )
            .toList(),
      });
    }

    final payload = {
      'mode': 'compare',
      'title': _fullTitle,
      'unit': widget.summary.unit,
      'isRtl': widget.strings.isArabic,
      'isFullscreen': widget.isFullscreen,
      'tzOffsetSec': AppTimezone.activeOffsetSeconds,
      'tzLabel': AppTimezone.utcOffsetLabel(),
      'autoFit': autoFit,
      'indicators': _indicators.toJsMap(),
      'labels': {
        'vsLive': widget.strings.vsCurrentLabel,
        'gap': widget.strings.isArabic ? 'الفرق' : 'Gap',
      },
      if (_canCompareP2P &&
          _showWalletAvgBuy &&
          _walletAvgBuyPrice != null &&
          _walletAvgBuyPrice! > 0)
        'walletAvgBuy': {
          'price': _walletAvgBuyPrice,
          'label': widget.strings.walletAvgBuyShort,
        },
      'series': seriesList,
    };
    try {
      await _tvController.runJavaScript(
        'window.setProChartData(${jsonEncode(payload)});',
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

  void _openFullscreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProChartFullscreenScreen(
          strings: widget.strings,
          title: _fullTitle,
          builder: (_, onRotate) => AssetDetailChartScreen(
            strings: widget.strings,
            summary: widget.summary,
            sourceFilter: widget.sourceFilter,
            isFullscreen: true,
            onRotateToggle: onRotate,
            initialTimeframe: _timeframe,
            initialCompareP2P: _compareP2P,
            initialStyle: _styleMode,
            initialInterval: _interval,
          ),
        ),
      ),
    );
  }

  Widget _buildIntervalAndStyleStrip(AppStrings s) {
    if (_compareP2P && _canCompareP2P) return const SizedBox.shrink();
    const intervals = [
      TvCandleInterval.m5,
      TvCandleInterval.m15,
      TvCandleInterval.m30,
      TvCandleInterval.h1,
      TvCandleInterval.h4,
      TvCandleInterval.d1,
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _StudioChip(
            label: s.styleCandles,
            selected: _styleMode == TvStyleMode.candles,
            color: AppColors.binanceGold,
            onTap: () {
              setState(() => _styleMode = TvStyleMode.candles);
              unawaited(_pushToTradingView(autoFit: false));
            },
          ),
          const SizedBox(width: 5),
          _StudioChip(
            label: s.styleLineArea,
            selected: _styleMode == TvStyleMode.area,
            color: AppColors.infoBlue,
            onTap: () {
              setState(() => _styleMode = TvStyleMode.area);
              unawaited(_pushToTradingView(autoFit: false));
            },
          ),
          const SizedBox(width: 10),
          for (final iv in intervals) ...[
            _StudioChip(
              label: iv.label,
              selected: _interval == iv,
              color: const Color(0xFF2962FF),
              onTap: () {
                if (_interval == iv) return;
                setState(() => _interval = iv);
                unawaited(_pushToTradingView(autoFit: true));
              },
            ),
            const SizedBox(width: 4),
          ],
        ],
      ),
    );
  }

  Widget _buildStudioCanvas() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF131722),
        borderRadius: BorderRadius.circular(widget.isFullscreen ? 10 : 16),
        border: Border.all(color: const Color(0xFF2A2E39)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          WebViewWidget(
            controller: _tvController,
            gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
              Factory<OneSequenceGestureRecognizer>(
                () => EagerGestureRecognizer(),
              ),
            },
          ),
          if (_tvLoading)
            const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.binanceGold,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final asset = widget.summary;
    final srcBadge = widget.sourceFilter ?? asset.latestSource;
    final srcColor = PriceSeriesKey.sourceColor(srcBadge);

    if (widget.isFullscreen) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final tf in [
                    TimeframeFilter.h24,
                    TimeframeFilter.d7,
                    TimeframeFilter.d30,
                    TimeframeFilter.all,
                  ]) ...[
                    _StudioChip(
                      label: _tfLabel(tf),
                      selected: _timeframe == tf,
                      color: AppColors.binanceGold,
                      onTap: () {
                        setState(() => _timeframe = tf);
                        unawaited(_loadData(autoFit: true));
                      },
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (_canCompareP2P) ...[
                    const SizedBox(width: 6),
                    _StudioChip(
                      label: s.compareWithP2P,
                      selected: _compareP2P,
                      color: AppColors.buyGreen,
                      onTap: () {
                        setState(() => _compareP2P = !_compareP2P);
                        unawaited(_pushToTradingView(autoFit: true));
                      },
                    ),
                  ],
                  const SizedBox(width: 8),
                  _buildIntervalAndStyleStrip(s),
                  const SizedBox(width: 8),
                  ProChartToolbar(
                    strings: s,
                    activeTool: _activeTool,
                    indicators: _indicators,
                    hasDrawings: _drawings.isNotEmpty,
                    lastHlinePrice: null,
                    showWalletAvgBuy: _canCompareP2P && _showWalletAvgBuy,
                    walletAvgBuyPrice:
                        _canCompareP2P ? _walletAvgBuyPrice : null,
                    onToggleWalletAvgBuy:
                        _canCompareP2P ? _toggleWalletAvgBuy : null,
                    magnetEnabled: _magnetEnabled,
                    onToggleMagnet: () {
                      setState(() => _magnetEnabled = !_magnetEnabled);
                      unawaited(
                        _tvController.runJavaScript(
                          'window.setProMagnet($_magnetEnabled);',
                        ),
                      );
                    },
                    onToolChanged: (tool) {
                      setState(() => _activeTool = tool);
                      unawaited(
                        _tvController.runJavaScript(
                          "window.setProTool('${tool.name}');",
                        ),
                      );
                    },
                    onIndicatorsChanged: (next) {
                      setState(() => _indicators = next);
                      unawaited(_pushToTradingView(autoFit: false));
                    },
                    onUndo: () async {
                      if (_drawings.isEmpty || _drawings.last.id == null) return;
                      await _db.deleteChartDrawing(_drawings.last.id!);
                      await _loadDrawings();
                    },
                    onClear: () async {
                      await _db.clearChartDrawings(_chartKey);
                      await _loadDrawings();
                    },
                    onFit: () => unawaited(
                      _tvController.runJavaScript('window.fitProChart();'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: Row(
                children: [
                  TradingViewStudioLeftRail(
                    activeTool: _activeTool,
                    magnetEnabled: _magnetEnabled,
                    hasDrawings: _drawings.isNotEmpty,
                    onToolChanged: (tool) {
                      setState(() => _activeTool = tool);
                      unawaited(
                        _tvController.runJavaScript(
                          "window.setProTool('${tool.name}');",
                        ),
                      );
                    },
                    onToggleMagnet: () {
                      setState(() => _magnetEnabled = !_magnetEnabled);
                      unawaited(
                        _tvController.runJavaScript(
                          'window.setProMagnet($_magnetEnabled);',
                        ),
                      );
                    },
                    onUndo: () async {
                      if (_drawings.isEmpty || _drawings.last.id == null) return;
                      await _db.deleteChartDrawing(_drawings.last.id!);
                      await _loadDrawings();
                    },
                    onClear: () async {
                      await _db.clearChartDrawings(_chartKey);
                      await _loadDrawings();
                    },
                    onRotateToggle: widget.onRotateToggle,
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: _buildStudioCanvas()),
                ],
              ),
            ),
          ],
        ),
      );
    }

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
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                asset.labelFor(isArabic: s.isArabic),
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
              ),
              Text(
                widget.sourceFilter != null
                    ? PriceSeriesKey.sourceLabel(
                        widget.sourceFilter,
                        isArabic: s.isArabic,
                      )
                    : PriceSeriesKey.sourceLabel(null, isArabic: s.isArabic),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: widget.sourceFilter != null
                      ? srcColor
                      : AppColors.textSecondary,
                ),
              ),
            ],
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

                  // Chart Mode Switcher (TradingView Studio vs Classic)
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
                              if (!_tvPageReady) unawaited(_ensureTvHtml());
                              unawaited(_pushToTradingView(autoFit: true));
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Timeframes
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
                                unawaited(_loadData(autoFit: true));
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

                  if (_useTradingView) ...[
                    _buildIntervalAndStyleStrip(s),
                    const SizedBox(height: 8),
                  ],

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
                            unawaited(_pushToTradingView(autoFit: true));
                          },
                        ),
                      if (_canCompareP2P && !_useTradingView)
                        FilterChip(
                          label: Text(
                            (_walletAvgBuyPrice ?? 0) > 0
                                ? '${s.walletAvgBuyShort} ${_walletAvgBuyPrice!.toStringAsFixed(2)}'
                                : s.walletAvgBuyShort,
                          ),
                          selected: _showWalletAvgBuy,
                          selectedColor: AppColors.buyGreenSoft,
                          checkmarkColor: AppColors.buyGreen,
                          labelStyle: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _showWalletAvgBuy
                                ? AppColors.buyGreen
                                : AppColors.textSecondary,
                          ),
                          onSelected: (_) => _toggleWalletAvgBuy(),
                        ),
                      if (_useTradingView)
                        ProChartToolbar(
                          strings: s,
                          activeTool: _activeTool,
                          indicators: _indicators,
                          hasDrawings: _drawings.isNotEmpty,
                          lastHlinePrice: null,
                          showWalletAvgBuy: _canCompareP2P && _showWalletAvgBuy,
                          walletAvgBuyPrice:
                              _canCompareP2P ? _walletAvgBuyPrice : null,
                          onToggleWalletAvgBuy:
                              _canCompareP2P ? _toggleWalletAvgBuy : null,
                          magnetEnabled: _magnetEnabled,
                          onToggleMagnet: () {
                            setState(() => _magnetEnabled = !_magnetEnabled);
                            unawaited(
                              _tvController.runJavaScript(
                                'window.setProMagnet($_magnetEnabled);',
                              ),
                            );
                          },
                          onToolChanged: (tool) {
                            setState(() => _activeTool = tool);
                            unawaited(
                              _tvController.runJavaScript(
                                "window.setProTool('${tool.name}');",
                              ),
                            );
                          },
                          onIndicatorsChanged: (next) {
                            setState(() => _indicators = next);
                            unawaited(_pushToTradingView(autoFit: false));
                          },
                          onUndo: () async {
                            if (_drawings.isEmpty || _drawings.last.id == null) {
                              return;
                            }
                            await _db.deleteChartDrawing(_drawings.last.id!);
                            await _loadDrawings();
                          },
                          onClear: () async {
                            await _db.clearChartDrawings(_chartKey);
                            await _loadDrawings();
                          },
                          onFit: () => unawaited(
                            _tvController.runJavaScript('window.fitProChart();'),
                          ),
                          onFullscreen: _openFullscreen,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Chart Box
                  Container(
                    height: _useTradingView
                        ? ((_indicators.rsi || _indicators.macd) ? 480 : 370)
                        : 320,
                    padding: _useTradingView
                        ? EdgeInsets.zero
                        : const EdgeInsets.fromLTRB(10, 16, 10, 10),
                    decoration: BoxDecoration(
                      color: _useTradingView
                          ? const Color(0xFF131722)
                          : AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _useTradingView
                            ? const Color(0xFF2A2E39)
                            : AppColors.border,
                      ),
                    ),
                    child: _history.isEmpty
                        ? Center(
                            child: Text(
                              s.noDataYet,
                              style: const TextStyle(color: AppColors.textMuted),
                            ),
                          )
                        : _useTradingView
                            ? _buildStudioCanvas()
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
                                Row(
                                  children: [
                                    Text(
                                      AppTimezone.formatDateTimeMin(pt.timestampUtc),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    if (widget.sourceFilter == null) ...[
                                      const SizedBox(width: 6),
                                      Text(
                                        PriceSeriesKey.sourceLabel(
                                          pt.source,
                                          isArabic: s.isArabic,
                                        ),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: PriceSeriesKey.sourceColor(pt.source),
                                        ),
                                      ),
                                    ],
                                  ],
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

    final avgBuy =
        (_canCompareP2P && _showWalletAvgBuy && (_walletAvgBuyPrice ?? 0) > 0)
            ? _walletAvgBuyPrice
            : null;
    if (avgBuy != null &&
        chartMaxY > 0 &&
        avgBuy >= chartMinY * 0.5 &&
        avgBuy <= chartMaxY * 2.0) {
      chartMinY = math.min(chartMinY, avgBuy);
      chartMaxY = math.max(chartMaxY, avgBuy);
    }

    final range = (chartMaxY - chartMinY).abs();
    final pad = range < 0.05 ? 0.1 : range * 0.2;

    return LineChart(
      LineChartData(
        minY: math.max(0.0, chartMinY - pad),
        maxY: chartMaxY + pad,
        extraLinesData: avgBuy != null
            ? ExtraLinesData(
                horizontalLines: [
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
                          ' ${widget.strings.walletAvgBuyShort}: ${avgBuy.toStringAsFixed(2)} ',
                    ),
                  ),
                ],
              )
            : null,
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
              reservedSize: 24,
              interval: math.max(1, _history.length / 4),
              getTitlesWidget: (v, _) {
                final idx = v.round();
                if (idx < 0 || idx >= _history.length) {
                  return const SizedBox.shrink();
                }
                final label = AppTimezone.formatShort(
                  _history[idx].timestampUtc,
                );
                return Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    label,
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
              getTitlesWidget: (v, _) => Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(2),
                  style: const TextStyle(
                    fontSize: 9.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.surfaceElevated,
            getTooltipItems: (touchedSpots) => touchedSpots.map((spot) {
              final idx = spot.x.round().clamp(0, _history.length - 1);
              final pt = _history[idx];
              final live = _history.last.price;
              final diff = spot.y - live;
              final pct = live > 0 ? (diff / live) * 100.0 : 0.0;
              final sign = diff >= 0 ? '+' : '';
              return LineTooltipItem(
                '${spot.y.toStringAsFixed(spot.y >= 100 ? 0 : 2)} ${pt.unit}\n'
                '${AppTimezone.formatDayTime(pt.timestampUtc)}\n'
                '${widget.strings.vsCurrentLabel}: $sign${diff.toStringAsFixed(2)} ($sign${pct.toStringAsFixed(2)}%)',
                TextStyle(
                  color: spot.barIndex == 0
                      ? AppColors.binanceGold
                      : AppColors.buyGreen,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              );
            }).toList(),
          ),
        ),
        lineBarsData: bars,
      ),
    );
  }
}

class _StudioChip extends StatelessWidget {
  const _StudioChip({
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

class _StatCol extends StatelessWidget {
  const _StatCol({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.background.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
            ),
            const SizedBox(height: 2),
            Text(
              value,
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
    final bg = selected
        ? (accentGold ? AppColors.binanceGold : AppColors.surfaceElevated)
        : Colors.transparent;
    final fg = selected
        ? (accentGold ? AppColors.background : AppColors.textPrimary)
        : AppColors.textSecondary;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
