import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/app_strings.dart';
import '../models/alert_rule.dart';
import '../models/app_settings.dart';
import '../models/chart_drawing.dart';
import '../models/lydollar_models.dart';
import '../models/price_snapshot.dart';
import '../screens/pro_chart_fullscreen_screen.dart';
import '../services/chart_series_processor.dart';
import '../services/database_service.dart';
import '../services/timezone_service.dart';
import '../theme/app_theme.dart';
import 'custom_compare_card.dart';
import 'pro_chart_toolbar.dart';
import 'pro_tradingview_html.dart';

class CustomCompareChartCard extends StatefulWidget {
  const CustomCompareChartCard({
    super.key,
    required this.strings,
    required this.latestP2p,
    required this.libyaSummaries,
    required this.selectedKeys,
    required this.onKeysChanged,
    required this.dataVersion,
    this.isFullscreen = false,
    this.walletAvgBuyPrice,
    this.showWalletAvgBuy = false,
    this.onToggleWalletAvgBuy,
    this.tzOffsetSeconds,
    this.tzLabel,
    this.onOpenTimezonePicker,
  });

  final AppStrings strings;
  final PriceSnapshot? latestP2p;
  final List<LydollarAssetSummary> libyaSummaries;
  final List<String> selectedKeys;
  final ValueChanged<List<String>> onKeysChanged;
  final int dataVersion;
  final bool isFullscreen;
  final double? walletAvgBuyPrice;
  final bool showWalletAvgBuy;
  final VoidCallback? onToggleWalletAvgBuy;
  final int? tzOffsetSeconds;
  final String? tzLabel;
  final VoidCallback? onOpenTimezonePicker;

  static const int maxSeries = 6;
  static const String chartKey = 'custom_compare';

  static const List<Color> palette = [
    AppColors.buyGreen,
    AppColors.sellRed,
    AppColors.binanceGold,
    AppColors.infoBlue,
    Color(0xFFA855F7),
    Color(0xFF14B8A6),
  ];

  static String _colorHex(Color c) => switch (c) {
        AppColors.buyGreen => '#0ECB81',
        AppColors.sellRed => '#F6465D',
        AppColors.binanceGold => '#F0B90B',
        AppColors.infoBlue => '#3B82F6',
        _ => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
      };

  /// Kept for backward-compatible unit tests.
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
  static String? _cachedLibJs;

  final DatabaseService _db = DatabaseService.instance;
  late final WebViewController _controller;

  TimeframeFilter _timeframe = TimeframeFilter.d7;
  bool _percentMode = false;
  bool _overlapOnly = true;
  bool _pageReady = false;
  bool _loadingHtml = true;

  DrawingTool _activeTool = DrawingTool.none;
  bool _magnetEnabled = false;
  ProChartIndicators _indicators = const ProChartIndicators();
  List<ChartDrawing> _drawings = const [];
  Map<String, List<TimedValue>> _rawByKey = const {};

