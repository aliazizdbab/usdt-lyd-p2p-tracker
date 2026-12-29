import 'dart:math' as math;

import '../models/price_snapshot.dart';
import '../models/wallet_transaction.dart';

enum PortfolioChartMode { lydValue, usdtBalance, pnlLyd }

enum PortfolioTimeframe {
  d1,
  d7,
  m1,
  m6,
  y1;

  Duration get duration {
    switch (this) {
      case PortfolioTimeframe.d1:
        return const Duration(days: 1);
      case PortfolioTimeframe.d7:
        return const Duration(days: 7);
      case PortfolioTimeframe.m1:
        return const Duration(days: 30);
      case PortfolioTimeframe.m6:
        return const Duration(days: 180);
      case PortfolioTimeframe.y1:
        return const Duration(days: 365);
    }
  }
}

class PortfolioCurvePoint {
  const PortfolioCurvePoint({
    required this.timestampUtc,
    required this.timestampLibya,
    required this.lydValue,
    required this.usdtBalance,
    required this.pnlLyd,
    required this.sellPriceLyd,
    this.lydCashBalance = 0.0,
  });

  final DateTime timestampUtc;
  final String timestampLibya;
  final double lydValue;
  final double usdtBalance;
  final double pnlLyd;
  final double sellPriceLyd;
  final double lydCashBalance;

  double valueFor(PortfolioChartMode mode) {
    switch (mode) {
      case PortfolioChartMode.lydValue:
        return lydValue;
      case PortfolioChartMode.usdtBalance:
        return usdtBalance;
      case PortfolioChartMode.pnlLyd:
        return pnlLyd;
    }
  }
}

class PortfolioCurveData {
  const PortfolioCurveData({
    required this.points,
    required this.minVal,
    required this.maxVal,
    required this.minIndex,
    required this.maxIndex,
    required this.latest,
  });

  final List<PortfolioCurvePoint> points;
  final double minVal;
  final double maxVal;
  final int minIndex;
  final int maxIndex;
  final PortfolioCurvePoint latest;
}

class TodayPnlResult {
  const TodayPnlResult({
    required this.pnlLyd,
    required this.pnlPercent,
  });

  final double pnlLyd;
  final double pnlPercent;
}

class _RunningWalletState {
  double currentUsdt = 0.0;
  double holdingCostLyd = 0.0;
  double currentLydCash = 0.0;
  double totalInLyd = 0.0;
  double totalOutLyd = 0.0;
  double lastTxPrice = 0.0;

  void apply(WalletTransaction tx) {
    final usdt = math.max(0.0, tx.usdtAmount);
    final price = math.max(0.0, tx.priceLyd);
    final fee = math.max(0.0, tx.feeAmount);
    final usdtFee = tx.feeCurrency == FeeCurrency.usdt ? fee : 0.0;
    final lydFee = tx.feeCurrency == FeeCurrency.lyd ? fee : 0.0;

    if (!tx.type.isLydOnly && price > 0) {
      lastTxPrice = price;
    }

    switch (tx.type) {
      case WalletTxType.buy:
        final netUsdt = math.max(0.0, usdt - usdtFee);
        final costLyd = (usdt * price) + lydFee;
        currentUsdt += netUsdt;
        holdingCostLyd += costLyd;
        if (tx.fundingMode == TxFundingMode.walletCash) {
          final usedCash = math.min(currentLydCash, costLyd);
          final externalAdded = math.max(0.0, costLyd - usedCash);
          currentLydCash = math.max(0.0, currentLydCash - usedCash);
          if (currentLydCash <= 1e-6) currentLydCash = 0.0;
          totalInLyd += externalAdded;
        } else {
          totalInLyd += costLyd;
        }

      case WalletTxType.sell:
        final usdtOut = usdt + usdtFee;
        final proceedsLyd = math.max(0.0, (usdt * price) - lydFee);
        final avgCost = currentUsdt > 0 ? holdingCostLyd / currentUsdt : 0.0;
        final matchedUsdt = math.min(usdtOut, currentUsdt);
        final soldCost = avgCost * matchedUsdt;

        currentUsdt = math.max(0.0, currentUsdt - usdtOut);
        holdingCostLyd = math.max(0.0, holdingCostLyd - soldCost);
        if (currentUsdt <= 1e-9) {
          currentUsdt = 0.0;
          holdingCostLyd = 0.0;
        }
        if (tx.fundingMode == TxFundingMode.walletCash) {
          currentLydCash += proceedsLyd;
        } else {
          totalOutLyd += proceedsLyd;
        }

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
          totalOutLyd += proceedsLyd;
        }

      case WalletTxType.depositLyd:
        final netCash = math.max(0.0, price - lydFee);
        currentLydCash += netCash;
        totalInLyd += price;

      case WalletTxType.withdrawLyd:
        final netOut = math.max(0.0, price - lydFee);
        currentLydCash = math.max(0.0, currentLydCash - price);
        if (currentLydCash <= 1e-6) currentLydCash = 0.0;
        totalOutLyd += netOut;
    }
  }
}

