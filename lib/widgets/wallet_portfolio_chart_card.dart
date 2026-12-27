import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../services/portfolio_curve_calculator.dart';
import '../services/wallet_calculator.dart';
import '../theme/app_theme.dart';

class WalletPortfolioChartCard extends StatefulWidget {
  const WalletPortfolioChartCard({
    super.key,
    required this.strings,
    required this.summary,
    required this.curveData,
    required this.todayPnl,
    required this.mode,
    required this.timeframe,
    required this.hideBalance,
    required this.isLoadingCurve,
    required this.onModeChanged,
    required this.onTimeframeChanged,
    required this.onToggleHideBalance,
  });

  final AppStrings strings;
  final WalletSummary summary;
  final PortfolioCurveData curveData;
  final TodayPnlResult todayPnl;
  final PortfolioChartMode mode;
  final PortfolioTimeframe timeframe;
  final bool hideBalance;
  final bool isLoadingCurve;
  final ValueChanged<PortfolioChartMode> onModeChanged;
  final ValueChanged<PortfolioTimeframe> onTimeframeChanged;
  final VoidCallback onToggleHideBalance;

  @override
  State<WalletPortfolioChartCard> createState() =>
      _WalletPortfolioChartCardState();
}

class _WalletPortfolioChartCardState extends State<WalletPortfolioChartCard> {
  static const double _hPad = 12.0;

  bool _expanded = false;
  int? _scrubIndex;

  String _modeTitle(AppStrings s, PortfolioChartMode mode) {
    switch (mode) {
      case PortfolioChartMode.lydValue:
        return s.modeLydTitle;
      case PortfolioChartMode.usdtBalance:
        return s.modeUsdtTitle;
      case PortfolioChartMode.pnlLyd:
        return s.modePnlTitle;
    }
  }

  String _modeShort(AppStrings s, PortfolioChartMode mode) {
    switch (mode) {
      case PortfolioChartMode.lydValue:
        return s.modeLydShort;
      case PortfolioChartMode.usdtBalance:
        return s.modeUsdtShort;
      case PortfolioChartMode.pnlLyd:
        return s.modePnlShort;
    }
  }

  String _timeframeLabel(AppStrings s, PortfolioTimeframe tf) {
    switch (tf) {
      case PortfolioTimeframe.d1:
        return s.tf1d;
      case PortfolioTimeframe.d7:
        return s.tf7d;
      case PortfolioTimeframe.m1:
        return s.tf1m;
      case PortfolioTimeframe.m6:
        return s.tf6m;
      case PortfolioTimeframe.y1:
        return s.tf1y;
    }
  }

  String _formatScrubTimestamp(String timestampLibya) {
    // Input format: YYYY-MM-DD HH:mm:ss
    if (timestampLibya.length >= 16) {
      final mm = timestampLibya.substring(5, 7);
      final dd = timestampLibya.substring(8, 10);
      final hhmm = timestampLibya.substring(11, 16);
      return '$dd/$mm $hhmm';
    }
    return timestampLibya;
  }

  String _formatMainValue(double value, PortfolioChartMode mode) {
    final prefix = mode == PortfolioChartMode.pnlLyd && value >= 0 ? '+' : '';
    return '$prefix${value.toStringAsFixed(2)}';
  }

  String _formatCompactLabel(double value, PortfolioChartMode mode) {
    if (mode == PortfolioChartMode.usdtBalance) {
      return '${value.toStringAsFixed(2)} USDT';
    }
    final prefix = mode == PortfolioChartMode.pnlLyd && value >= 0 ? '+' : '';
    return '$prefix${value.toStringAsFixed(2)} ${widget.strings.lyd}';
  }

