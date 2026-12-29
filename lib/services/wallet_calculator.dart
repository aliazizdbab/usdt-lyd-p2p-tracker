import 'dart:math' as math;

import '../models/wallet_transaction.dart';

class EvaluatedTransaction {
  const EvaluatedTransaction({
    required this.transaction,
    required this.avgCostAfterLyd,
    required this.balanceAfterUsdt,
    required this.realizedPnlLyd,
    this.realizedPnlPercent,
    this.livePnlLyd,
    this.livePnlPercent,
    this.dipRebuyGainLyd,
    this.dipRebuyGainPercent,
    this.referenceSellPriceLyd,
    this.cashBalanceAfterLyd = 0.0,
    this.usedWalletCashLyd = 0.0,
    this.externalInflowLyd = 0.0,
  });

  final WalletTransaction transaction;
  final double avgCostAfterLyd;
  final double balanceAfterUsdt;

  /// Populated for sell (and withdraw when a LYD price is recorded).
  final double? realizedPnlLyd;

  /// Realized P&L percentage vs average cost basis at time of sale/withdraw.
  final double? realizedPnlPercent;

  /// Live unrealized P&L for buy (and priced deposit) lots against liveSellPrice.
  final double? livePnlLyd;

  /// Live unrealized P&L percentage for buy (and priced deposit) lots.
  final double? livePnlPercent;

  /// Gain/loss vs prior wallet-cash sell price when re-buying during a dip.
  final double? dipRebuyGainLyd;
  final double? dipRebuyGainPercent;
  final double? referenceSellPriceLyd;

  /// Wallet LYD cash balance remaining right after this transaction.
  final double cashBalanceAfterLyd;

  /// How much LYD was drawn from internal wallet cash for this buy.
  final double usedWalletCashLyd;

  /// How much fresh external LYD capital entered on this transaction.
  final double externalInflowLyd;

  /// Unified P&L value to display on a transaction row (realized for sell/withdraw,
  /// live unrealized for buy/deposit).
  double? get displayPnlLyd => realizedPnlLyd ?? livePnlLyd;

  /// Unified P&L percentage to display on a transaction row.
  double? get displayPnlPercent => realizedPnlPercent ?? livePnlPercent;
}

class WalletSummary {
  const WalletSummary({
    required this.currentUsdt,
    required this.avgCostLyd,
    required this.holdingCostLyd,
    required this.liveSellPriceLyd,
    required this.currentMarketValueLyd,
    this.currentLydCash = 0.0,
    double? totalEquityLyd,
    required this.totalInLyd,
    required this.totalOutLyd,
    required this.realizedPnlLyd,
    required this.unrealizedPnlLyd,
    required this.unrealizedPnlPercent,
    required this.totalNetPnlLyd,
    required this.totalNetPnlPercent,
    this.dipTradingGainLyd = 0.0,
    required this.evaluatedTransactions,
  }) : totalEquityLyd = totalEquityLyd ?? (currentMarketValueLyd + currentLydCash);

  final double currentUsdt;
  final double avgCostLyd;
  final double holdingCostLyd;
  final double liveSellPriceLyd;

  /// Market value of current USDT holdings alone (`currentUsdt * liveSellPriceLyd`).
  final double currentMarketValueLyd;

  /// Liquid LYD cash held inside the wallet (from LYD deposits & walletCash sells).
  final double currentLydCash;

  /// Combined total portfolio value (`currentMarketValueLyd + currentLydCash`).
  final double totalEquityLyd;

  /// External LYD capital injected into the wallet (never double-counts recycled cash).
  final double totalInLyd;

  /// External LYD capital withdrawn out of the wallet.
  final double totalOutLyd;

  final double realizedPnlLyd;
  final double unrealizedPnlLyd;
  final double unrealizedPnlPercent;

  final double totalNetPnlLyd;
  final double totalNetPnlPercent;

  /// Cumulative LYD saved via dip re-entries from wallet cash below prior sell price.
  final double dipTradingGainLyd;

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

    if (type.isLydOnly) {
      final lydFee = feeCurrency == FeeCurrency.lyd ? safeFee : 0.0;
      final totalLyd = type == WalletTxType.depositLyd
          ? safeVal
          : math.max(0.0, safeVal - lydFee);
      return ResolvedTxInput(
        grossUsdt: 0.0,
        netWalletUsdtDelta: 0.0,
        totalLyd: totalLyd,
        priceLyd: safeVal,
        feeAmount: lydFee,
        feeCurrency: FeeCurrency.lyd,
      );
    }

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

