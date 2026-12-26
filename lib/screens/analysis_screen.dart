import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import '../models/lydollar_models.dart';
import '../theme/app_theme.dart';
import 'asset_detail_chart_screen.dart';

class AnalysisScreen extends StatelessWidget {
  const AnalysisScreen({
    super.key,
    required this.strings,
    required this.summaries,
    required this.news,
    required this.liveUsdtBuy,
    required this.liveUsdtSell,
    required this.onRefresh,
  });

  final AppStrings strings;
  final List<LydollarAssetSummary> summaries;
  final List<LydollarNewsItem> news;
  final double liveUsdtBuy;
  final double liveUsdtSell;
  final Future<void> Function() onRefresh;

  LydollarAssetSummary? _find(String key) {
    for (final s in summaries) {
      if (s.assetKey == key) return s;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final cash = _find('usd_cash');
    final check = _find('usd_check');
    final turkey = _find('usd_turkey');
    final cblSell = _find('cbl_sell');

    final comparisons = <_GapRowData>[];
    if (liveUsdtBuy > 0 && cash != null) {
      comparisons.add(
        _GapRowData(
          label: s.usdtVsCash,
          diffLyd: liveUsdtBuy - cash.latestPrice,
          pct: ((liveUsdtBuy - cash.latestPrice) / cash.latestPrice) * 100.0,
          detail:
              'USDT ${liveUsdtBuy.toStringAsFixed(2)} ↔ ${cash.latestPrice.toStringAsFixed(2)}',
        ),
      );
    }
    if (check != null && cash != null) {
      comparisons.add(
        _GapRowData(
          label: s.checkVsCash,
          diffLyd: check.latestPrice - cash.latestPrice,
          pct: ((check.latestPrice - cash.latestPrice) / cash.latestPrice) * 100.0,
          detail:
              '${check.latestPrice.toStringAsFixed(2)} ↔ ${cash.latestPrice.toStringAsFixed(2)}',
        ),
      );
    }
    if (cash != null && cblSell != null) {
      comparisons.add(
        _GapRowData(
          label: s.cashVsOfficial,
          diffLyd: cash.latestPrice - cblSell.latestPrice,
          pct: ((cash.latestPrice - cblSell.latestPrice) / cblSell.latestPrice) * 100.0,
          detail:
              '${cash.latestPrice.toStringAsFixed(2)} ↔ ${cblSell.latestPrice.toStringAsFixed(2)}',
        ),
      );
    }
    if (turkey != null && cash != null) {
      comparisons.add(
        _GapRowData(
          label: s.turkeyVsCash,
          diffLyd: turkey.latestPrice - cash.latestPrice,
          pct: ((turkey.latestPrice - cash.latestPrice) / cash.latestPrice) * 100.0,
          detail:
              '${turkey.latestPrice.toStringAsFixed(2)} ↔ ${cash.latestPrice.toStringAsFixed(2)}',
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.binanceGold,
      backgroundColor: AppColors.surfaceElevated,
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  s.analysisTitle,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF38BDF8),
                  side: const BorderSide(color: Color(0xFF38BDF8)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  launchUrl(
                    Uri.parse('https://t.me/lydollar'),
                    mode: LaunchMode.externalApplication,
                  );
                },
                icon: const Icon(Icons.telegram_rounded, size: 17),
                label: Text(
                  s.openTelegramChannel,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 1. Smart Cross-Market Comparison
          _Card(
            icon: Icons.compare_arrows_rounded,
            iconColor: AppColors.binanceGold,
            title: s.crossMarketTitle,
            child: comparisons.isEmpty
                ? Text(
                    s.noLydollarDataYet,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  )
                : Column(
                    children: comparisons.map((c) {
                      final isPos = c.diffLyd >= 0;
                      final color =
                          isPos ? AppColors.binanceGold : AppColors.buyGreen;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: AppColors.background.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c.label,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    c.detail,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${isPos ? '+' : ''}${c.diffLyd.toStringAsFixed(2)} ${s.lyd}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: color,
                                  ),
                                ),
                                Text(
                                  '${isPos ? '+' : ''}${c.pct.toStringAsFixed(2)}%',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: color,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
          const SizedBox(height: 14),

          // 2. Market Momentum Table
          _Card(
            icon: Icons.trending_up_rounded,
            iconColor: AppColors.buyGreen,
            title: s.momentumTitle,
            child: summaries.isEmpty
                ? Text(
                    s.noLydollarDataYet,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  )
                : Column(
                    children: summaries.take(12).map((item) {
                      final c24 = item.change24hPercent;
                      final c7 = item.change7dPercent;
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AssetDetailChartScreen(
                                strings: s,
                                summary: item,
                              ),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Text(
                                  item.labelFor(isArabic: s.isArabic),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  item.latestPrice.toStringAsFixed(
                                    item.latestPrice >= 100 ? 0 : 2,
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: _PctPill(label: '24H', value: c24),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                flex: 2,
                                child: _PctPill(label: '7D', value: c7),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
          ),
          const SizedBox(height: 14),

          // 3. Economic News & Analysis Feed from @lydollar
          _Card(
            icon: Icons.article_outlined,
            iconColor: const Color(0xFF38BDF8),
            title: s.newsFeedTitle,
            child: news.isEmpty
                ? Text(
                    s.noNewsYet,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  )
                : Column(
                    children: news.take(20).map((n) {
                      final dt = n.timestampLibya.length >= 16
                          ? n.timestampLibya.substring(5, 16)
                          : n.timestampLibya;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: AppColors.background.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              n.title,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                                height: 1.35,
                              ),
                            ),
                            if (n.body.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                n.body,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  dt,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                                if (n.articleUrl != null)
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                    ),
                                    onPressed: () {
                                      launchUrl(
                                        Uri.parse(n.articleUrl!),
                                        mode: LaunchMode.externalApplication,
                                      );
                                    },
                                    icon: const Icon(Icons.open_in_new_rounded, size: 14),
                                    label: Text(
                                      s.readArticle,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }
}

class _GapRowData {
  const _GapRowData({
    required this.label,
    required this.diffLyd,
    required this.pct,
    required this.detail,
  });
  final String label;
  final double diffLyd;
  final double pct;
  final String detail;
}

class _PctPill extends StatelessWidget {
  const _PctPill({required this.label, required this.value});
  final String label;
  final double? value;

  @override
  Widget build(BuildContext context) {
    if (value == null) {
      return Text(
        '--',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
      );
    }
    final isUp = value! >= 0;
    final color = isUp ? AppColors.buyGreen : AppColors.sellRed;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '${isUp ? '+' : ''}${value!.toStringAsFixed(1)}%',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final Widget child;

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
                  color: iconColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 17, color: iconColor),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