  void _updateScrub(double localX, double width) {
    final points = widget.curveData.points;
    if (points.isEmpty) return;
    if (points.length == 1) {
      setState(() => _scrubIndex = 0);
      return;
    }
    final usable = math.max(1.0, width - (_hPad * 2));
    final ratio = ((localX - _hPad) / usable).clamp(0.0, 1.0);
    final idx = (ratio * (points.length - 1)).round().clamp(0, points.length - 1);
    if (_scrubIndex != idx) {
      setState(() => _scrubIndex = idx);
    }
  }

  void _clearScrub() {
    if (_scrubIndex != null) {
      setState(() => _scrubIndex = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final points = widget.curveData.points;
    final isScrubbing = _expanded && _scrubIndex != null && points.isNotEmpty;
    final clampedScrub =
        isScrubbing ? _scrubIndex!.clamp(0, points.length - 1) : null;
    final activePoint =
        clampedScrub != null ? points[clampedScrub] : widget.curveData.latest;

    final liveValue = widget.curveData.latest.valueFor(widget.mode);
    final activeValue = activePoint.valueFor(widget.mode);
    final deltaVsLive = liveValue - activeValue;
    final deltaPctVsLive =
        activeValue.abs() > 1e-6 ? (deltaVsLive / activeValue.abs()) * 100.0 : 0.0;

    final mainValueColor = widget.mode == PortfolioChartMode.pnlLyd
        ? (activeValue >= 0 ? AppColors.buyGreen : AppColors.sellRed)
        : AppColors.textPrimary;

    final secondaryText = widget.hideBalance
        ? '••••'
        : switch (widget.mode) {
            PortfolioChartMode.lydValue =>
              '≈ ${activePoint.usdtBalance.toStringAsFixed(2)} USDT',
            PortfolioChartMode.usdtBalance =>
              '≈ ${activePoint.lydValue.toStringAsFixed(2)} ${s.lyd}',
            PortfolioChartMode.pnlLyd =>
              '${s.marketValue}: ${activePoint.lydValue.toStringAsFixed(2)} ${s.lyd}',
          };

    final todayPositive = widget.todayPnl.pnlLyd >= 0;
    final todayColor = todayPositive ? AppColors.buyGreen : AppColors.sellRed;
    final todaySign = todayPositive ? '+' : '';

    final scrubLabel =
        clampedScrub != null ? _formatScrubTimestamp(activePoint.timestampLibya) : '';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.surface,
            AppColors.binanceGold.withValues(alpha: 0.06),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.binanceGold.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Header Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Title + Eye Privacy Toggle
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _modeTitle(s, widget.mode),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: widget.onToggleHideBalance,
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              widget.hideBalance
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 17,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Big Bold Balance + Quick Mode Switcher Dropdown
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              widget.hideBalance
                                  ? '••••••'
                                  : _formatMainValue(activeValue, widget.mode),
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                color: widget.hideBalance
                                    ? AppColors.textPrimary
                                    : mainValueColor,
                                letterSpacing: -0.4,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PopupMenuButton<PortfolioChartMode>(
                          initialValue: widget.mode,
                          color: AppColors.surfaceElevated,
                          tooltip: s.estTotalValue,
                          onSelected: (nextMode) {
                            setState(() => _scrubIndex = null);
                            widget.onModeChanged(nextMode);
                          },
                          itemBuilder: (_) => [
                            for (final m in PortfolioChartMode.values)
                              PopupMenuItem<PortfolioChartMode>(
                                value: m,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      m == widget.mode
                                          ? Icons.check_rounded
                                          : Icons.circle_outlined,
                                      size: 15,
                                      color: m == widget.mode
                                          ? AppColors.binanceGold
                                          : AppColors.textMuted,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${_modeShort(s, m)} — ${_modeTitle(s, m)}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _modeShort(s, widget.mode),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.binanceGold,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 15,
                                  color: AppColors.textSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),

                    // Equivalent Sub-value
                    Text(
                      secondaryText,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Today's P&L (or live Scrub Timestamp + Delta while scrubbing)
                    if (!isScrubbing)
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            s.todaysPnl,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            widget.hideBalance
                                ? '••••'
                                : '$todaySign${widget.todayPnl.pnlLyd.toStringAsFixed(2)} ${s.lyd} ($todaySign${widget.todayPnl.pnlPercent.toStringAsFixed(2)}%)',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: widget.hideBalance
                                  ? AppColors.textSecondary
                                  : todayColor,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.binanceGold.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: AppColors.binanceGold.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Text(
                              scrubLabel,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.binanceGold,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          if (!widget.hideBalance)
                            Text(
                              '${deltaVsLive >= 0 ? '+' : ''}${deltaVsLive.toStringAsFixed(2)} (${deltaPctVsLive >= 0 ? '+' : ''}${deltaPctVsLive.toStringAsFixed(2)}%)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: deltaVsLive >= 0
                                    ? AppColors.buyGreen
                                    : AppColors.sellRed,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // Trailing Mini Sparkline Thumbnail (collapsed) or Collapse Button (expanded)
              if (!_expanded)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _expanded = true),
                  child: Container(
                    width: 92,
                    height: 54,
                    padding: const EdgeInsets.fromLTRB(6, 7, 6, 3),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.binanceGold.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: CustomPaint(
                              size: Size.infinite,
                              painter: _MiniSparklinePainter(
                                values: points
                                    .map((p) => p.valueFor(widget.mode))
                                    .toList(),
                                minVal: widget.curveData.minVal,
                                maxVal: widget.curveData.maxVal,
                                color: AppColors.binanceGold,
                              ),
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 13,
                          color: AppColors.binanceGold,
                        ),
                      ],
                    ),
                  ),
                )
              else
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() {
                    _expanded = false;
                    _scrubIndex = null;
                  }),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Icon(
                      Icons.keyboard_arrow_up_rounded,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),

          // Expandable Full-Width Interactive Golden Area Curve
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Column(
                    children: [
                      const SizedBox(height: 12),
                      if (widget.isLoadingCurve)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 4),
                          child: LinearProgressIndicator(
                            minHeight: 2,
                            backgroundColor: Colors.transparent,
                            color: AppColors.binanceGold,
                          ),
                        ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: SizedBox(
                          height: 184,
                          width: double.infinity,
                          child: LayoutBuilder(
                            builder: (ctx, constraints) {
                              final w = constraints.maxWidth;
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapDown: (d) =>
                                    _updateScrub(d.localPosition.dx, w),
                                onTapUp: (_) => _clearScrub(),
                                onTapCancel: _clearScrub,
                                onHorizontalDragStart: (d) =>
                                    _updateScrub(d.localPosition.dx, w),
                                onHorizontalDragUpdate: (d) =>
                                    _updateScrub(d.localPosition.dx, w),
                                onHorizontalDragEnd: (_) => _clearScrub(),
                                onHorizontalDragCancel: _clearScrub,
                                onLongPressStart: (d) =>
                                    _updateScrub(d.localPosition.dx, w),
                                onLongPressMoveUpdate: (d) =>
                                    _updateScrub(d.localPosition.dx, w),
                                onLongPressEnd: (_) => _clearScrub(),
                                child: CustomPaint(
                                  size: Size(w, 184),
                                  painter: _PortfolioAreaCurvePainter(
                                    points: points,
                                    mode: widget.mode,
                                    timeframe: widget.timeframe,
                                    minVal: widget.curveData.minVal,
                                    maxVal: widget.curveData.maxVal,
                                    minIndex: widget.curveData.minIndex,
                                    maxIndex: widget.curveData.maxIndex,
                                    scrubIndex: clampedScrub,
                                    hideBalance: widget.hideBalance,
                                    horizontalPadding: _hPad,
                                    highLabel: _formatCompactLabel(
                                      widget.curveData.maxVal,
                                      widget.mode,
                                    ),
                                    lowLabel: _formatCompactLabel(
                                      widget.curveData.minVal,
                                      widget.mode,
                                    ),
                                    scrubLabel: scrubLabel,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),

                      // Timeframe Selector Strip (fades out while scrubbing)
                      AnimatedOpacity(
                        opacity: isScrubbing ? 0.0 : 1.0,
                        duration: const Duration(milliseconds: 120),
                        child: IgnorePointer(
                          ignoring: isScrubbing,
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  for (final tf
                                      in PortfolioTimeframe.values) ...[
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 2,
                                        ),
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          onTap: () {
                                            setState(() => _scrubIndex = null);
                                            widget.onTimeframeChanged(tf);
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 6,
                                            ),
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              color: tf == widget.timeframe
                                                  ? AppColors.binanceGold
                                                      .withValues(alpha: 0.16)
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: tf == widget.timeframe
                                                    ? AppColors.binanceGold
                                                        .withValues(alpha: 0.55)
                                                    : Colors.transparent,
                                              ),
                                            ),
                                            child: Text(
                                              _timeframeLabel(s, tf),
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight:
                                                    tf == widget.timeframe
                                                        ? FontWeight.w800
                                                        : FontWeight.w600,
                                                color: tf == widget.timeframe
                                                    ? AppColors.binanceGold
                                                    : AppColors.textMuted,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => setState(() {
                                  _expanded = false;
                                  _scrubIndex = null;
                                }),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 28,
                                    vertical: 3,
                                  ),
                                  child: Icon(
                                    Icons.keyboard_arrow_up_rounded,
                                    size: 20,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _MiniSparklinePainter extends CustomPainter {
  const _MiniSparklinePainter({
    required this.values,
    required this.minVal,
    required this.maxVal,
    required this.color,
  });

  final List<double> values;
  final double minVal;
  final double maxVal;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || size.width <= 0 || size.height <= 0) return;

    final span = (maxVal - minVal).abs();
    final isFlat = span < 1e-9;

    Offset pointAt(int i) {
      final x = values.length == 1
          ? size.width / 2
          : (i / (values.length - 1)) * size.width;
      final yNorm = isFlat ? 0.5 : (values[i] - minVal) / span;
      final y = size.height - 2 - (yNorm * (size.height - 4));
      return Offset(x, y);
    }

    final linePath = Path();
    final fillPath = Path();

    if (values.length == 1) {
      final y = size.height * 0.5;
      linePath
        ..moveTo(0, y)
        ..lineTo(size.width, y);
      fillPath
        ..moveTo(0, y)
        ..lineTo(size.width, y)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
    } else {
      final first = pointAt(0);
      linePath.moveTo(first.dx, first.dy);
      fillPath
        ..moveTo(first.dx, size.height)
        ..lineTo(first.dx, first.dy);

      for (var i = 1; i < values.length; i++) {
        final p = pointAt(i);
        linePath.lineTo(p.dx, p.dy);
        fillPath.lineTo(p.dx, p.dy);
      }

      final last = pointAt(values.length - 1);
      fillPath
        ..lineTo(last.dx, size.height)
        ..close();
    }

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.30),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(linePath, linePaint);
  }

  @override
  bool shouldRepaint(covariant _MiniSparklinePainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.minVal != minVal ||
      oldDelegate.maxVal != maxVal ||
      oldDelegate.color != color;
}

class _PortfolioAreaCurvePainter extends CustomPainter {
  const _PortfolioAreaCurvePainter({
    required this.points,
    required this.mode,
    required this.timeframe,
    required this.minVal,
    required this.maxVal,
    required this.minIndex,
    required this.maxIndex,
    required this.scrubIndex,
    required this.hideBalance,
    required this.horizontalPadding,
    required this.highLabel,
    required this.lowLabel,
    required this.scrubLabel,
  });

  final List<PortfolioCurvePoint> points;
  final PortfolioChartMode mode;
  final PortfolioTimeframe timeframe;
  final double minVal;
  final double maxVal;
  final int minIndex;
  final int maxIndex;
  final int? scrubIndex;
  final bool hideBalance;
  final double horizontalPadding;
  final String highLabel;
  final String lowLabel;
  final String scrubLabel;

  String _axisLabel(PortfolioCurvePoint p) {
    final ts = p.timestampLibya;
    if (timeframe == PortfolioTimeframe.d1) {
      return ts.length >= 16 ? ts.substring(11, 16) : ts;
    }
    return ts.length >= 10 ? ts.substring(5, 10) : ts;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || size.width <= 0 || size.height <= 0) return;

    const topPad = 26.0;
    const bottomPad = 26.0;
    final chartW = math.max(1.0, size.width - horizontalPadding * 2);
    final chartH = math.max(1.0, size.height - topPad - bottomPad);
    final baseBottomY = topPad + chartH;

    final span = (maxVal - minVal).abs();
    final isFlat = span < 1e-9;

    Offset pointAt(int i) {
      final x = points.length == 1
          ? horizontalPadding + chartW / 2
          : horizontalPadding + (i / (points.length - 1)) * chartW;
      final v = points[i].valueFor(mode);
      final yNorm = isFlat ? 0.5 : (v - minVal) / span;
      final y = topPad + (1.0 - yNorm) * chartH;
      return Offset(x, y);
    }

    // Subtle baseline & mid dashed guide
    final gridPaint = Paint()
      ..color = AppColors.border.withValues(alpha: 0.45)
      ..strokeWidth = 0.8;
    canvas.drawLine(
      Offset(horizontalPadding, baseBottomY),
      Offset(size.width - horizontalPadding, baseBottomY),
      gridPaint,
    );

    // Build curve & fill paths
    final linePath = Path();
    final fillPath = Path();

    if (points.length == 1) {
      final p = pointAt(0);
      linePath
        ..moveTo(horizontalPadding, p.dy)
        ..lineTo(size.width - horizontalPadding, p.dy);
      fillPath
        ..moveTo(horizontalPadding, baseBottomY)
        ..lineTo(horizontalPadding, p.dy)
        ..lineTo(size.width - horizontalPadding, p.dy)
        ..lineTo(size.width - horizontalPadding, baseBottomY)
        ..close();
    } else {
      final first = pointAt(0);
      linePath.moveTo(first.dx, first.dy);
      fillPath
        ..moveTo(first.dx, baseBottomY)
        ..lineTo(first.dx, first.dy);

      for (var i = 1; i < points.length; i++) {
        final p = pointAt(i);
        linePath.lineTo(p.dx, p.dy);
        fillPath.lineTo(p.dx, p.dy);
      }

      final last = pointAt(points.length - 1);
      fillPath
        ..lineTo(last.dx, baseBottomY)
        ..close();
    }

    final gold = AppColors.binanceGold;
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          gold.withValues(alpha: 0.24),
          gold.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, topPad, size.width, chartH));

    final linePaint = Paint()
      ..color = gold
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(linePath, linePaint);

    // Peak High & Low callout labels when not hidden & not overlapping scrub
    if (!hideBalance && points.length >= 2 && scrubIndex == null) {
      final hiPt = pointAt(maxIndex.clamp(0, points.length - 1));
      final loPt = pointAt(minIndex.clamp(0, points.length - 1));

      _drawPeakLabel(
        canvas: canvas,
        text: highLabel,
        anchor: hiPt,
        above: true,
        canvasWidth: size.width,
        color: AppColors.textPrimary,
      );

      if (!isFlat && (maxVal - minVal).abs() > 1e-6) {
        _drawPeakLabel(
          canvas: canvas,
          text: lowLabel,
          anchor: loPt,
          above: false,
          canvasWidth: size.width,
          color: AppColors.textSecondary,
        );
      }
    }

    // X-axis date ticks (start, mid, end)
    final tickIndices = points.length >= 3
        ? [0, (points.length - 1) ~/ 2, points.length - 1]
        : (points.length == 2 ? [0, 1] : [0]);

    for (var k = 0; k < tickIndices.length; k++) {
      final idx = tickIndices[k];
      final pt = pointAt(idx);
      final tp = TextPainter(
        text: TextSpan(
          text: _axisLabel(points[idx]),
          style: const TextStyle(
            fontSize: 10,
            color: AppColors.textMuted,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final dx = (pt.dx - tp.width / 2).clamp(2.0, size.width - tp.width - 2.0);
      tp.paint(canvas, Offset(dx, baseBottomY + 7));
    }

    // Scrubbing vertical dashed line, glowing dot, and floating timestamp pill
    if (scrubIndex != null) {
      final idx = scrubIndex!.clamp(0, points.length - 1);
      final sp = pointAt(idx);

      final dashPaint = Paint()
        ..color = gold.withValues(alpha: 0.72)
        ..strokeWidth = 1.1;
      const dashLen = 4.0;
      const gapLen = 3.5;
      var y = topPad - 4;
      while (y < baseBottomY) {
        final yEnd = math.min(y + dashLen, baseBottomY);
        canvas.drawLine(Offset(sp.dx, y), Offset(sp.dx, yEnd), dashPaint);
        y += dashLen + gapLen;
      }

      // Timestamp pill above vertical guide line
      final tp = TextPainter(
        text: TextSpan(
          text: scrubLabel,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final pillW = tp.width + 12;
      final pillH = tp.height + 6;
      final pillX = (sp.dx - pillW / 2).clamp(4.0, size.width - pillW - 4.0);
      const pillY = 1.0;

      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(pillX, pillY, pillW, pillH),
        const Radius.circular(6),
      );
      canvas.drawRRect(
        pillRect,
        Paint()..color = AppColors.surfaceElevated,
      );
      canvas.drawRRect(
        pillRect,
        Paint()
          ..color = gold.withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
      tp.paint(canvas, Offset(pillX + 6, pillY + 3));

      // Glowing golden halo + white tracking dot
      canvas.drawCircle(
        sp,
        9.0,
        Paint()..color = gold.withValues(alpha: 0.25),
      );
      canvas.drawCircle(
        sp,
        5.0,
        Paint()..color = gold,
      );
      canvas.drawCircle(
        sp,
        3.2,
        Paint()..color = Colors.white,
      );
    } else if (points.length >= 2) {
      // Subtle live endpoint dot at the right tip
      final lastPt = pointAt(points.length - 1);
      canvas.drawCircle(
        lastPt,
        5.0,
        Paint()..color = gold.withValues(alpha: 0.25),
      );
      canvas.drawCircle(
        lastPt,
        2.8,
        Paint()..color = gold,
      );
    }
  }

  void _drawPeakLabel({
    required Canvas canvas,
    required String text,
    required Offset anchor,
    required bool above,
    required double canvasWidth,
    required Color color,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final dx = (anchor.dx - tp.width / 2).clamp(4.0, canvasWidth - tp.width - 4.0);
    final dy = above ? math.max(2.0, anchor.dy - tp.height - 5.0) : anchor.dy + 5.0;

    canvas.drawCircle(
      anchor,
      2.2,
      Paint()..color = AppColors.binanceGold,
    );
    tp.paint(canvas, Offset(dx, dy));
  }

  @override
  bool shouldRepaint(covariant _PortfolioAreaCurvePainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.mode != mode ||
      oldDelegate.timeframe != timeframe ||
      oldDelegate.minVal != minVal ||
      oldDelegate.maxVal != maxVal ||
      oldDelegate.scrubIndex != scrubIndex ||
      oldDelegate.hideBalance != hideBalance ||
      oldDelegate.highLabel != highLabel ||
      oldDelegate.lowLabel != lowLabel ||
      oldDelegate.scrubLabel != scrubLabel;
}
