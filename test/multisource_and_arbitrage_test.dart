import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/models/alert_rule.dart';
import 'package:usdt_lyd_tracker/models/app_settings.dart';
import 'package:usdt_lyd_tracker/models/lydollar_models.dart';
import 'package:usdt_lyd_tracker/models/price_snapshot.dart';
import 'package:usdt_lyd_tracker/services/alert_engine.dart';
import 'package:usdt_lyd_tracker/services/lydollar_service.dart';
import 'package:usdt_lyd_tracker/services/planner_calculator.dart';
import 'package:usdt_lyd_tracker/services/wallet_calculator.dart';
import 'package:usdt_lyd_tracker/widgets/custom_compare_chart_card.dart';

void main() {
  group('Multi-source parsers', () {
    test('parseAlmashhadArticleHtml extracts cities, banks, fallback avg, and news', () {
      const html = '''
        <html>
          <head>
            <meta property="article:published_time" content="2026-12-26T14:31:30+02:00" />
          </head>
          <body>
            <h1>تغيير جديد.. ارتفاع أسعار صرف العملات الأجنبية</h1>
            <p>سجل في طرابلس صعودا مستمرا إلى 11.23 دينار، بينما سجل في مدينة بنغازي 11.24 دينار، وسجل في زليتن 11.22 دينار.</p>
            <p>مصرف التجارة والتنمية: 11.49 دينار.</p>
            <p>مصرف الوحدة: 11.50 دينار.</p>
            <p>مصرف الجمهورية: 11.48 دينار.</p>
          </body>
        </html>
      ''';

      final res = LydollarService.parseAlmashhadArticleHtml(
        html,
        142896,
        DateTime.utc(2026, 12, 26, 12),
      );
      final map = {for (final r in res.rates) r.assetKey: r};

      expect(map['usd_cash_tripoli']?.price, 11.23);
      expect(map['usd_cash_benghazi']?.price, 11.24);
      expect(map['usd_cash_zliten']?.price, 11.22);
      expect(map['usd_check_bcd']?.price, 11.49);
      expect(map['usd_check_wahda']?.price, 11.50);
      expect(map['usd_check_jumhouria']?.price, 11.48);
      // General fallbacks
      expect(map['usd_cash']?.price, 11.23);
      expect(map['usd_check']?.price, closeTo(11.49, 0.001));
      expect(map['usd_cash']?.source, 'almashhad');
      expect(map['usd_cash']?.msgId, 900142896);
      expect(res.news.length, 1);
      expect(res.news.first.articleUrl, contains('142896'));
    });

    test('parseAlmashhadArticleHtml extracts explicit cash and check values', () {
      const html = '''
        <html>
          <body>
            <h1>سعر الدولار اليوم السبت</h1>
            <p>سجل 11.25 دينار للدولار نقداً، مقابل 11.55 دينار عبر التعاملات بالصكوك.</p>
          </body>
        </html>
      ''';

      final res = LydollarService.parseAlmashhadArticleHtml(
        html,
        142869,
        DateTime.utc(2026, 12, 26, 10),
      );
      final map = {for (final r in res.rates) r.assetKey: r.price};
      expect(map['usd_cash'], 11.25);
      expect(map['usd_check'], 11.55);
    });

    test('parseDollar2DayHtml extracts parallel & official rates', () {
      const html = '''
        <table><tr><td>skip</td></tr></table>
        <table>
          <tr><th>العملة</th><th>الموازي</th><th>الرسمي</th></tr>
          <tr><td>🇺🇸 الدولار الأمريكي</td><td>11.24 د.ل</td><td>6.55 د.ل</td></tr>
          <tr><td>🇪🇺 اليورو</td><td>12.02 د.ل</td><td>6.99 د.ل</td></tr>
          <tr><td>🇬🇧 الجنيه الإسترليني</td><td>14.12 د.ل</td><td>8.36 د.ل</td></tr>
          <tr><td>🇹🇳 الدينار التونسي</td><td>3.44 د.ل</td><td>2.09 د.ل</td></tr>
          <tr><td>🇸🇦 الريال السعودي</td><td>3.07 د.ل</td><td>1.75 د.ل</td></tr>
          <tr><td>🇹🇷 الليرة التركية</td><td>0.220 د.ل</td><td>0.127 د.ل</td></tr>
        </table>
      ''';

      final rates = LydollarService.parseDollar2DayHtml(
        html,
        DateTime.utc(2026, 12, 26, 13),
      );
      final map = {for (final r in rates) r.assetKey: r};

      expect(map['usd_cash']?.price, 11.24);
      expect(map['cbl_sell']?.price, 6.55);
      expect(map['eur']?.price, 12.02);
      expect(map['gbp']?.price, 14.12);
      expect(map['tnd']?.price, 3.44);
      expect(map['sar']?.price, 3.07);
      expect(map['try_lira']?.price, 0.22);
      expect(map['usd_cash']?.source, 'dollar2day');
    });

    test('LydollarRatePoint source round-trip and labels', () {
      final pt = LydollarRatePoint.fromMap({
        'msg_id': 1,
        'asset_key': 'usd_cash',
        'label_ar': 'دولار',
        'label_en': 'USD',
        'category': 'currency',
        'unit': 'LYD',
        'price': 11.25,
        'timestamp_utc': '2026-12-26T10:00:00Z',
        'timestamp_libya': '2026-12-26 12:00:00',
      });
      expect(pt.source, 'lydollar');
      expect(LydollarRatePoint.sourceLabel('almashhad', isArabic: true), 'المشهد الليبي');
      expect(LydollarRatePoint.sourceLabel('dollar2day', isArabic: false), 'Dollar2Day');
      expect(LydollarRatePoint.sourceLabel('derived', isArabic: true), 'مؤشر محسوب');
    });
  });

  group('AlertEngine Libya rates', () {
    final now = DateTime.utc(2026, 12, 26, 12);
    final snap = PriceSnapshot(
      timestampUtc: now,
      timestampLibya: PriceSnapshot.formatLibyaTime(now),
      buyBestPrice: 11.75,
      buyAvgPrice: 11.76,
      sellBestPrice: 11.68,
      sellAvgPrice: 11.67,
      spread: 0.07,
      spreadPercent: 0.6,
    );
    final settings = const AppSettings();
    final wallet = WalletCalculator.calculate(const [], 11.68);

    test('triggers usdCash, usdCheck, checkPremium, and p2pVsCashSpread', () {
      final rules = [
        AlertRule(
          id: 1,
          category: AlertCategory.priceTarget,
          metric: AlertMetric.usdCash,
          condition: AlertCondition.below,
          threshold: 11.30,
          createdUtc: now,
        ),
        AlertRule(
          id: 2,
          category: AlertCategory.priceTarget,
          metric: AlertMetric.usdCheck,
          condition: AlertCondition.above,
          threshold: 11.50,
          createdUtc: now,
        ),
        AlertRule(
          id: 3,
          category: AlertCategory.spread,
          metric: AlertMetric.checkPremium,
          condition: AlertCondition.above,
          threshold: 0.25,
          createdUtc: now,
        ),
        AlertRule(
          id: 4,
          category: AlertCategory.spread,
          metric: AlertMetric.p2pVsCashSpread,
          condition: AlertCondition.above,
          threshold: 0.40,
          createdUtc: now,
        ),
      ];

      final matches = AlertEngine.evaluate(
        rules: rules,
        latest: snap,
        recentHistory: [snap],
        walletSummary: wallet,
        settings: settings,
        isArabic: true,
        libyaRates: const {
          'usd_cash': 11.24,
          'usd_check': 11.55,
          'check_premium': 0.31,
        },
        nowUtc: now,
      );

      expect(matches.length, 4);
      expect(matches[0].event.triggeredValue, 11.24);
      expect(matches[1].event.triggeredValue, 11.55);
      expect(matches[2].event.triggeredValue, closeTo(0.31, 0.001));
      expect(matches[3].event.triggeredValue, closeTo(0.51, 0.001));
    });

    test('skips Libya rules cleanly when libyaRates is empty', () {
      final rules = [
        AlertRule(
          id: 1,
          category: AlertCategory.priceTarget,
          metric: AlertMetric.usdCash,
          condition: AlertCondition.below,
          threshold: 12.0,
          createdUtc: now,
        ),
        AlertRule(
          id: 2,
          category: AlertCategory.spread,
          metric: AlertMetric.checkPremium,
          condition: AlertCondition.above,
          threshold: 0.10,
          createdUtc: now,
        ),
      ];
      final matches = AlertEngine.evaluate(
        rules: rules,
        latest: snap,
        recentHistory: [snap],
        walletSummary: wallet,
        settings: settings,
        isArabic: false,
        nowUtc: now,
      );
      expect(matches, isEmpty);
    });

    test('evaluates pairProximity in LYD and percent, skips identical keys, round-trips JSON', () {
      final rules = [
        AlertRule(
          id: 10,
          category: AlertCategory.pairProximity,
          metric: AlertMetric.buyBest,
          condition: AlertCondition.below,
          threshold: 0.05,
          isPercent: false,
          sourceKey: 'usd_cash',
          targetKey: 'usd_check',
          createdUtc: now,
        ),
        AlertRule(
          id: 11,
          category: AlertCategory.pairProximity,
          metric: AlertMetric.buyBest,
          condition: AlertCondition.below,
          threshold: 1.0,
          isPercent: true,
          sourceKey: 'usd_cash',
          targetKey: 'usd_check',
          createdUtc: now,
        ),
        AlertRule(
          id: 12,
          category: AlertCategory.pairProximity,
          metric: AlertMetric.buyBest,
          condition: AlertCondition.above,
          threshold: 0.40,
          isPercent: false,
          sourceKey: 'usd_cash',
          targetKey: 'p2p_buy',
          createdUtc: now,
        ),
        AlertRule(
          id: 13,
          category: AlertCategory.pairProximity,
          metric: AlertMetric.buyBest,
          condition: AlertCondition.below,
          threshold: 1.0,
          sourceKey: 'usd_cash',
          targetKey: 'usd_cash',
          createdUtc: now,
        ),
      ];

      final matches = AlertEngine.evaluate(
        rules: rules,
        latest: snap,
        recentHistory: [snap],
        walletSummary: wallet,
        settings: settings,
        isArabic: true,
        libyaRates: const {'usd_cash': 11.24, 'usd_check': 11.28},
        nowUtc: now,
      );

      expect(matches.map((m) => m.updatedRule.id).toList(), [10, 11, 12]);
      expect(matches[0].event.triggeredValue, closeTo(0.04, 0.001));
      expect(matches[1].event.triggeredValue, closeTo((0.04 / 11.24) * 100, 0.01));
      expect(matches[2].event.triggeredValue, closeTo(0.51, 0.001));

      final restored = AlertRule.fromMap(rules[0].toMap());
      expect(restored.category, AlertCategory.pairProximity);
      expect(restored.sourceKey, 'usd_cash');
      expect(restored.targetKey, 'usd_check');
    });
  });

  group('PlannerCalculator arbitrage', () {
    test('calculates cash vs check gross, fees, net, and break-even', () {
      final res = PlannerCalculator.calculateArbitrage(
        pair: ArbitragePair.cashVsCheck,
        amountUsd: 1000,
        rateA: 11.25,
        rateB: 11.55,
        feePercent: 0.5,
      );
      expect(res.totalALyd, closeTo(11250, 0.01));
      expect(res.totalBLyd, closeTo(11550, 0.01));
      expect(res.grossDiffLyd, closeTo(300, 0.01));
      expect(res.cheaperToBuyIsA, true);
      expect(res.netDiffLyd, lessThan(res.grossDiffLyd));
      expect(res.netDiffLyd, closeTo(243, 0.1));
      expect(res.breakEvenRateB, closeTo(11.30625, 0.0001));
    });
  });

  group('AppSettings pinnedCompareKeys', () {
    test('defaults and round-trips through backup JSON', () {
      const s = AppSettings();
      expect(
        s.pinnedCompareKeys,
        containsAll(['p2p_buy', 'p2p_sell', 'usd_cash', 'usd_check', 'cbl_sell']),
      );
      final custom = s.copyWith(pinnedCompareKeys: ['p2p_buy', 'p2p_sell']);
      final json = custom.toBackupJson();
      final restored = const AppSettings().mergeFromBackupJson(json);
      expect(restored.pinnedCompareKeys, ['p2p_buy', 'p2p_sell']);
    });

    test('compareChartKeys defaults and normalizeToPercent works accurately', () {
      const s = AppSettings();
      expect(
        s.compareChartKeys,
        ['p2p_buy', 'p2p_sell', 'usd_cash', 'usd_check'],
      );
      final custom = s.copyWith(compareChartKeys: ['usd_cash', 'gold_18_scrap']);
      final restored =
          const AppSettings().mergeFromBackupJson(custom.toBackupJson());
      expect(restored.compareChartKeys, ['usd_cash', 'gold_18_scrap']);

      final norm = CustomCompareChartCard.normalizeToPercent(const [
        (x: 1, y: 10.0),
        (x: 2, y: 11.0),
        (x: 3, y: 9.5),
      ]);
      expect(norm.length, 3);
      expect(norm[0].y, closeTo(0.0, 0.001));
      expect(norm[1].y, closeTo(10.0, 0.001));
      expect(norm[2].y, closeTo(-5.0, 0.001));
    });
  });
}
