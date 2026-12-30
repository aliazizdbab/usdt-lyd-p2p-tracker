import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/price_snapshot.dart';
import '../services/database_service.dart';
import '../services/timezone_service.dart';
import '../theme/app_theme.dart';
import '../widgets/tradingview_chart_card.dart';

class TradingViewFullscreenScreen extends StatefulWidget {
  const TradingViewFullscreenScreen({
    super.key,
    required this.strings,
    required this.initialSnapshots,
    required this.initialTimeframe,
    required this.initialMetricMode,
    required this.initialSide,
    required this.initialStyle,
    required this.initialShowEma,
    required this.initialShowSpread,
    this.initialInterval = TvCandleInterval.m15,
    this.walletAvgBuyPrice,
    this.initialShowWalletAvgBuy = false,
    this.onShowWalletAvgBuyChanged,
    this.tzOffsetSeconds,
    this.tzLabel,
    this.onOpenTimezonePicker,
  });

  final AppStrings strings;
  final List<PriceSnapshot> initialSnapshots;
  final TimeframeFilter initialTimeframe;
  final PriceMetricMode initialMetricMode;
  final TvSideMode initialSide;
  final TvStyleMode initialStyle;
  final bool initialShowEma;
  final bool initialShowSpread;
  final TvCandleInterval initialInterval;
  final double? walletAvgBuyPrice;
  final bool initialShowWalletAvgBuy;
  final ValueChanged<bool>? onShowWalletAvgBuyChanged;
  final int? tzOffsetSeconds;
  final String? tzLabel;
  final Future<void> Function()? onOpenTimezonePicker;

  @override
  State<TradingViewFullscreenScreen> createState() =>
      _TradingViewFullscreenScreenState();
}

class _TradingViewFullscreenScreenState
    extends State<TradingViewFullscreenScreen> {
  late List<PriceSnapshot> _snapshots;
  late TimeframeFilter _timeframe;
  late PriceMetricMode _metricMode;
  late bool _showWalletAvgBuy;
  bool _isLandscape = false;
  late int _tzOffsetSec;
  late String _tzLabel;

  @override
  void initState() {
    super.initState();
    _snapshots = widget.initialSnapshots;
    _timeframe = widget.initialTimeframe;
    _metricMode = widget.initialMetricMode;
    _showWalletAvgBuy = widget.initialShowWalletAvgBuy;
    _tzOffsetSec = widget.tzOffsetSeconds ?? AppTimezone.activeOffsetSeconds;
    _tzLabel = widget.tzLabel ?? AppTimezone.utcOffsetLabel();
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  Future<void> _toggleOrientation() async {
    final next = !_isLandscape;
    setState(() => _isLandscape = next);
    await SystemChrome.setPreferredOrientations(
      next
          ? const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : const [DeviceOrientation.portraitUp],
    );
  }

  Future<void> _changeTimeframe(TimeframeFilter tf) async {
    setState(() => _timeframe = tf);
    final rows = await DatabaseService.instance.getSnapshots(
      timeframe: tf,
      maxPoints: null,
    );
    if (mounted) {
      setState(() => _snapshots = rows);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection:
          widget.strings.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          toolbarHeight: _isLandscape ? 42 : 48,
          title: Row(
            children: [
              const Icon(
                Icons.candlestick_chart_rounded,
                color: AppColors.binanceGold,
                size: 19,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  widget.strings.tvTitle,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: widget.strings.rotateScreen,
              onPressed: _toggleOrientation,
              icon: Icon(
                _isLandscape
                    ? Icons.screen_lock_portrait_rounded
                    : Icons.screen_rotation_rounded,
                size: 20,
                color: AppColors.binanceGold,
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: TradingViewChartCard(
            strings: widget.strings,
            snapshots: _snapshots,
            timeframe: _timeframe,
            metricMode: _metricMode,
            isFullscreen: true,
            initialSide: widget.initialSide,
            initialStyle: widget.initialStyle,
            initialShowEma: widget.initialShowEma,
            initialShowSpread: widget.initialShowSpread,
            initialInterval: widget.initialInterval,
            walletAvgBuyPrice: widget.walletAvgBuyPrice,
            showWalletAvgBuy: _showWalletAvgBuy,
            tzOffsetSeconds: _tzOffsetSec,
            tzLabel: _tzLabel,
            onRotateToggle: _toggleOrientation,
            onOpenTimezonePicker: widget.onOpenTimezonePicker == null
                ? null
                : () async {
                    await widget.onOpenTimezonePicker!();
                    if (mounted) {
                      setState(() {
                        _tzOffsetSec = AppTimezone.activeOffsetSeconds;
                        _tzLabel = AppTimezone.utcOffsetLabel();
                      });
                    }
                  },
            onToggleWalletAvgBuy: () {
              setState(() => _showWalletAvgBuy = !_showWalletAvgBuy);
              widget.onShowWalletAvgBuyChanged?.call(_showWalletAvgBuy);
            },
            onTimeframeChanged: _changeTimeframe,
            onMetricModeChanged: (m) => setState(() => _metricMode = m),
          ),
        ),
      ),
    );
  }
}