  @override
  void initState() {
    super.initState();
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
            _pushToChart(autoFit: true);
            _pushDrawings();
          },
        ),
      );
    unawaited(_initAll());
  }

  Future<void> _initAll() async {
    _cachedLibJs ??= await rootBundle.loadString(
      'assets/js/lightweight-charts.standalone.production.js',
    );
    await Future.wait([
      _controller.loadHtmlString(buildProTradingViewHtml(_cachedLibJs!)),
      _loadData(),
      _loadDrawings(),
    ]);
  }

  @override
  void didUpdateWidget(covariant CustomCompareChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final keysChanged = !_listEquals(oldWidget.selectedKeys, widget.selectedKeys);
    final versionChanged = oldWidget.dataVersion != widget.dataVersion;
    if (keysChanged || versionChanged) {
      unawaited(_loadData(autoFit: keysChanged));
    } else if (oldWidget.showWalletAvgBuy != widget.showWalletAvgBuy ||
        oldWidget.walletAvgBuyPrice != widget.walletAvgBuyPrice ||
        oldWidget.tzOffsetSeconds != widget.tzOffsetSeconds ||
        oldWidget.tzLabel != widget.tzLabel) {
      unawaited(_pushToChart(autoFit: false));
    }
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _loadDrawings() async {
    final list = await _db.getChartDrawings(CustomCompareChartCard.chartKey);
    if (!mounted) return;
    setState(() => _drawings = list);
    _pushDrawings();
  }

  Future<void> _loadData({bool autoFit = false}) async {
    final keys = widget.selectedKeys;
    if (keys.isEmpty) {
      if (mounted) setState(() => _rawByKey = const {});
      _pushToChart(autoFit: autoFit);
      return;
    }

    final needsP2p = keys.any(CustomCompareCard.p2pKeys.contains);
    final libyaKeys =
        keys.where((k) => !CustomCompareCard.p2pKeys.contains(k)).toList();

    final nextRaw = <String, List<TimedValue>>{};

    if (needsP2p) {
      try {
        final snaps = await _db.getSnapshots(
          timeframe: _timeframe,
          maxPoints: 400,
        );
        for (final k in keys) {
          if (!CustomCompareCard.p2pKeys.contains(k)) continue;
          final pts = <TimedValue>[];
          for (final s in snaps) {
            final y = switch (k) {
              'p2p_buy' => s.buyBestPrice,
              'p2p_sell' => s.sellBestPrice,
              'p2p_buy_avg' => s.buyAvgPrice,
              'p2p_sell_avg' => s.sellAvgPrice,
              'p2p_spread' => s.spread,
              _ => s.buyBestPrice,
            };
            pts.add(
              TimedValue(
                timeSec: s.timestampUtc.millisecondsSinceEpoch ~/ 1000,
                value: y,
              ),
            );
          }
          if (pts.isNotEmpty) nextRaw[k] = pts;
        }
      } catch (_) {}
    }

    await Future.wait(
      libyaKeys.map((k) async {
        try {
          final hist = await _db.getLydollarHistory(
            k,
            timeframe: _timeframe,
            maxPoints: 400,
          );
          if (hist.isNotEmpty) {
            nextRaw[k] = hist
                .map(
                  (p) => TimedValue(
                    timeSec: p.timestampUtc.millisecondsSinceEpoch ~/ 1000,
                    value: p.price,
                  ),
                )
                .toList();
          }
        } catch (_) {}
      }),
    );

    if (!mounted) return;
    setState(() => _rawByKey = nextRaw);
    _pushToChart(autoFit: autoFit);
  }

  Future<void> _pushToChart({bool autoFit = false}) async {
    if (!_pageReady) return;
    final processed = ChartSeriesProcessor.processMultiSeries(
      rawByKey: _rawByKey,
      overlapOnly: _overlapOnly,
      percentMode: _percentMode,
      filterOutliers: true,
    );

    final seriesPayload = <Map<String, dynamic>>[];
    for (var i = 0; i < widget.selectedKeys.length; i++) {
      final key = widget.selectedKeys[i];
      final proc = processed[key];
      if (proc == null) continue;
      final color = CustomCompareChartCard.palette[i % CustomCompareChartCard.palette.length];
      seriesPayload.add({
        'key': key,
        'label': _labelForKey(key),
        'color': CustomCompareChartCard._colorHex(color),
        'solid': proc.solidPoints
            .map((p) => {'time': p.timeSec, 'value': p.value})
            .toList(),
        'dashed': proc.dashedSegments
            .map(
              (seg) => seg
                  .map((p) => {'time': p.timeSec, 'value': p.value})
                  .toList(),
            )
            .toList(),
      });
    }

    final cfg = {
      'mode': 'compare',
      'isRtl': widget.strings.isArabic,
      'isFullscreen': widget.isFullscreen,
      'title': widget.strings.customCompareChartTitle,
      'unit': _percentMode ? '%' : (widget.strings.isArabic ? 'د.ل' : 'LYD'),
      'tzOffsetSec': widget.tzOffsetSeconds ?? AppTimezone.activeOffsetSeconds,
      'tzLabel': widget.tzLabel ?? AppTimezone.utcOffsetLabel(),
      'percentMode': _percentMode,
      'autoFit': autoFit,
      'indicators': _indicators.toJsMap(),
      'labels': {
        'vsLive': widget.strings.vsCurrentLabel,
        'gap': widget.strings.isArabic ? 'الفرق' : 'Gap',
      },
      if (widget.showWalletAvgBuy &&
          !_percentMode &&
          widget.walletAvgBuyPrice != null &&
          widget.walletAvgBuyPrice! > 0)
        'walletAvgBuy': {
          'price': widget.walletAvgBuyPrice,
          'label': widget.strings.walletAvgBuyShort,
        },
      'series': seriesPayload,
    };

    try {
      await _controller.runJavaScript(
        'window.setProChartData(${jsonEncode(cfg)});',
      );
    } catch (_) {}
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
        final drawing = ChartDrawing(
          chartKey: CustomCompareChartCard.chartKey,
          tool: tool,
          points: pts,
          colorHex: (msg['colorHex'] as String?) ?? tool.defaultColorHex,
          text: (msg['text'] as String?) ?? '',
          createdUtc: DateTime.now().toUtc(),
        );
        await _db.insertChartDrawing(drawing);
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
            chartKey: CustomCompareChartCard.chartKey,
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
      } else if (type == 'openTimezonePicker') {
        widget.onOpenTimezonePicker?.call();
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
    final liveBuy = widget.latestP2p?.buyBestPrice ?? price;
    final rule = AlertRule(
      category: AlertCategory.priceTarget,
      metric: AlertMetric.buyBest,
      condition: price >= liveBuy ? AlertCondition.above : AlertCondition.below,
      threshold: double.parse(price.toStringAsFixed(2)),
      createdUtc: DateTime.now().toUtc(),
    );
    await _db.insertAlertRule(rule);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            s.isArabic
                ? 'تم إنشاء تنبيه عند ${price.toStringAsFixed(2)} د.ل'
                : 'Alert created at ${price.toStringAsFixed(2)} LYD',
          ),
        ),
      );
  }

  void _setTool(DrawingTool tool) {
    setState(() => _activeTool = tool);
    unawaited(_controller.runJavaScript("window.setProTool('${tool.name}');"));
  }

  Future<void> _undoDrawing() async {
    if (_drawings.isEmpty || _drawings.last.id == null) return;
    await _db.deleteChartDrawing(_drawings.last.id!);
    await _loadDrawings();
  }

  Future<void> _clearDrawings() async {
    await _db.clearChartDrawings(CustomCompareChartCard.chartKey);
    await _loadDrawings();
  }

  void _openFullscreen() {
    var fsShowAvgBuy = widget.showWalletAvgBuy;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProChartFullscreenScreen(
          strings: widget.strings,
          title: widget.strings.customCompareChartTitle,
          child: StatefulBuilder(
            builder: (_, setFsState) => CustomCompareChartCard(
              strings: widget.strings,
              latestP2p: widget.latestP2p,
              libyaSummaries: widget.libyaSummaries,
              selectedKeys: widget.selectedKeys,
              onKeysChanged: widget.onKeysChanged,
              dataVersion: widget.dataVersion,
              isFullscreen: true,
              walletAvgBuyPrice: widget.walletAvgBuyPrice,
              showWalletAvgBuy: fsShowAvgBuy,
              tzOffsetSeconds: widget.tzOffsetSeconds,
              tzLabel: widget.tzLabel,
              onOpenTimezonePicker: widget.onOpenTimezonePicker,
              onToggleWalletAvgBuy: widget.onToggleWalletAvgBuy == null
                  ? null
                  : () {
                      setFsState(() => fsShowAvgBuy = !fsShowAvgBuy);
                      widget.onToggleWalletAvgBuy!();
                    },
            ),
          ),
        ),
      ),
    );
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

  String _tfLabel(TimeframeFilter tf) => switch (tf) {
        TimeframeFilter.h1 => '1H',
        TimeframeFilter.h24 => '24H',
        TimeframeFilter.d7 => '7D',
        TimeframeFilter.d30 => '30D',
        TimeframeFilter.all => widget.strings.isArabic ? 'الكل' : 'All',
      };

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

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final chartBox = Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0E131D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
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

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header row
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
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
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
                      size: 13,
                      color: AppColors.binanceGold,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      s.customizeBtn,
                      style: const TextStyle(
                        fontSize: 11,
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
        const SizedBox(height: 8),

        // Timeframes
        Row(
          children: [
            for (final tf in TimeframeFilter.values) ...[
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    if (_timeframe == tf) return;
                    setState(() => _timeframe = tf);
                    unawaited(_loadData(autoFit: true));
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 5),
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
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: _timeframe == tf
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

        // Scale + Overlap/Full row
        Row(
          children: [
            Expanded(
              child: _SegmentedPair(
                leftLabel: s.scalePriceMode,
                rightLabel: s.scalePercentMode,
                isLeft: !_percentMode,
                onChanged: (isLeft) {
                  setState(() => _percentMode = !isLeft);
                  unawaited(_pushToChart(autoFit: true));
                },
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _SegmentedPair(
                leftLabel: s.overlapOnlyLabel,
                rightLabel: s.fullRangeLabel,
                isLeft: _overlapOnly,
                onChanged: (isLeft) {
                  setState(() => _overlapOnly = isLeft);
                  unawaited(_pushToChart(autoFit: true));
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Pro Toolbar (Pan/Zoom, Draw 8 tools, 5 Indicators, Undo/Clear, H-Line->Alert, Fullscreen)
        ProChartToolbar(
          strings: s,
          activeTool: _activeTool,
          indicators: _indicators,
          hasDrawings: _drawings.isNotEmpty,
          lastHlinePrice: _lastHlinePrice,
          showWalletAvgBuy: widget.showWalletAvgBuy,
          walletAvgBuyPrice: widget.walletAvgBuyPrice,
          onToggleWalletAvgBuy: widget.onToggleWalletAvgBuy,
          magnetEnabled: _magnetEnabled,
          onToggleMagnet: () {
            setState(() => _magnetEnabled = !_magnetEnabled);
            unawaited(
              _controller.runJavaScript(
                'window.setProMagnet($_magnetEnabled);',
              ),
            );
          },
          onToolChanged: _setTool,
          onIndicatorsChanged: (next) {
            setState(() => _indicators = next);
            unawaited(_pushToChart(autoFit: false));
          },
          onUndo: () => unawaited(_undoDrawing()),
          onClear: () => unawaited(_clearDrawings()),
          onFit: () => unawaited(_controller.runJavaScript('window.fitProChart();')),
          onHlineToAlert: (price) => unawaited(_convertHlineToAlert(price)),
          onFullscreen: widget.isFullscreen ? null : _openFullscreen,
        ),
        const SizedBox(height: 8),

        // Chart Canvas
        if (widget.isFullscreen)
          Expanded(child: chartBox)
        else
          SizedBox(
            height: (_indicators.rsi || _indicators.macd) ? 430 : 320,
            child: chartBox,
          ),
      ],
    );

    if (widget.isFullscreen) {
      return Padding(
        padding: const EdgeInsets.all(10),
        child: content,
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: content,
    );
  }
}

class _SegmentedPair extends StatelessWidget {
  const _SegmentedPair({
    required this.leftLabel,
    required this.rightLabel,
    required this.isLeft,
    required this.onChanged,
  });

  final String leftLabel;
  final String rightLabel;
  final bool isLeft;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => onChanged(true),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isLeft ? AppColors.binanceGoldSoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  leftLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: isLeft ? AppColors.binanceGold : AppColors.textMuted,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => onChanged(false),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: !isLeft ? AppColors.binanceGoldSoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  rightLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: !isLeft ? AppColors.binanceGold : AppColors.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ],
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
