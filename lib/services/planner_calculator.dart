import 'dart:math' as math;

import '../models/saved_plan.dart';

// ==================== 1. DCA BUY ====================

class DcaStepRow {
  const DcaStepRow({
    required this.stepIndex,
    required this.priceLyd,
    required this.weightPercent,
    required this.lydToSpend,
    required this.usdtBought,
    required this.cumulativeUsdt,
    required this.cumulativeCostLyd,
    required this.newAvgCostLyd,
    required this.breakEvenSellPriceLyd,
  });

  final int stepIndex;
  final double priceLyd;
  final double weightPercent;
  final double lydToSpend;
  final double usdtBought;
  final double cumulativeUsdt;
  final double cumulativeCostLyd;
  final double newAvgCostLyd;
  final double breakEvenSellPriceLyd;
}

class DcaPlanResult {
  const DcaPlanResult({
    required this.steps,
    required this.totalBudgetLyd,
    required this.totalNewUsdt,
    required this.finalTotalUsdt,
    required this.finalTotalCostLyd,
    required this.finalAvgCostLyd,
    required this.breakEvenSellPriceLyd,
    required this.avgCostImprovementPercent,
  });

  final List<DcaStepRow> steps;
  final double totalBudgetLyd;
  final double totalNewUsdt;
  final double finalTotalUsdt;
  final double finalTotalCostLyd;
  final double finalAvgCostLyd;
  final double breakEvenSellPriceLyd;
  final double avgCostImprovementPercent;
}

// ==================== 2. TARGET AVERAGE COST ====================

class TargetAvgResult {
  const TargetAvgResult({
    required this.isValid,
    this.neededUsdt = 0,
    this.neededLyd = 0,
    this.finalTotalUsdt = 0,
    this.errorCode,
  });

  final bool isValid;
  final double neededUsdt;
  final double neededLyd;
  final double finalTotalUsdt;

  /// 'no_holding' | 'invalid_price' | 'target_not_lower' | 'target_below_buy'
  final String? errorCode;
}

// ==================== 3. TAKE-PROFIT LADDER ====================

class TakeProfitTierInput {
  const TakeProfitTierInput({
    required this.percentToSell,
    required this.targetSellPriceLyd,
  });

  final double percentToSell;
  final double targetSellPriceLyd;
}

class TakeProfitTierRow {
  const TakeProfitTierRow({
    required this.tierIndex,
    required this.percentToSell,
    required this.targetSellPriceLyd,
    required this.usdtToSell,
    required this.grossLyd,
    required this.netLyd,
    required this.costBasisLyd,
    required this.profitLyd,
    required this.profitPercent,
    required this.cumulativeCashOutLyd,
    required this.remainingUsdt,
    required this.capitalRecoveredHere,
  });

  final int tierIndex;
  final double percentToSell;
  final double targetSellPriceLyd;
  final double usdtToSell;
  final double grossLyd;
  final double netLyd;
  final double costBasisLyd;
  final double profitLyd;
  final double profitPercent;
  final double cumulativeCashOutLyd;
  final double remainingUsdt;
  final bool capitalRecoveredHere;
}

class TakeProfitPlanResult {
  const TakeProfitPlanResult({
    required this.rows,
    required this.initialCostLyd,
    required this.totalUsdtPlanned,
    required this.totalNetCashOutLyd,
    required this.totalProfitLyd,
    required this.totalProfitPercent,
    required this.remainingUsdt,
    required this.capitalRecoveredTierIndex,
    required this.houseMoneyUsdt,
  });

  final List<TakeProfitTierRow> rows;
  final double initialCostLyd;
  final double totalUsdtPlanned;
  final double totalNetCashOutLyd;
  final double totalProfitLyd;
  final double totalProfitPercent;
  final double remainingUsdt;
  final int? capitalRecoveredTierIndex;
  final double houseMoneyUsdt;
}

// ==================== 4. CAPITAL & SPREAD RISK ====================

class CapitalRiskResult {
  const CapitalRiskResult({
    required this.trueBreakEvenSellLyd,
    required this.spreadCostPer100Usdt,
    required this.requiredGainPercentToBreakEven,
    required this.coreLyd,
    required this.coreUsdt,
    required this.activeLyd,
    required this.activeUsdt,
    required this.dipReserveLyd,
    required this.dipReserveUsdt,
    required this.maxRiskLyd,
    required this.netProfitPerUsdt,
    required this.requiredUsdtForTargetProfit,
    required this.requiredCapitalLydForTargetProfit,
  });