class PortfolioCurveCalculator {
  PortfolioCurveCalculator._();

  static List<WalletTransaction> _sortTransactions(
    List<WalletTransaction> transactions,
  ) {
    final sorted = List<WalletTransaction>.from(transactions)
      ..sort((a, b) {
        final cmp = a.timestampUtc.compareTo(b.timestampUtc);
        if (cmp != 0) return cmp;
        return (a.id ?? 0).compareTo(b.id ?? 0);
      });
    return sorted;
  }

  static List<PriceSnapshot> _sortValidSnapshots(
    List<PriceSnapshot> snapshots,
  ) {
    final valid = snapshots
        .where((s) => s.sellBestPrice.isFinite && s.sellBestPrice > 0)
        .toList()
      ..sort((a, b) => a.timestampUtc.compareTo(b.timestampUtc));
    return valid;
  }

  static List<DateTime> _downsampleDates(List<DateTime> input, int maxCount) {
    if (input.length <= maxCount || maxCount < 2) return input;
    final out = <DateTime>[];
    final step = (input.length - 1) / (maxCount - 1);
    for (var i = 0; i < maxCount - 1; i++) {
      out.add(input[(i * step).round()]);
    }
    out.add(input.last);
    return out;
  }

  static PortfolioCurveData buildCurve({
    required List<WalletTransaction> transactions,
    required List<PriceSnapshot> snapshots,
    required double liveSellPriceLyd,
    required PortfolioTimeframe timeframe,
    required PortfolioChartMode mode,
    DateTime? nowUtc,
    int maxPoints = 120,
  }) {
    final sortedTxs = _sortTransactions(transactions);
    final sortedSnaps = _sortValidSnapshots(snapshots);
    final safeLivePrice =
        liveSellPriceLyd.isFinite && liveSellPriceLyd > 0 ? liveSellPriceLyd : 0.0;

    final now = (nowUtc ?? DateTime.now().toUtc()).toUtc();
    final cutoff = now.subtract(timeframe.duration);

    final snapTimesInWindow = <DateTime>[];
    for (final s in sortedSnaps) {
      if (s.timestampUtc.isAfter(cutoff) && s.timestampUtc.isBefore(now)) {
        snapTimesInWindow.add(s.timestampUtc.toUtc());
      }
    }
    final sampledSnapTimes = _downsampleDates(
      snapTimesInWindow,
      math.max(2, maxPoints),
    );

    final candidateMap = <int, DateTime>{
      cutoff.microsecondsSinceEpoch: cutoff,
      now.microsecondsSinceEpoch: now,
    };

    for (final t in sampledSnapTimes) {
      candidateMap[t.microsecondsSinceEpoch] = t;
    }

    for (final tx in sortedTxs) {
      final ts = tx.timestampUtc.toUtc();
      if (ts.isAfter(cutoff) && ts.isBefore(now)) {
        candidateMap[ts.microsecondsSinceEpoch] = ts;
        final preStep = ts.subtract(const Duration(milliseconds: 1));
        if (preStep.isAfter(cutoff)) {
          candidateMap[preStep.microsecondsSinceEpoch] = preStep;
        }
      }
    }

    final timestamps = candidateMap.values.toList()
      ..sort((a, b) => a.compareTo(b));

    final state = _RunningWalletState();
    var txIdx = 0;
    var snapIdx = 0;
    var lastSnapSellPrice = 0.0;

    final points = <PortfolioCurvePoint>[];
    final nowMicros = now.microsecondsSinceEpoch;

    for (final t in timestamps) {
      while (txIdx < sortedTxs.length &&
          !sortedTxs[txIdx].timestampUtc.toUtc().isAfter(t)) {
        state.apply(sortedTxs[txIdx]);
        txIdx++;
      }

      while (snapIdx < sortedSnaps.length &&
          !sortedSnaps[snapIdx].timestampUtc.toUtc().isAfter(t)) {
        lastSnapSellPrice = sortedSnaps[snapIdx].sellBestPrice;
        snapIdx++;
      }

      final isNow = t.microsecondsSinceEpoch == nowMicros;
      double priceAtT;
      if (isNow && safeLivePrice > 0) {
        priceAtT = safeLivePrice;
      } else if (lastSnapSellPrice > 0) {
        priceAtT = lastSnapSellPrice;
      } else if (state.lastTxPrice > 0) {
        priceAtT = state.lastTxPrice;
      } else {
        priceAtT = safeLivePrice;
      }

      final lydValue = (state.currentUsdt * priceAtT) + state.currentLydCash;
      final pnlLyd = (state.totalOutLyd + lydValue) - state.totalInLyd;

      points.add(
        PortfolioCurvePoint(
          timestampUtc: t,
          timestampLibya: PriceSnapshot.formatLibyaTime(t),
          lydValue: lydValue.isFinite ? lydValue : 0.0,
          usdtBalance: state.currentUsdt.isFinite ? state.currentUsdt : 0.0,
          pnlLyd: pnlLyd.isFinite ? pnlLyd : 0.0,
          sellPriceLyd: priceAtT.isFinite ? priceAtT : 0.0,
          lydCashBalance: state.currentLydCash.isFinite ? state.currentLydCash : 0.0,
        ),
      );
    }

    var minVal = points.first.valueFor(mode);
    var maxVal = minVal;
    var minIndex = 0;
    var maxIndex = 0;

    for (var i = 1; i < points.length; i++) {
      final v = points[i].valueFor(mode);
      if (v < minVal) {
        minVal = v;
        minIndex = i;
      }
      if (v >= maxVal) {
        maxVal = v;
        maxIndex = i;
      }
    }

    return PortfolioCurveData(
      points: points,
      minVal: minVal,
      maxVal: maxVal,
      minIndex: minIndex,
      maxIndex: maxIndex,
      latest: points.last,
    );
  }

