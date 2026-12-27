import 'dart:math' as math;

import '../models/wallet_transaction.dart';

class EvaluatedTransaction {
  const EvaluatedTransaction({
    required this.transaction,
    required this.avgCostAfterLyd,
    required this.balanceAfterUsdt,
    required this.realizedPnlLyd,
  });

  final WalletTransaction transaction;
  final double avgCostAfterLyd;
  final double balanceAfterUsdt;

  /// Populated for sell (and withdraw when a LYD price is recorded).
  final double? realizedPnlLyd;
}

class WalletSummary {
  const WalletSummary({
    required this.currentUsdt,
    required this.avgCostLyd,
    required this.holdingCostLyd,
    required this.liveSellPriceLyd,
    required this.currentMarketValueLyd,
    required this.totalInLyd,
    required this.totalOutLyd,
    required this.realizedPnlLyd,
    required this.unrealizedPnlLyd,
    required this.unrealizedPnlPercent,
    required this.totalNetPnlLyd,
    required this.totalNetPnlPercent,
    required this.evaluatedTransactions,
  });

  final double currentUsdt;
  final double avgCostLyd;
  final double holdingCostLyd;
  final double liveSellPriceLyd;
  final double currentMarketValueLyd;

  final double totalInLyd;
  final double totalOutLyd;

  final double realizedPnlLyd;
  final double unrealizedPnlLyd;
  final double unrealizedPnlPercent;

  final double totalNetPnlLyd;
  final double totalNetPnlPercent;

  /// Chronological descending (newest first) evaluated entries for UI/PDF.
  final List<EvaluatedTransaction> evaluatedTransactions;
}

enum TxEntryMode { byLydTotal, byGrossUsdt, byNetUsdt }

class ResolvedTxInput {
  const ResolvedTxInput({
    required this.grossUsdt,
    required this.netWalletUsdtDelta,
    required this.totalLyd,
    required this.priceLyd,
    required this.feeAmount,
    required this.feeCurrency,
  });

  /// Gross USDT stored on [WalletTransaction.usdtAmount] so [calculate]
  /// produces exact LYD cost/proceeds and exact net wallet balance.
  final double grossUsdt;

  /// Positive for buy/deposit added to wallet, negative for sell/withdraw deducted.
  final double netWalletUsdtDelta;

  /// Actual fiat LYD paid (buy/deposit) or received (sell/withdraw).
  final double totalLyd;

  final double priceLyd;
  final double feeAmount;
  final FeeCurrency feeCurrency;
}

class WalletCalculator {
  WalletCalculator._();

  static ResolvedTxInput resolveInput({
    required WalletTxType type,
    required TxEntryMode mode,
    required double inputValue,
    required double priceLyd,
    required double feeAmount,
    required FeeCurrency feeCurrency,
  }) {
    final safeVal = math.max(0.0, inputValue);
    final safePrice = math.max(0.0, priceLyd);
    final safeFee = math.max(0.0, feeAmount);
    final isInflow = type == WalletTxType.buy || type == WalletTxType.deposit;
    final usdtFee = feeCurrency == FeeCurrency.usdt ? safeFee : 0.0;
    final lydFee = feeCurrency == FeeCurrency.lyd ? safeFee : 0.0;

    double grossUsdt = 0.0;
    double netDelta = 0.0;
    double totalLyd = 0.0;

    switch (mode) {
      case TxEntryMode.byLydTotal:
        if (safePrice > 0) {
          if (isInflow) {
            grossUsdt = feeCurrency == FeeCurrency.lyd
                ? math.max(0.0, (safeVal - lydFee) / safePrice)
                : safeVal / safePrice;
            netDelta = math.max(0.0, grossUsdt - usdtFee);
            totalLyd = safeVal;
          } else {
            grossUsdt = feeCurrency == FeeCurrency.lyd
                ? (safeVal + lydFee) / safePrice
                : safeVal / safePrice;
            netDelta = -(grossUsdt + usdtFee);
            totalLyd = safeVal;
          }
        }
      case TxEntryMode.byGrossUsdt:
        grossUsdt = safeVal;
        if (isInflow) {
          netDelta = math.max(0.0, grossUsdt - usdtFee);
          totalLyd = (grossUsdt * safePrice) + lydFee;
        } else {
          netDelta = -(grossUsdt + usdtFee);
          totalLyd = math.max(0.0, (grossUsdt * safePrice) - lydFee);
        }
      case TxEntryMode.byNetUsdt:
        if (isInflow) {
          grossUsdt = safeVal + usdtFee;
          netDelta = safeVal;
          totalLyd = (grossUsdt * safePrice) + lydFee;
        } else {
          grossUsdt = math.max(0.0, safeVal - usdtFee);
          netDelta = -safeVal;
          totalLyd = math.max(0.0, (grossUsdt * safePrice) - lydFee);
        }
    }

    return ResolvedTxInput(
      grossUsdt: grossUsdt,
      netWalletUsdtDelta: netDelta,
      totalLyd: totalLyd,
      priceLyd: safePrice,
      feeAmount: safeFee,
      feeCurrency: feeCurrency,
    );
  }

