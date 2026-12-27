import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/price_snapshot.dart';
import '../services/database_service.dart';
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
    this.walletAvgBuyPrice,
    this.initialShowWalletAvgBuy = false,
    this.onShowWalletAvgBuyChanged,
  });

  final AppStrings strings;
  final List<PriceSnapshot> initialSnapshots;
  final TimeframeFilter initialTimeframe;
  final PriceMetricMode initialMetricMode;
  final TvSideMode initialSide;
  final TvStyleMode initialStyle;
  final bool initialShowEma;
  final bool initialShowSpread;
  final double? walletAvgBuyPrice;
  final bool initialShowWalletAvgBuy;
  final ValueChanged<bool>? onShowWalletAvgBuyChanged;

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

  @override
  void initState() {
    super.initState();
    _snapshots = widget.initialSnapshots;
    _timeframe = widget.initialTimeframe;
    _metricMode = widget.initialMetricMode;
    _showWalletAvgBuy = widget.initialShowWalletAvgBuy;
  }

  Future<void> _changeTimeframe(TimeframeFilter tf) async {
    setState(() => _timeframe = tf);
    final rows = await DatabaseService.instance.getSnapshots(timeframe: tf);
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
          title: Row(
            children: [
              const Icon(
                Icons.candlestick_chart_rounded,
                color: AppColors.binanceGold,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                widget.strings.tvTitle,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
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
            walletAvgBuyPrice: widget.walletAvgBuyPrice,
            showWalletAvgBuy: _showWalletAvgBuy,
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