  static TodayPnlResult computeTodayPnl({
    required List<WalletTransaction> transactions,
    required List<PriceSnapshot> snapshots,
    required double liveSellPriceLyd,
    DateTime? nowUtc,
  }) {
    final sortedTxs = _sortTransactions(transactions);
    final sortedSnaps = _sortValidSnapshots(snapshots);
    final safeLivePrice =
        liveSellPriceLyd.isFinite && liveSellPriceLyd > 0 ? liveSellPriceLyd : 0.0;

    final now = (nowUtc ?? DateTime.now().toUtc()).toUtc();
    final libyaNow = now.add(const Duration(hours: 2));
    final refUtc = DateTime.utc(libyaNow.year, libyaNow.month, libyaNow.day)
        .subtract(const Duration(hours: 2));

    // State at start of Libya day (00:00 UTC+2).
    final refState = _RunningWalletState();
    var txIdx = 0;
    while (txIdx < sortedTxs.length &&
        !sortedTxs[txIdx].timestampUtc.toUtc().isAfter(refUtc)) {
      refState.apply(sortedTxs[txIdx]);
      txIdx++;
    }

    double snapAtOrBeforeRef = 0.0;
    double firstSnapAfterRef = 0.0;
    for (final s in sortedSnaps) {
      if (!s.timestampUtc.toUtc().isAfter(refUtc)) {
        snapAtOrBeforeRef = s.sellBestPrice;
      } else if (firstSnapAfterRef == 0.0) {
        firstSnapAfterRef = s.sellBestPrice;
      }
    }

    final refPrice = snapAtOrBeforeRef > 0
        ? snapAtOrBeforeRef
        : (firstSnapAfterRef > 0
            ? firstSnapAfterRef
            : (refState.lastTxPrice > 0 ? refState.lastTxPrice : safeLivePrice));

    final valueAtRef = (refState.currentUsdt * refPrice) + refState.currentLydCash;
    final netPnlAtRef = (refState.totalOutLyd + valueAtRef) - refState.totalInLyd;
    final totalInAtRef = refState.totalInLyd;

    // Advance state through now.
    final nowState = _RunningWalletState()
      ..currentUsdt = refState.currentUsdt
      ..holdingCostLyd = refState.holdingCostLyd
      ..currentLydCash = refState.currentLydCash
      ..totalInLyd = refState.totalInLyd
      ..totalOutLyd = refState.totalOutLyd
      ..lastTxPrice = refState.lastTxPrice;

    while (txIdx < sortedTxs.length &&
        !sortedTxs[txIdx].timestampUtc.toUtc().isAfter(now)) {
      nowState.apply(sortedTxs[txIdx]);
      txIdx++;
    }

    final effectiveNowPrice =
        safeLivePrice > 0 ? safeLivePrice : (nowState.lastTxPrice > 0 ? nowState.lastTxPrice : refPrice);
    final valueNow = (nowState.currentUsdt * effectiveNowPrice) + nowState.currentLydCash;
    final netPnlNow = (nowState.totalOutLyd + valueNow) - nowState.totalInLyd;
    final totalInNow = nowState.totalInLyd;

    final todayPnlLyd = netPnlNow - netPnlAtRef;
    final newInflowsToday = math.max(0.0, totalInNow - totalInAtRef);
    final baseCapital = valueAtRef + newInflowsToday;
    final pnlPercent =
        baseCapital > 0 ? (todayPnlLyd / baseCapital) * 100.0 : 0.0;

    return TodayPnlResult(
      pnlLyd: todayPnlLyd.isFinite ? todayPnlLyd : 0.0,
      pnlPercent: pnlPercent.isFinite ? pnlPercent : 0.0,
    );
  }
}
