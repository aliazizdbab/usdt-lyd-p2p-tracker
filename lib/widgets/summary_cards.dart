import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/price_snapshot.dart';
import '../services/timezone_service.dart';
import '../theme/app_theme.dart';

class SummaryCards extends StatelessWidget {
  const SummaryCards({
    super.key,
    required this.strings,
    required this.latest,
    required this.isRefreshing,
    required this.intervalMinutes,
    required this.secondsUntilNextSync,
    required this.onRefresh,
  });

  final AppStrings strings;
  final PriceSnapshot? latest;
  final bool isRefreshing;
  final int intervalMinutes;
  final int secondsUntilNextSync;
  final VoidCallback onRefresh;

  String _formatCountdown(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final m = (safe ~/ 60).toString().padLeft(2, '0');
    final s = (safe % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final buyBest = latest != null ? latest!.buyBestPrice.toStringAsFixed(2) : '--';
    final buyAvg = latest != null ? latest!.buyAvgPrice.toStringAsFixed(2) : '--';
    final sellBest = latest != null ? latest!.sellBestPrice.toStringAsFixed(2) : '--';
    final sellAvg = latest != null ? latest!.sellAvgPrice.toStringAsFixed(2) : '--';
    final spreadLyd = latest != null ? latest!.spread.toStringAsFixed(2) : '--';
    final spreadPct = latest != null
        ? '${latest!.spreadPercent >= 0 ? '+' : ''}${latest!.spreadPercent.toStringAsFixed(2)}%'
        : '--';
    final lyTime = latest != null
        ? AppTimezone.formatClock(latest!.timestampUtc)
        : '--:--:--';
    final countdownStr = _formatCountdown(secondsUntilNextSync);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 700;
        final cards = [
          _KpiCard(
            title: strings.bestBuy,
            value: buyBest,
            unit: strings.lyd,
            subtitle: '${strings.avg5}: $buyAvg ${strings.lyd}',
            accent: AppColors.buyGreen,
            softBg: AppColors.buyGreenSoft,
            icon: Icons.trending_down_rounded,
          ),
          _KpiCard(
            title: strings.bestSell,
            value: sellBest,
            unit: strings.lyd,
            subtitle: '${strings.avg5}: $sellAvg ${strings.lyd}',
            accent: AppColors.sellRed,
            softBg: AppColors.sellRedSoft,
            icon: Icons.trending_up_rounded,
          ),
          _KpiCard(
            title: strings.spread,
            value: spreadLyd,
            unit: strings.lyd,
            subtitle: spreadPct,
            accent: AppColors.binanceGold,
            softBg: AppColors.binanceGoldSoft,
            icon: Icons.compare_arrows_rounded,
          ),
          _RefreshCard(
            strings: strings,
            lyTime: lyTime,
            countdownStr: countdownStr,
            isRefreshing: isRefreshing,
            onRefresh: onRefresh,
          ),
        ];

        if (isWide) {
          return Row(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                Expanded(child: cards[i]),
                if (i < cards.length - 1) const SizedBox(width: 12),
              ],
            ],
          );
        }

        return Column(
          children: [
            Row(
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 10),
                Expanded(child: cards[1]),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: cards[2]),
                const SizedBox(width: 10),
                Expanded(child: cards[3]),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.title,
    required this.value,
    required this.unit,
    required this.subtitle,
    required this.accent,
    required this.softBg,
    required this.icon,
  });

  final String title;
  final String value;
  final String unit;
  final String subtitle;
  final Color accent;
  final Color softBg;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: softBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: accent),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    color: accent,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  unit,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _RefreshCard extends StatelessWidget {
  const _RefreshCard({
    required this.strings,
    required this.lyTime,
    required this.countdownStr,
    required this.isRefreshing,
    required this.onRefresh,
  });

  final AppStrings strings;
  final String lyTime;
  final String countdownStr;
  final bool isRefreshing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.schedule_rounded,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.lastUpdated,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            lyTime,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            strings.nextSyncIn(countdownStr),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              color: AppColors.binanceGold,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 32,
            child: FilledButton.icon(
              onPressed: isRefreshing ? null : onRefresh,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.binanceGold,
                foregroundColor: AppColors.background,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: isRefreshing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.background,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded, size: 16),
              label: Text(
                isRefreshing ? strings.refreshing : strings.refreshNow,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