  final double trueBreakEvenSellLyd;
  final double spreadCostPer100Usdt;
  final double requiredGainPercentToBreakEven;

  final double coreLyd;
  final double coreUsdt;
  final double activeLyd;
  final double activeUsdt;
  final double dipReserveLyd;
  final double dipReserveUsdt;
  final double maxRiskLyd;

  final double netProfitPerUsdt;
  final double requiredUsdtForTargetProfit;
  final double requiredCapitalLydForTargetProfit;
}

// ==================== 5. WHAT-IF SCENARIO SIMULATOR ====================

class ScenarioPoint {
  const ScenarioPoint({
    required this.changePercent,
    required this.priceLyd,
    required this.holdingsValueLyd,
    required this.holdingsPnlLyd,
    required this.holdingsPnlPercent,
    required this.totalNetPnlLyd,
    required this.totalNetPnlPercent,
  });

  final double changePercent;
  final double priceLyd;
  final double holdingsValueLyd;
  final double holdingsPnlLyd;
  final double holdingsPnlPercent;
  final double totalNetPnlLyd;
  final double totalNetPnlPercent;
}

class ScenarioSimResult {
  const ScenarioSimResult({
    required this.selected,
    required this.table,
  });

  final ScenarioPoint selected;
  final List<ScenarioPoint> table;
}

// ==================== 6. CASH / CHECK / USDT ARBITRAGE ====================

enum ArbitragePair { cashVsCheck, cashVsUsdt, checkVsUsdt }

class ArbitrageResult {
  const ArbitrageResult({
    required this.pair,
    required this.amountUsd,
    required this.legALabelAr,
    required this.legALabelEn,
    required this.legBLabelAr,
    required this.legBLabelEn,
    required this.rateA,
    required this.rateB,
    required this.totalALyd,
    required this.totalBLyd,
    required this.grossDiffLyd,
    required this.grossDiffPercent,
    required this.feeCostLyd,
    required this.netDiffLyd,
    required this.netDiffPercent,
    required this.breakEvenRateB,
    required this.cheaperToBuyIsA,
  });

  final ArbitragePair pair;
  final double amountUsd;
  final String legALabelAr;
  final String legALabelEn;
  final String legBLabelAr;
  final String legBLabelEn;
  final double rateA;
  final double rateB;
  final double totalALyd;
  final double totalBLyd;
  final double grossDiffLyd;
  final double grossDiffPercent;
  final double feeCostLyd;
  final double netDiffLyd;
  final double netDiffPercent;
  final double breakEvenRateB;
  final bool cheaperToBuyIsA;
}

// ==================== CALCULATOR ====================

class PlannerCalculator {
  PlannerCalculator._();