  static WalletSummary calculate(
    List<WalletTransaction> transactions,
    double liveSellPriceLyd,
  ) {
    final sorted = List<WalletTransaction>.from(transactions)
      ..sort((a, b) {
        final cmp = a.timestampUtc.compareTo(b.timestampUtc);
        if (cmp != 0) return cmp;
        return (a.id ?? 0).compareTo(b.id ?? 0);
      });

    var currentUsdt = 0.0;
    var holdingCostLyd = 0.0;
    var totalInLyd = 0.0;
    var totalOutLyd = 0.0;
    var realizedPnlLyd = 0.0;

    final evaluatedAsc = <EvaluatedTransaction>[];

    for (final tx in sorted) {
      final usdt = math.max(0.0, tx.usdtAmount);
      final price = math.max(0.0, tx.priceLyd);
      final fee = math.max(0.0, tx.feeAmount);
      final usdtFee = tx.feeCurrency == FeeCurrency.usdt ? fee : 0.0;
      final lydFee = tx.feeCurrency == FeeCurrency.lyd ? fee : 0.0;

      double? txRealized;

      switch (tx.type) {
        case WalletTxType.buy:
          final netUsdt = math.max(0.0, usdt - usdtFee);
          final costLyd = (usdt * price) + lydFee;
          currentUsdt += netUsdt;
          holdingCostLyd += costLyd;
          totalInLyd += costLyd;

        case WalletTxType.sell:
          final usdtOut = usdt + usdtFee;
          final proceedsLyd = math.max(0.0, (usdt * price) - lydFee);
          final avgCost = currentUsdt > 0 ? holdingCostLyd / currentUsdt : 0.0;
          final matchedUsdt = math.min(usdtOut, currentUsdt);
          final soldCost = avgCost * matchedUsdt;
          final pnl = proceedsLyd - soldCost;
          txRealized = pnl;

          currentUsdt = math.max(0.0, currentUsdt - usdtOut);
          holdingCostLyd = math.max(0.0, holdingCostLyd - soldCost);
          if (currentUsdt <= 1e-9) {
            currentUsdt = 0.0;
            holdingCostLyd = 0.0;
          }
          totalOutLyd += proceedsLyd;
          realizedPnlLyd += pnl;

        case WalletTxType.deposit:
          final netUsdt = math.max(0.0, usdt - usdtFee);
          currentUsdt += netUsdt;
          if (price > 0) {
            final costLyd = (usdt * price) + lydFee;
            holdingCostLyd += costLyd;
            totalInLyd += costLyd;
          }

        case WalletTxType.withdraw:
          final usdtOut = usdt + usdtFee;
          final avgCost = currentUsdt > 0 ? holdingCostLyd / currentUsdt : 0.0;
          final matchedUsdt = math.min(usdtOut, currentUsdt);
          final removedCost = avgCost * matchedUsdt;
          currentUsdt = math.max(0.0, currentUsdt - usdtOut);
          holdingCostLyd = math.max(0.0, holdingCostLyd - removedCost);
          if (currentUsdt <= 1e-9) {
            currentUsdt = 0.0;
            holdingCostLyd = 0.0;
          }
          if (price > 0) {
            final proceedsLyd = math.max(0.0, (usdt * price) - lydFee);
            final pnl = proceedsLyd - removedCost;
            txRealized = pnl;
            totalOutLyd += proceedsLyd;
            realizedPnlLyd += pnl;
          }
      }

      final avgCostAfter = currentUsdt > 0 ? holdingCostLyd / currentUsdt : 0.0;
      evaluatedAsc.add(
        EvaluatedTransaction(
          transaction: tx,
          avgCostAfterLyd: avgCostAfter,
          balanceAfterUsdt: currentUsdt,
          realizedPnlLyd: txRealized,
        ),
      );
    }

    final avgCostLyd = currentUsdt > 0 ? holdingCostLyd / currentUsdt : 0.0;
    final effectiveLivePrice = liveSellPriceLyd > 0 ? liveSellPriceLyd : 0.0;
    final currentMarketValueLyd = currentUsdt * effectiveLivePrice;

    final unrealizedPnlLyd = currentMarketValueLyd - holdingCostLyd;
    final unrealizedPnlPercent =
        holdingCostLyd > 0 ? (unrealizedPnlLyd / holdingCostLyd) * 100.0 : 0.0;

    final totalNetPnlLyd = (totalOutLyd + currentMarketValueLyd) - totalInLyd;
    final totalNetPnlPercent =
        totalInLyd > 0 ? (totalNetPnlLyd / totalInLyd) * 100.0 : 0.0;

    return WalletSummary(
      currentUsdt: currentUsdt,
      avgCostLyd: avgCostLyd,
      holdingCostLyd: holdingCostLyd,
      liveSellPriceLyd: effectiveLivePrice,
      currentMarketValueLyd: currentMarketValueLyd,
      totalInLyd: totalInLyd,
      totalOutLyd: totalOutLyd,
      realizedPnlLyd: realizedPnlLyd,
      unrealizedPnlLyd: unrealizedPnlLyd,
      unrealizedPnlPercent: unrealizedPnlPercent,
      totalNetPnlLyd: totalNetPnlLyd,
      totalNetPnlPercent: totalNetPnlPercent,
      evaluatedTransactions: evaluatedAsc.reversed.toList(),
    );
  }
}
