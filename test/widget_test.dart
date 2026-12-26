import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/l10n/app_strings.dart';
import 'package:usdt_lyd_tracker/models/alert_rule.dart';
import 'package:usdt_lyd_tracker/models/app_settings.dart';
import 'package:usdt_lyd_tracker/models/price_snapshot.dart';
import 'package:usdt_lyd_tracker/models/saved_plan.dart';
import 'package:usdt_lyd_tracker/models/wallet_transaction.dart';
import 'package:usdt_lyd_tracker/services/alert_engine.dart';
import 'package:usdt_lyd_tracker/services/cloud_history_service.dart';
import 'package:usdt_lyd_tracker/services/database_service.dart';
import 'package:usdt_lyd_tracker/services/lydollar_service.dart';
import 'package:usdt_lyd_tracker/services/market_data_service.dart';
import 'package:usdt_lyd_tracker/services/planner_calculator.dart';
import 'package:usdt_lyd_tracker/services/wallet_calculator.dart';

void main() {
  test('PriceSnapshot formats Libya time as UTC+2 and builds CSV row', () {
    final utc = DateTime.utc(2026, 12, 26, 1, 30, 0);
    final lyStr = PriceSnapshot.formatLibyaTime(utc);
    expect(lyStr, '2026-12-26 03:30:00');

    final snap = PriceSnapshot(
      timestampUtc: utc,
      timestampLibya: lyStr,
      buyBestPrice: 11.78,
      buyAvgPrice: 11.81,
      sellBestPrice: 11.65,
      sellAvgPrice: 11.62,
      spread: 0.13,
      spreadPercent: 1.12,
      buySampleCount: 5,
      sellSampleCount: 5,
    );

    final restored = PriceSnapshot.fromMap(snap.toMap());
    expect(restored.buyBestPrice, 11.78);
    expect(restored.sellBestPrice, 11.65);
    expect(snap.toCsvRow(), contains('2026-12-26 03:30:00'));
  });

  test('AppStrings supports Arabic and English', () {
    const ar = AppStrings(isArabic: true);
    const en = AppStrings(isArabic: false);
    expect(ar.refreshNow, isNotEmpty);
    expect(en.refreshNow, 'Refresh Now');
    expect(ar.tabWallet, 'محفظتي');
    expect(en.tabWallet, 'My Wallet');
  });

  test('WalletCalculator computes weighted average, realized & unrealized P&L', () {
    final t1 = DateTime.utc(2026, 12, 20, 10, 0);
    final t2 = DateTime.utc(2026, 12, 21, 10, 0);
    final t3 = DateTime.utc(2026, 12, 22, 10, 0);

    final txs = [
      // Buy 100 USDT @ 10.00 = 1000 LYD
      WalletTransaction(
        id: 1,
        timestampUtc: t1,
        timestampLibya: PriceSnapshot.formatLibyaTime(t1),
        type: WalletTxType.buy,
        usdtAmount: 100,
        priceLyd: 10.0,
      ),
      // Buy 100 USDT @ 12.00 + 20 LYD fee = 1220 LYD -> Total 200 USDT, cost 2220, avg 11.10
      WalletTransaction(
        id: 2,
        timestampUtc: t2,
        timestampLibya: PriceSnapshot.formatLibyaTime(t2),
        type: WalletTxType.buy,
        usdtAmount: 100,
        priceLyd: 12.0,
        feeAmount: 20,
        feeCurrency: FeeCurrency.lyd,
      ),
      // Sell 50 USDT @ 12.50 = 625 LYD -> soldCost = 50 * 11.10 = 555 -> realized = +70 LYD
      // Remaining: 150 USDT, cost = 1665 LYD, avg = 11.10
      WalletTransaction(
        id: 3,
        timestampUtc: t3,
        timestampLibya: PriceSnapshot.formatLibyaTime(t3),
        type: WalletTxType.sell,
        usdtAmount: 50,
        priceLyd: 12.5,
      ),
    ];

    // Live sell price = 12.00 -> current value = 150 * 12 = 1800 LYD
    final s = WalletCalculator.calculate(txs, 12.0);
    expect(s.currentUsdt, closeTo(150.0, 0.001));
    expect(s.avgCostLyd, closeTo(11.10, 0.001));
    expect(s.totalInLyd, closeTo(2220.0, 0.001));
    expect(s.totalOutLyd, closeTo(625.0, 0.001));
    expect(s.realizedPnlLyd, closeTo(70.0, 0.001));
    expect(s.currentMarketValueLyd, closeTo(1800.0, 0.001));
    expect(s.unrealizedPnlLyd, closeTo(135.0, 0.001)); // 1800 - 1665
    expect(s.totalNetPnlLyd, closeTo(205.0, 0.001)); // (625 + 1800) - 2220
    expect(s.totalNetPnlPercent, closeTo(205.0 / 2220.0 * 100.0, 0.01));
  });

  test('WalletCalculator handles USDT fee on buy & deposit/withdraw', () {
    final t1 = DateTime.utc(2026, 12, 20, 10, 0);
    final t2 = DateTime.utc(2026, 12, 21, 10, 0);

    final txs = [
      WalletTransaction(
        id: 1,
        timestampUtc: t1,
        timestampLibya: PriceSnapshot.formatLibyaTime(t1),
        type: WalletTxType.buy,
        usdtAmount: 100,
        priceLyd: 10.0,
        feeAmount: 2,
        feeCurrency: FeeCurrency.usdt,
      ),
      WalletTransaction(
        id: 2,
        timestampUtc: t2,
        timestampLibya: PriceSnapshot.formatLibyaTime(t2),
        type: WalletTxType.deposit,
        usdtAmount: 2,
        priceLyd: 0.0,
      ),
    ];

    final s = WalletCalculator.calculate(txs, 11.0);
    expect(s.currentUsdt, closeTo(100.0, 0.001)); // 98 + 2
    expect(s.totalInLyd, closeTo(1000.0, 0.001));
    expect(s.totalNetPnlLyd, closeTo(100.0, 0.001));
  });

  test('CloudHistoryService decodes compact monthly archive format', () {
    const compactJson =
        '{"month":"2026-12","cols":["t","bb","ba","sb","sa","sp","spp"],"rows":[[1798256793,11.79,11.802,11.72,11.688,0.07,0.6]]}';
    final list = CloudHistoryService.decodeCompactMonth(compactJson);
    expect(list.length, 1);
    expect(list.first.buyBestPrice, 11.79);
    expect(list.first.sellBestPrice, 11.72);
    expect(list.first.spreadPercent, 0.6);
  });

  test('MarketDataService exports strictly market data with zero wallet keys', () {
    final snap = PriceSnapshot(
      timestampUtc: DateTime.utc(2026, 12, 26, 1, 0),
      timestampLibya: '2026-12-26 03:00:00',
      buyBestPrice: 11.8,
      buyAvgPrice: 11.81,
      sellBestPrice: 11.72,
      sellAvgPrice: 11.7,
      spread: 0.08,
      spreadPercent: 0.68,
    );
    final raw = MarketDataService.buildMarketJson([snap]);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    expect(decoded['type'], MarketDataService.marketFormatType);
    expect(decoded.containsKey('wallet_transactions'), isFalse);
    expect(decoded.containsKey('settings'), isFalse);

    final reParsed = MarketDataService.parseMarketContent(raw, 'json');
    expect(reParsed.length, 1);
    expect(reParsed.first.buyBestPrice, 11.8);
  });

  test('DatabaseService.downsample preserves first and last points', () {
    final items = List.generate(
      1000,
      (i) => PriceSnapshot(
        timestampUtc: DateTime.utc(2026, 12, 1).add(Duration(minutes: i)),
        timestampLibya: 't$i',
        buyBestPrice: 11.0 + i * 0.001,
        buyAvgPrice: 11.0,
        sellBestPrice: 10.9,
        sellAvgPrice: 10.9,
        spread: 0.1,
        spreadPercent: 0.9,
      ),
    );
    final sampled = DatabaseService.downsample(items, 100);
    expect(sampled.length, 100);
    expect(sampled.first.timestampLibya, 't0');
    expect(sampled.last.timestampLibya, 't999');
  });

  test('AlertEngine evaluates target price, volatility, spread, and wallet P&L', () {
    final now = DateTime.utc(2026, 12, 26, 12, 0); // 14:00 Libya
    final prev = PriceSnapshot(
      timestampUtc: now.subtract(const Duration(minutes: 30)),
      timestampLibya: '2026-12-26 13:30:00',
      buyBestPrice: 11.50,
      buyAvgPrice: 11.52,
      sellBestPrice: 11.40,
      sellAvgPrice: 11.38,
      spread: 0.10,
      spreadPercent: 0.88,
    );
    final latest = PriceSnapshot(
      timestampUtc: now,
      timestampLibya: '2026-12-26 14:00:00',
      buyBestPrice: 12.00,
      buyAvgPrice: 12.02,
      sellBestPrice: 11.80,
      sellAvgPrice: 11.78,
      spread: 0.20,
      spreadPercent: 1.69,
    );
    final wallet = WalletCalculator.calculate([
      WalletTransaction(
        id: 1,
        timestampUtc: now.subtract(const Duration(days: 1)),
        timestampLibya: '2026-12-25 14:00:00',
        type: WalletTxType.buy,
        usdtAmount: 100,
        priceLyd: 10.0,
      ),
    ], latest.sellBestPrice); // value 1180 -> profit +180 LYD (+18%)

    final rules = [
      AlertRule(
        id: 1,
        category: AlertCategory.priceTarget,
        metric: AlertMetric.buyBest,
        condition: AlertCondition.above,
        threshold: 11.95,
        repeatMode: AlertRepeatMode.once,
        createdUtc: now,
      ),
      AlertRule(
        id: 2,
        category: AlertCategory.volatility,
        metric: AlertMetric.buyBest,
        condition: AlertCondition.moveUp,
        threshold: 3.0,
        windowMinutes: 60,
        isPercent: true,
        repeatMode: AlertRepeatMode.repeat,
        cooldownMinutes: 30,
        createdUtc: now,
      ),
      AlertRule(
        id: 3,
        category: AlertCategory.spread,
        metric: AlertMetric.spreadLyd,
        condition: AlertCondition.above,
        threshold: 0.15,
        repeatMode: AlertRepeatMode.once,
        createdUtc: now,
      ),
      AlertRule(
        id: 4,
        category: AlertCategory.walletPnl,
        metric: AlertMetric.walletTotalLyd,
        condition: AlertCondition.above,
        threshold: 150.0,
        repeatMode: AlertRepeatMode.once,
        createdUtc: now,
      ),
    ];

    final matches = AlertEngine.evaluate(
      rules: rules,
      latest: latest,
      recentHistory: [prev, latest],
      walletSummary: wallet,
      settings: const AppSettings(quietHoursEnabled: false),
      isArabic: true,
      nowUtc: now,
    );

    expect(matches.length, 4);
    // One-shot rules auto-disable
    expect(matches.firstWhere((m) => m.updatedRule.id == 1).updatedRule.isEnabled, isFalse);
    // Repeating rule stays enabled and respects cooldown
    final volRuleAfter = matches.firstWhere((m) => m.updatedRule.id == 2).updatedRule;
    expect(volRuleAfter.isEnabled, isTrue);

    final secondPass = AlertEngine.evaluate(
      rules: [volRuleAfter],
      latest: latest,
      recentHistory: [prev, latest],
      walletSummary: wallet,
      settings: const AppSettings(quietHoursEnabled: false),
      isArabic: true,
      nowUtc: now.add(const Duration(minutes: 10)),
    );
    expect(secondPass, isEmpty);
  });

  test('AlertEngine quiet hours handles midnight wrap-around in Libya time', () {
    // 22:30 UTC = 00:30 Libya -> inside 23:00..07:00
    expect(
      AlertEngine.isInQuietHours(
        DateTime.utc(2026, 12, 26, 22, 30),
        enabled: true,
        startHour: 23,
        endHour: 7,
      ),
      isTrue,
    );
    // 10:00 UTC = 12:00 Libya -> outside 23:00..07:00
    expect(
      AlertEngine.isInQuietHours(
        DateTime.utc(2026, 12, 26, 10, 0),
        enabled: true,
        startHour: 23,
        endHour: 7,
      ),
      isFalse,
    );
  });

  test('PlannerCalculator computes DCA equal & pyramid averages accurately', () {
    final resEq = PlannerCalculator.calculateDca(
      existingUsdt: 0,
      existingAvgCostLyd: 0,
      budgetLyd: 4000,
      startPriceLyd: 12.0,
      stepDropPercent: 5.0,
      stepsCount: 4,
      weightMode: DcaWeightMode.equal,
    );
    expect(resEq.steps.length, 4);
    expect(resEq.steps[0].lydToSpend, closeTo(1000.0, 0.01));
    expect(resEq.steps[3].priceLyd, closeTo(12.0 * 0.85, 0.001));

    final resPyr = PlannerCalculator.calculateDca(
      existingUsdt: 0,
      existingAvgCostLyd: 0,
      budgetLyd: 4000,
      startPriceLyd: 12.0,
      stepDropPercent: 5.0,
      stepsCount: 4,
      weightMode: DcaWeightMode.pyramid,
    );
    // Pyramid invests more on deeper dips so final avg cost must be lower than equal
    expect(resPyr.finalAvgCostLyd, lessThan(resEq.finalAvgCostLyd));
  });

  test('PlannerCalculator reverse target average & take-profit house money', () {
    final tgt = PlannerCalculator.calculateTargetAverage(
      existingUsdt: 100,
      existingAvgCostLyd: 12.0,
      buyPriceLyd: 10.0,
      desiredAvgCostLyd: 11.0,
    );
    expect(tgt.isValid, isTrue);
    expect(tgt.neededUsdt, closeTo(100.0, 0.001));
    expect(tgt.neededLyd, closeTo(1000.0, 0.001));

    final tp = PlannerCalculator.calculateTakeProfitLadder(
      holdingUsdt: 100,
      avgCostLyd: 10.0,
      tiers: const [
        TakeProfitTierInput(percentToSell: 50, targetSellPriceLyd: 12.0), // 600
        TakeProfitTierInput(percentToSell: 40, targetSellPriceLyd: 12.5), // +500 => 1100 >= 1000!
      ],
    );
    expect(tp.capitalRecoveredTierIndex, 2);
    expect(tp.houseMoneyUsdt, closeTo(10.0, 0.001));
    expect(tp.totalProfitLyd, closeTo(200.0, 0.001));
  });

  test('PlannerCalculator capital risk & scenario simulator', () {
    final cap = PlannerCalculator.calculateCapitalRisk(
      totalCapitalLyd: 10000,
      buyPriceLyd: 11.80,
      sellPriceLyd: 11.72,
      feePercent: 0.5,
      corePct: 50,
      activePct: 30,
      dipReservePct: 20,
      stopLossRiskPct: 5,
      desiredProfitLyd: 500,
      targetSellPriceLyd: 12.50,
    );
    expect(cap.trueBreakEvenSellLyd, greaterThan(11.80));
    expect(cap.coreLyd, closeTo(5000, 0.01));
    expect(cap.maxRiskLyd, closeTo(500, 0.01));
    expect(cap.requiredUsdtForTargetProfit, greaterThan(0));

    final sim = PlannerCalculator.calculateScenario(
      currentUsdt: 100,
      holdingCostLyd: 1100,
      totalInLyd: 1100,
      totalOutLyd: 0,
      referencePriceLyd: 11.50,
      simulatedPriceLyd: 12.00,
    );
    expect(sim.selected.holdingsPnlLyd, closeTo(100.0, 0.01));
    expect(sim.table.length, 6);
  });

  test('LydollarService parses @lydollar prices and news while skipping timestamps', () {
    const sampleHtml = '''
      <div data-post="lydollar/22040">
        <div class="tgme_widget_message_text">
          🟢(اليوم الخميس)2026/12/24{اخر تحديث}<br/>
          ⏰17:25<br/>
          💵الدولار=11.22دينار🔺🔥<br/>
          💶اليورو=12.00دينار🔻🔥<br/>
          💷الباوند=14.15دينار🔥<br/>
          💎كسر الذهب عيار21=1145دينار🔥<br/>
          🪙فضة نادر تركية=15.10دينار<br/>
          💳الصك=11.48 دينار<br/>
          💰حوالة دولار تركيا=11.64 دينار<br/>
          💰دينار.ليبي=0.29 دينار.تونسي<br/>
          💎أونصة الذهب عالمياً=3,602.97🔺<br/>
          🌐 - @lydollar
        </div>
        <time datetime="2026-12-24T15:37:52+00:00"></time>
      </div>
      <div data-post="lydollar/22041">
        <div class="tgme_widget_message_text">
          المصرف المركزي السعر الرسمي<br/>
          سعر البيع: 6.5666 دينار.<br/>
          سعر الشراء: 6.5339 دينار.
        </div>
        <time datetime="2026-12-24T16:00:00+00:00"></time>
      </div>
      <div data-post="lydollar/22042">
        <div class="tgme_widget_message_text">
          🚨💸ارتفاع جديد.. سعر الدولار في ليبيا اليوم<br/>
          تفاصيل👇<br/>
          https://almashhadlibya.com/economic-news/142794
        </div>
        <time datetime="2026-12-24T17:00:00+00:00"></time>
      </div>
    ''';

    final res = LydollarService.parseTelegramHtml(sampleHtml);
    final byKey = {for (final r in res.rates) r.assetKey: r};

    expect(byKey['usd_cash']?.price, 11.22);
    expect(byKey['eur']?.price, 12.00);
    expect(byKey['gbp']?.price, 14.15);
    expect(byKey['gold_21_scrap']?.price, 1145.0);
    expect(byKey['silver_turkish']?.price, 15.10);
    expect(byKey['usd_check']?.price, 11.48);
    expect(byKey['usd_turkey']?.price, 11.64);
    expect(byKey['tnd']?.price, 0.29);
    expect(byKey['gold_oz_usd']?.price, 3602.97);
    expect(byKey['cbl_sell']?.price, 6.5666);
    expect(byKey['cbl_buy']?.price, 6.5339);

    expect(res.news.length, 1);
    expect(res.news.first.articleUrl, contains('almashhadlibya.com'));
  });
}