  static DcaPlanResult calculateDca({
    required double existingUsdt,
    required double existingAvgCostLyd,
    required double budgetLyd,
    required double startPriceLyd,
    required double stepDropPercent,
    required int stepsCount,
    required DcaWeightMode weightMode,
    double feePercent = 0.0,
    double liveSpreadLyd = 0.0,
  }) {
    final safeSteps = stepsCount.clamp(2, 8);
    final safeBudget = math.max(0.0, budgetLyd);
    final safeStart = math.max(0.0, startPriceLyd);
    final safeDrop = stepDropPercent.clamp(0.0, 40.0);
    final feeFactor = (1.0 - (feePercent.clamp(0.0, 20.0) / 100.0));
    final safeExistingUsdt = math.max(0.0, existingUsdt);
    final safeExistingCost = safeExistingUsdt * math.max(0.0, existingAvgCostLyd);

    if (safeBudget <= 0 || safeStart <= 0) {
      return DcaPlanResult(
        steps: const [],
        totalBudgetLyd: safeBudget,
        totalNewUsdt: 0,
        finalTotalUsdt: safeExistingUsdt,
        finalTotalCostLyd: safeExistingCost,
        finalAvgCostLyd: safeExistingUsdt > 0
            ? safeExistingCost / safeExistingUsdt
            : 0,
        breakEvenSellPriceLyd: 0,
        avgCostImprovementPercent: 0,
      );
    }

    final weightDenom = weightMode == DcaWeightMode.equal
        ? safeSteps.toDouble()
        : (safeSteps * (safeSteps + 1)) / 2.0;

    var cumUsdt = safeExistingUsdt;
    var cumCost = safeExistingCost;
    var totalNewUsdt = 0.0;
    final rows = <DcaStepRow>[];

    for (var i = 0; i < safeSteps; i++) {
      final rawWeight = weightMode == DcaWeightMode.equal ? 1.0 : (i + 1.0);
      final weightFrac = rawWeight / weightDenom;
      final stepPrice = math.max(
        0.01,
        safeStart * (1.0 - ((safeDrop / 100.0) * i)),
      );
      final lydToSpend = safeBudget * weightFrac;
      final usdtBought = (lydToSpend / stepPrice) * feeFactor;

      cumUsdt += usdtBought;
      cumCost += lydToSpend;
      totalNewUsdt += usdtBought;

      final newAvg = cumUsdt > 0 ? cumCost / cumUsdt : 0.0;
      final breakEven =
          feeFactor > 0 ? (newAvg / feeFactor) + math.max(0.0, liveSpreadLyd) : newAvg;

      rows.add(
        DcaStepRow(
          stepIndex: i + 1,
          priceLyd: stepPrice,
          weightPercent: weightFrac * 100.0,
          lydToSpend: lydToSpend,
          usdtBought: usdtBought,
          cumulativeUsdt: cumUsdt,
          cumulativeCostLyd: cumCost,
          newAvgCostLyd: newAvg,
          breakEvenSellPriceLyd: breakEven,
        ),
      );
    }

    final finalAvg = cumUsdt > 0 ? cumCost / cumUsdt : 0.0;
    final baseAvg = safeExistingUsdt > 0 ? existingAvgCostLyd : safeStart;
    final improvementPct =
        baseAvg > 0 ? ((baseAvg - finalAvg) / baseAvg) * 100.0 : 0.0;

    return DcaPlanResult(
      steps: rows,
      totalBudgetLyd: safeBudget,
      totalNewUsdt: totalNewUsdt,
      finalTotalUsdt: cumUsdt,
      finalTotalCostLyd: cumCost,
      finalAvgCostLyd: finalAvg,
      breakEvenSellPriceLyd: rows.last.breakEvenSellPriceLyd,
      avgCostImprovementPercent: improvementPct,
    );
  }

  static TargetAvgResult calculateTargetAverage({
    required double existingUsdt,
    required double existingAvgCostLyd,
    required double buyPriceLyd,
    required double desiredAvgCostLyd,
  }) {
    if (existingUsdt <= 0 || existingAvgCostLyd <= 0) {
      return const TargetAvgResult(isValid: false, errorCode: 'no_holding');
    }
    if (buyPriceLyd <= 0 || desiredAvgCostLyd <= 0) {
      return const TargetAvgResult(isValid: false, errorCode: 'invalid_price');
    }
    if (desiredAvgCostLyd >= existingAvgCostLyd) {
      return const TargetAvgResult(
        isValid: false,
        errorCode: 'target_not_lower',
      );
    }
    if (desiredAvgCostLyd <= buyPriceLyd) {
      return const TargetAvgResult(
        isValid: false,
        errorCode: 'target_below_buy',
      );
    }

    final neededUsdt = existingUsdt *
        (existingAvgCostLyd - desiredAvgCostLyd) /
        (desiredAvgCostLyd - buyPriceLyd);
    final neededLyd = neededUsdt * buyPriceLyd;

    return TargetAvgResult(
      isValid: true,
      neededUsdt: neededUsdt,
      neededLyd: neededLyd,
      finalTotalUsdt: existingUsdt + neededUsdt,
    );
  }

