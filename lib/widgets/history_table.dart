import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/price_snapshot.dart';
import '../theme/app_theme.dart';

class HistoryTable extends StatelessWidget {
  const HistoryTable({
    super.key,
    required this.strings,
    required this.recent,
    required this.totalCount,
    required this.onExportCsv,
  });

  final AppStrings strings;
  final List<PriceSnapshot> recent;
  final int totalCount;
  final VoidCallback onExportCsv;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.history_rounded, size: 18, color: AppColors.binanceGold),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.recentHistory,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      '${strings.totalRecords}: $totalCount',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: onExportCsv,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.binanceGold,
                  side: const BorderSide(color: AppColors.binanceGold),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.download_rounded, size: 16),
                label: Text(
                  strings.exportCsv,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (recent.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Text(
                  strings.noDataYet,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 36,
                dataRowMinHeight: 38,
                dataRowMaxHeight: 42,
                columnSpacing: 18,
                horizontalMargin: 4,
                headingTextStyle: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
                dataTextStyle: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
                columns: [
                  DataColumn(label: Text(strings.colTime)),
                  DataColumn(label: Text('${strings.colBuy} (${strings.bestLabel})')),
                  DataColumn(label: Text('${strings.colBuy} (${strings.avg5})')),
                  DataColumn(label: Text('${strings.colSell} (${strings.bestLabel})')),
                  DataColumn(label: Text('${strings.colSell} (${strings.avg5})')),
                  DataColumn(label: Text(strings.colSpread)),
                ],
                rows: recent.take(15).map((s) {
                  final shortTime = s.timestampLibya.length >= 16
                      ? s.timestampLibya.substring(5, 16)
                      : s.timestampLibya;
                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          shortTime,
                          style: const TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                      DataCell(
                        Text(
                          s.buyBestPrice.toStringAsFixed(2),
                          style: const TextStyle(
                            color: AppColors.buyGreen,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      DataCell(Text(s.buyAvgPrice.toStringAsFixed(2))),
                      DataCell(
                        Text(
                          s.sellBestPrice.toStringAsFixed(2),
                          style: const TextStyle(
                            color: AppColors.sellRed,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      DataCell(Text(s.sellAvgPrice.toStringAsFixed(2))),
                      DataCell(
                        Text(
                          '${s.spread.toStringAsFixed(2)} (${s.spreadPercent.toStringAsFixed(1)}%)',
                          style: const TextStyle(color: AppColors.binanceGold),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}