  /// Smart one-click reclassifier for historical transactions:
  /// - Sells become `walletCash` (proceeds stay in wallet for dip re-entry).
  /// - Initial buys while cash pool is empty stay `external` (original capital).
  /// - Subsequent buys after a sell become `walletCash` (recycling proceeds;
  ///   any excess above available cash is automatically accounted as external).
  static List<WalletTransaction> smartAutoClassify(
    List<WalletTransaction> transactions,
  ) {
    final sorted = List<WalletTransaction>.from(transactions)
      ..sort((a, b) {
        final cmp = a.timestampUtc.compareTo(b.timestampUtc);
        if (cmp != 0) return cmp;
        return (a.id ?? 0).compareTo(b.id ?? 0);
      });

    var simCashLyd = 0.0;
    final result = <WalletTransaction>[];

    for (final tx in sorted) {
      final fee = math.max(0.0, tx.feeAmount);
      final lydFee = tx.feeCurrency == FeeCurrency.lyd ? fee : 0.0;

      switch (tx.type) {
        case WalletTxType.buy:
          final costLyd = (math.max(0.0, tx.usdtAmount) * math.max(0.0, tx.priceLyd)) + lydFee;
          if (simCashLyd > 1e-6) {
            final used = math.min(simCashLyd, costLyd);
            simCashLyd = math.max(0.0, simCashLyd - used);
            result.add(tx.copyWith(fundingMode: TxFundingMode.walletCash));
          } else {
            result.add(tx.copyWith(fundingMode: TxFundingMode.external));
          }

        case WalletTxType.sell:
          final proceedsLyd = math.max(
            0.0,
            (math.max(0.0, tx.usdtAmount) * math.max(0.0, tx.priceLyd)) - lydFee,
          );
          simCashLyd += proceedsLyd;
          result.add(tx.copyWith(fundingMode: TxFundingMode.walletCash));

        case WalletTxType.depositLyd:
          simCashLyd += math.max(0.0, math.max(0.0, tx.priceLyd) - lydFee);
          result.add(tx);

        case WalletTxType.withdrawLyd:
          simCashLyd = math.max(0.0, simCashLyd - math.max(0.0, tx.priceLyd));
          result.add(tx);

        case WalletTxType.deposit:
        case WalletTxType.withdraw:
          result.add(tx);
      }
    }
    return result;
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

    final effectiveLivePrice =
        (liveSellPriceLyd.isFinite && liveSellPriceLyd > 0)
            ? liveSellPriceLyd
            : 0.0;

    var currentUsdt = 0.0;
    var holdingCostLyd = 0.0;
    var currentLydCash = 0.0;
    var totalInLyd = 0.0;
    var totalOutLyd = 0.0;
    var realizedPnlLyd = 0.0;
    var dipTradingGainLyd = 0.0;
    var lastCashSellPriceLyd = 0.0;

    final evaluatedAsc = <EvaluatedTransaction>[];

    for (final tx in sorted) {
      final usdt = math.max(0.0, tx.usdtAmount);
      final price = math.max(0.0, tx.priceLyd);
      final fee = math.max(0.0, tx.feeAmount);
      final usdtFee = tx.feeCurrency == FeeCurrency.usdt ? fee : 0.0;
      final lydFee = tx.feeCurrency == FeeCurrency.lyd ? fee : 0.0;

      double? txRealized;
      double? txRealizedPct;
      double? txLivePnl;
      double? txLivePnlPct;
      double? txDipGain;
      double? txDipGainPct;
      double? txRefSellPrice;
      var usedCashLyd = 0.0;
      var externalInLyd = 0.0;

      switch (tx.type) {
        case WalletTxType.buy:
          final netUsdt = math.max(0.0, usdt - usdtFee);
          final costLyd = (usdt * price) + lydFee;
          currentUsdt += netUsdt;
          holdingCostLyd += costLyd;

          if (tx.fundingMode == TxFundingMode.walletCash) {
            usedCashLyd = math.min(currentLydCash, costLyd);
            externalInLyd = math.max(0.0, costLyd - usedCashLyd);
            currentLydCash = math.max(0.0, currentLydCash - usedCashLyd);
            totalInLyd += externalInLyd;

            if (usedCashLyd > 1e-6 &&
                lastCashSellPriceLyd > 0 &&
                netUsdt > 0 &&
                costLyd > 0) {
              final effectiveUnitCost = costLyd / netUsdt;
              final cashRatio = (usedCashLyd / costLyd).clamp(0.0, 1.0);
              final reboughtUsdt = netUsdt * cashRatio;
              final deltaPerUsdt = lastCashSellPriceLyd - effectiveUnitCost;
              txDipGain = deltaPerUsdt * reboughtUsdt;
              txDipGainPct = (deltaPerUsdt / lastCashSellPriceLyd) * 100.0;
              txRefSellPrice = lastCashSellPriceLyd;
              if (txDipGain > 0) {
                dipTradingGainLyd += txDipGain;
              }
            }
            if (currentLydCash <= 1e-6) {
              currentLydCash = 0.0;
              lastCashSellPriceLyd = 0.0;
            }
          } else {
            externalInLyd = costLyd;
            totalInLyd += costLyd;
          }

          if (effectiveLivePrice > 0 && costLyd > 0 && netUsdt > 0) {
            txLivePnl = (netUsdt * effectiveLivePrice) - costLyd;
            txLivePnlPct = (txLivePnl / costLyd) * 100.0;
          }

        case WalletTxType.sell:
          final usdtOut = usdt + usdtFee;
          final proceedsLyd = math.max(0.0, (usdt * price) - lydFee);
          final avgCost = currentUsdt > 0 ? holdingCostLyd / currentUsdt : 0.0;
          final matchedUsdt = math.min(usdtOut, currentUsdt);
          final soldCost = avgCost * matchedUsdt;
          final pnl = proceedsLyd - soldCost;
          txRealized = pnl;
          if (soldCost > 0) {
            txRealizedPct = (pnl / soldCost) * 100.0;
          } else if (proceedsLyd > 0) {
            txRealizedPct = 100.0;
          } else {
            txRealizedPct = 0.0;
          }

          currentUsdt = math.max(0.0, currentUsdt - usdtOut);
          holdingCostLyd = math.max(0.0, holdingCostLyd - soldCost);
          if (currentUsdt <= 1e-9) {
            currentUsdt = 0.0;
            holdingCostLyd = 0.0;
          }

          if (tx.fundingMode == TxFundingMode.walletCash) {
            currentLydCash += proceedsLyd;
            if (usdtOut > 0 && proceedsLyd > 0) {
              lastCashSellPriceLyd = proceedsLyd / usdtOut;
            }
          } else {
            totalOutLyd += proceedsLyd;
          }
          realizedPnlLyd += pnl;

        case WalletTxType.deposit:
          final netUsdt = math.max(0.0, usdt - usdtFee);
          currentUsdt += netUsdt;
          if (price > 0) {
            final costLyd = (usdt * price) + lydFee;
            holdingCostLyd += costLyd;
            externalInLyd = costLyd;
            totalInLyd += costLyd;
            if (effectiveLivePrice > 0 && costLyd > 0 && netUsdt > 0) {
              txLivePnl = (netUsdt * effectiveLivePrice) - costLyd;
              txLivePnlPct = (txLivePnl / costLyd) * 100.0;
            }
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
            txRealizedPct = removedCost > 0 ? (pnl / removedCost) * 100.0 : 0.0;
            totalOutLyd += proceedsLyd;
            realizedPnlLyd += pnl;
          }

        case WalletTxType.depositLyd:
          final netCash = math.max(0.0, price - lydFee);
          currentLydCash += netCash;
          externalInLyd = price;
          totalInLyd += price;

        case WalletTxType.withdrawLyd:
          final netOut = math.max(0.0, price - lydFee);
          currentLydCash = math.max(0.0, currentLydCash - price);
          if (currentLydCash <= 1e-6) {
            currentLydCash = 0.0;
            lastCashSellPriceLyd = 0.0;
          }
          totalOutLyd += netOut;
      }

      final avgCostAfter = currentUsdt > 0 ? holdingCostLyd / currentUsdt : 0.0;
      evaluatedAsc.add(
        EvaluatedTransaction(
          transaction: tx,
          avgCostAfterLyd: avgCostAfter,
          balanceAfterUsdt: currentUsdt,
          realizedPnlLyd: txRealized,
          realizedPnlPercent: txRealizedPct,
          livePnlLyd: txLivePnl,
          livePnlPercent: txLivePnlPct,
          dipRebuyGainLyd: txDipGain,
          dipRebuyGainPercent: txDipGainPct,
          referenceSellPriceLyd: txRefSellPrice,
          cashBalanceAfterLyd: currentLydCash,
          usedWalletCashLyd: usedCashLyd,
          externalInflowLyd: externalInLyd,
        ),
      );
    }

    final avgCostLyd = currentUsdt > 0 ? holdingCostLyd / currentUsdt : 0.0;
    final currentMarketValueLyd = currentUsdt * effectiveLivePrice;
    final totalEquityLyd = currentMarketValueLyd + currentLydCash;

    final unrealizedPnlLyd = currentMarketValueLyd - holdingCostLyd;
    final unrealizedPnlPercent =
        holdingCostLyd > 0 ? (unrealizedPnlLyd / holdingCostLyd) * 100.0 : 0.0;

    final totalNetPnlLyd = (totalOutLyd + totalEquityLyd) - totalInLyd;
    final totalNetPnlPercent =
        totalInLyd > 0 ? (totalNetPnlLyd / totalInLyd) * 100.0 : 0.0;

    return WalletSummary(
      currentUsdt: currentUsdt,
      avgCostLyd: avgCostLyd,
      holdingCostLyd: holdingCostLyd,
      liveSellPriceLyd: effectiveLivePrice,
      currentMarketValueLyd: currentMarketValueLyd,
      currentLydCash: currentLydCash,
      totalEquityLyd: totalEquityLyd,
      totalInLyd: totalInLyd,
      totalOutLyd: totalOutLyd,
      realizedPnlLyd: realizedPnlLyd,
      unrealizedPnlLyd: unrealizedPnlLyd,
      unrealizedPnlPercent: unrealizedPnlPercent,
      totalNetPnlLyd: totalNetPnlLyd,
      totalNetPnlPercent: totalNetPnlPercent,
      dipTradingGainLyd: dipTradingGainLyd,
      evaluatedTransactions: evaluatedAsc.reversed.toList(),
    );
  }
}