  static TakeProfitPlanResult calculateTakeProfitLadder({
    required double holdingUsdt,
    required double avgCostLyd,
    required List<TakeProfitTierInput> tiers,
    double feePercent = 0.0,
  }) {
    final safeHolding = math.max(0.0, holdingUsdt);
    final safeCost = math.max(0.0, avgCostLyd);
    final initialCostLyd = safeHolding * safeCost;
    final feeFactor = 1.0 - (feePercent.clamp(0.0, 20.0) / 100.0);

    var remainingPct = 100.0;
    var remainingUsdt = safeHolding;
    var cumCashOut = 0.0;
    var totalUsdtPlanned = 0.0;
    var totalProfit = 0.0;
    int? recoveredTier;
    var houseMoneyUsdt = 0.0;

    final rows = <TakeProfitTierRow>[];
    for (var i = 0; i < tiers.length; i++) {
      final t = tiers[i];
      final effectivePct = math.min(math.max(0.0, t.percentToSell), remainingPct);
      final targetPrice = math.max(0.0, t.targetSellPriceLyd);
      final usdtToSell = safeHolding * (effectivePct / 100.0);
      final grossLyd = usdtToSell * targetPrice;
      final netLyd = grossLyd * feeFactor;
      final costBasis = usdtToSell * safeCost;
      final profitLyd = netLyd - costBasis;
      final profitPct = costBasis > 0 ? (profitLyd / costBasis) * 100.0 : 0.0;

      cumCashOut += netLyd;
      remainingPct = math.max(0.0, remainingPct - effectivePct);
      remainingUsdt = math.max(0.0, remainingUsdt - usdtToSell);
      totalUsdtPlanned += usdtToSell;
      totalProfit += profitLyd;

      final recoveredHere = recoveredTier == null &&
          initialCostLyd > 0 &&
          cumCashOut >= initialCostLyd;
      if (recoveredHere) {
        recoveredTier = i + 1;
        houseMoneyUsdt = remainingUsdt;
      }

      rows.add(
        TakeProfitTierRow(
          tierIndex: i + 1,
          percentToSell: effectivePct,
          targetSellPriceLyd: targetPrice,
          usdtToSell: usdtToSell,
          grossLyd: grossLyd,
          netLyd: netLyd,
          costBasisLyd: costBasis,
          profitLyd: profitLyd,
          profitPercent: profitPct,
          cumulativeCashOutLyd: cumCashOut,
          remainingUsdt: remainingUsdt,
          capitalRecoveredHere: recoveredHere,
        ),
      );
    }

    final soldCostBasis = totalUsdtPlanned * safeCost;
    final totalProfitPct =
        soldCostBasis > 0 ? (totalProfit / soldCostBasis) * 100.0 : 0.0;

    return TakeProfitPlanResult(
      rows: rows,
      initialCostLyd: initialCostLyd,
      totalUsdtPlanned: totalUsdtPlanned,
      totalNetCashOutLyd: cumCashOut,
      totalProfitLyd: totalProfit,
      totalProfitPercent: totalProfitPct,
      remainingUsdt: remainingUsdt,
      capitalRecoveredTierIndex: recoveredTier,
      houseMoneyUsdt: houseMoneyUsdt,
    );
  }

  static CapitalRiskResult calculateCapitalRisk({
    required double totalCapitalLyd,
    required double buyPriceLyd,
    required double sellPriceLyd,
    required double feePercent,
    required double corePct,
    required double activePct,
    required double dipReservePct,
    required double stopLossRiskPct,
    required double desiredProfitLyd,
    required double targetSellPriceLyd,
  }) {
    final safeCap = math.max(0.0, totalCapitalLyd);
    final safeBuy = math.max(0.01, buyPriceLyd);
    final safeSell = math.max(0.0, sellPriceLyd);
    final feeFrac = feePercent.clamp(0.0, 20.0) / 100.0;

    // Effective cost to acquire 1 USDT including buy fee, divided by sell fee factor.
    final effBuyPerUsdt = safeBuy * (1.0 + feeFrac);
    final sellNetFactor = math.max(0.01, 1.0 - feeFrac);
    final trueBreakEvenSell = effBuyPerUsdt / sellNetFactor;
    final spreadAtCurrent = math.max(0.0, safeBuy - safeSell);
    final spreadCostPer100 = spreadAtCurrent * 100.0;
    final requiredGainPct =
        safeBuy > 0 ? ((trueBreakEvenSell - safeBuy) / safeBuy) * 100.0 : 0.0;

    final pctSum = math.max(0.01, corePct + activePct + dipReservePct);
    final cLyd = safeCap * (math.max(0.0, corePct) / pctSum);
    final aLyd = safeCap * (math.max(0.0, activePct) / pctSum);
    final dLyd = safeCap * (math.max(0.0, dipReservePct) / pctSum);

    final maxRiskLyd = safeCap * (stopLossRiskPct.clamp(0.0, 100.0) / 100.0);

    final netSellPerUsdt = math.max(0.0, targetSellPriceLyd) * sellNetFactor;
    final netProfitPerUsdt = netSellPerUsdt - effBuyPerUsdt;
    final requiredUsdt = (netProfitPerUsdt > 0 && desiredProfitLyd > 0)
        ? (desiredProfitLyd / netProfitPerUsdt)
        : 0.0;
    final requiredCap = requiredUsdt * safeBuy;

    return CapitalRiskResult(
      trueBreakEvenSellLyd: trueBreakEvenSell,
      spreadCostPer100Usdt: spreadCostPer100,
      requiredGainPercentToBreakEven: requiredGainPct,
      coreLyd: cLyd,
      coreUsdt: cLyd / safeBuy,
      activeLyd: aLyd,
      activeUsdt: aLyd / safeBuy,
      dipReserveLyd: dLyd,
      dipReserveUsdt: dLyd / safeBuy,
      maxRiskLyd: maxRiskLyd,
      netProfitPerUsdt: netProfitPerUsdt,
      requiredUsdtForTargetProfit: requiredUsdt,
      requiredCapitalLydForTargetProfit: requiredCap,
    );
  }

