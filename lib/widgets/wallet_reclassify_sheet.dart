import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/wallet_transaction.dart';
import '../services/timezone_service.dart';
import '../services/wallet_calculator.dart';
import '../theme/app_theme.dart';

/// Interactive bulk classifier for existing & new wallet transactions:
/// - 1-tap "Smart Auto-Classify" (converts sells to walletCash & post-sell buys to walletCash)
/// - Per-transaction quick toggle (`External` vs `Wallet LYD Cash`) + type switcher
/// - Real-time Live Preview banner showing External Capital, LYD Cash, Net P&L & % before saving
class WalletReclassifySheet extends StatefulWidget {
  const WalletReclassifySheet({
    super.key,
    required this.strings,
    required this.transactions,
    required this.liveSellPrice,
  });

  final AppStrings strings;
  final List<WalletTransaction> transactions;
  final double liveSellPrice;

  @override
  State<WalletReclassifySheet> createState() => _WalletReclassifySheetState();
}

class _WalletReclassifySheetState extends State<WalletReclassifySheet> {
  late List<WalletTransaction> _draft;

  @override
  void initState() {
    super.initState();
    _draft = List<WalletTransaction>.from(widget.transactions)
      ..sort((a, b) {
        final cmp = a.timestampUtc.compareTo(b.timestampUtc);
        if (cmp != 0) return cmp;
        return (a.id ?? 0).compareTo(b.id ?? 0);
      });
  }

  void _applySmartAuto() {
    setState(() {
      _draft = WalletCalculator.smartAutoClassify(_draft);
    });
  }

  void _resetAllExternal() {
    setState(() {
      _draft = _draft
          .map((tx) => tx.copyWith(fundingMode: TxFundingMode.external))
          .toList();
    });
  }

  void _setFunding(int idx, TxFundingMode mode) {
    setState(() {
      _draft[idx] = _draft[idx].copyWith(fundingMode: mode);
    });
  }

  String _typeLabel(WalletTxType t, AppStrings s) => switch (t) {
        WalletTxType.buy => s.txBuy,
        WalletTxType.sell => s.txSell,
        WalletTxType.deposit => s.txDeposit,
        WalletTxType.withdraw => s.txWithdraw,
        WalletTxType.depositLyd => s.txDepositLyd,
        WalletTxType.withdrawLyd => s.txWithdrawLyd,
      };

  Color _typeColor(WalletTxType t) => switch (t) {
        WalletTxType.buy => AppColors.buyGreen,
        WalletTxType.sell => AppColors.sellRed,
        WalletTxType.deposit => const Color(0xFF38BDF8),
        WalletTxType.withdraw => AppColors.binanceGold,
        WalletTxType.depositLyd => const Color(0xFF14B8A6),
        WalletTxType.withdrawLyd => const Color(0xFFF59E0B),
      };

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final preview = WalletCalculator.calculate(_draft, widget.liveSellPrice);
    final isProfit = preview.totalNetPnlLyd >= 0;
    final pnlColor = isProfit ? AppColors.buyGreen : AppColors.sellRed;
    final sign = isProfit ? '+' : '';
    final maxH = MediaQuery.of(context).size.height * 0.88;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.reclassifyTitle,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.reclassifySubtitle,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Live Preview Summary Card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: pnlColor.withValues(alpha: 0.45)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.binanceGoldSoft,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            s.livePreviewLabel,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.binanceGold,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '$sign${preview.totalNetPnlLyd.toStringAsFixed(2)} ${s.lyd} ($sign${preview.totalNetPnlPercent.toStringAsFixed(2)}%)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: pnlColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _PreviewCell(
                          label: s.externalCapitalIn,
                          value: '${preview.totalInLyd.toStringAsFixed(0)} ${s.lyd}',
                        ),
                        const SizedBox(width: 6),
                        _PreviewCell(
                          label: s.walletLydCash,
                          value: '${preview.currentLydCash.toStringAsFixed(2)} ${s.lyd}',
                          valueColor: preview.currentLydCash > 0
                              ? AppColors.buyGreen
                              : AppColors.textPrimary,
                        ),
                        const SizedBox(width: 6),
                        _PreviewCell(
                          label: s.externalWithdrawnOut,
                          value: '${preview.totalOutLyd.toStringAsFixed(0)} ${s.lyd}',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // 1-Tap Action Buttons
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.binanceGold,
                        foregroundColor: AppColors.background,
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _applySmartAuto,
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                      label: Text(
                        s.smartAutoClassifyBtn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _resetAllExternal,
                      child: Text(
                        s.resetAllExternalBtn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Chronological Transactions List
              Expanded(
                child: ListView.separated(
                  itemCount: _draft.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final tx = _draft[idx];
                    final color = _typeColor(tx.type);
                    final dt = AppTimezone.formatDateTimeMin(tx.timestampUtc);
                    final supportsFunding =
                        tx.type == WalletTxType.buy || tx.type == WalletTxType.sell;
                    final isWalletCash = tx.fundingMode == TxFundingMode.walletCash;

                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: supportsFunding && isWalletCash
                              ? AppColors.buyGreen.withValues(alpha: 0.45)
                              : AppColors.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _typeLabel(tx.type, s),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: color,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  tx.type.isLydOnly
                                      ? '${tx.totalLyd.toStringAsFixed(2)} ${s.lyd}'
                                      : '${tx.usdtAmount.toStringAsFixed(2)} USDT @ ${tx.priceLyd.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                '${tx.totalLyd.toStringAsFixed(0)} ${s.lyd}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.binanceGold,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            tx.note.isNotEmpty ? '$dt • ${tx.note}' : dt,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.textMuted,
                            ),
                          ),
                          if (supportsFunding) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _FundingPill(
                                    label: tx.type == WalletTxType.buy
                                        ? s.fundingExternalBuy
                                        : s.fundingExternalSell,
                                    icon: Icons.account_balance_rounded,
                                    selected: !isWalletCash,
                                    activeColor: AppColors.binanceGold,
                                    onTap: () =>
                                        _setFunding(idx, TxFundingMode.external),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _FundingPill(
                                    label: tx.type == WalletTxType.buy
                                        ? s.fundingWalletCashBuy
                                        : s.fundingWalletCashSell,
                                    icon: Icons.sync_rounded,
                                    selected: isWalletCash,
                                    activeColor: AppColors.buyGreen,
                                    onTap: () =>
                                        _setFunding(idx, TxFundingMode.walletCash),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.buyGreen,
                  foregroundColor: AppColors.background,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => Navigator.pop(context, _draft),
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: Text(
                  s.saveClassificationBtn,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewCell extends StatelessWidget {
  const _PreviewCell({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.background.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: valueColor ?? AppColors.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FundingPill extends StatelessWidget {
  const _FundingPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: 0.16)
              : AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? activeColor : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 13,
              color: selected ? activeColor : AppColors.textMuted,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: selected ? activeColor : AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