  static ScenarioSimResult calculateScenario({
    required double currentUsdt,
    required double holdingCostLyd,
    required double totalInLyd,
    required double totalOutLyd,
    required double referencePriceLyd,
    required double simulatedPriceLyd,
  }) {
    final safeRef = math.max(0.01, referencePriceLyd);
    final safeUsdt = math.max(0.0, currentUsdt);
    final safeHoldCost = math.max(0.0, holdingCostLyd);
    final safeIn = math.max(0.0, totalInLyd);
    final safeOut = math.max(0.0, totalOutLyd);

    ScenarioPoint buildPoint(double price, double chgPct) {
      final value = safeUsdt * math.max(0.0, price);
      final holdPnl = value - safeHoldCost;
      final holdPct = safeHoldCost > 0 ? (holdPnl / safeHoldCost) * 100.0 : 0.0;
      final totalPnl = (safeOut + value) - safeIn;
      final totalPct = safeIn > 0 ? (totalPnl / safeIn) * 100.0 : 0.0;
      return ScenarioPoint(
        changePercent: chgPct,
        priceLyd: price,
        holdingsValueLyd: value,
        holdingsPnlLyd: holdPnl,
        holdingsPnlPercent: holdPct,
        totalNetPnlLyd: totalPnl,
        totalNetPnlPercent: totalPct,
      );
    }

    final selChg = ((simulatedPriceLyd - safeRef) / safeRef) * 100.0;
    final selected = buildPoint(simulatedPriceLyd, selChg);

    const offsets = [-10.0, -5.0, 0.0, 5.0, 10.0, 20.0];
    final table = offsets
        .map((pct) => buildPoint(safeRef * (1.0 + pct / 100.0), pct))
        .toList();

    return ScenarioSimResult(selected: selected, table: table);
  }

  static ArbitrageResult calculateArbitrage({
    required ArbitragePair pair,
    required double amountUsd,
    required double rateA,
    required double rateB,
    double feePercent = 0.0,
  }) {
    final safeAmt = math.max(0.0, amountUsd);
    final safeA = math.max(0.0, rateA);
    final safeB = math.max(0.0, rateB);
    final feeFrac = feePercent.clamp(0.0, 20.0) / 100.0;

    final (arA, enA, arB, enB) = switch (pair) {
      ArbitragePair.cashVsCheck => (
          'الدولار كاش',
          'USD Cash',
          'الدولار صكوك',
          'USD Check',
        ),
      ArbitragePair.cashVsUsdt => (
          'الدولار كاش',
          'USD Cash',
          'USDT P2P',
          'USDT P2P',
        ),
      ArbitragePair.checkVsUsdt => (
          'الدولار صكوك',
          'USD Check',
          'USDT P2P',
          'USDT P2P',
        ),
    };

    final totalA = safeAmt * safeA;
    final totalB = safeAmt * safeB;
    final cheaperIsA = safeA <= safeB;
    final buyTotal = math.min(totalA, totalB);
    final sellTotal = math.max(totalA, totalB);
    final grossDiff = sellTotal - buyTotal;
    final grossPct = buyTotal > 0 ? (grossDiff / buyTotal) * 100.0 : 0.0;

    final feeCost = (buyTotal + sellTotal) * (feeFrac / 2.0);
    final netDiff = grossDiff - feeCost;
    final netPct = buyTotal > 0 ? (netDiff / buyTotal) * 100.0 : 0.0;
    final breakEvenB = safeA > 0 ? safeA * (1.0 + feeFrac) : 0.0;

    return ArbitrageResult(
      pair: pair,
      amountUsd: safeAmt,
      legALabelAr: arA,
      legALabelEn: enA,
      legBLabelAr: arB,
      legBLabelEn: enB,
      rateA: safeA,
      rateB: safeB,
      totalALyd: totalA,
      totalBLyd: totalB,
      grossDiffLyd: grossDiff,
      grossDiffPercent: grossPct,
      feeCostLyd: feeCost,
      netDiffLyd: netDiff,
      netDiffPercent: netPct,
      breakEvenRateB: breakEvenB,
      cheaperToBuyIsA: cheaperIsA,
    );
  }
}
