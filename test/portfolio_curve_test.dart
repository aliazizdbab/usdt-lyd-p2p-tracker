import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/models/price_snapshot.dart';
import 'package:usdt_lyd_tracker/models/wallet_transaction.dart';
import 'package:usdt_lyd_tracker/services/portfolio_curve_calculator.dart';

PriceSnapshot _snap(DateTime utc, double sellBest) => PriceSnapshot(
      timestampUtc: utc,
      timestampLibya: PriceSnapshot.formatLibyaTime(utc),
      buyBestPrice: sellBest + 0.05,
      buyAvgPrice: sellBest + 0.06,
      sellBestPrice: sellBest,
      sellAvgPrice: sellBest - 0.02,
      spread: 0.05,
      spreadPercent: 0.5,
    );

WalletTransaction _tx({
  int? id,
  required DateTime utc,
  required WalletTxType type,
  required double usdt,
  required double price,
  double fee = 0,
  FeeCurrency feeCurrency = FeeCurrency.usdt,
}) =>
    WalletTransaction(
      id: id,
      timestampUtc: utc,
      timestampLibya: PriceSnapshot.formatLibyaTime(utc),
      type: type,
      usdtAmount: usdt,
      priceLyd: price,
      feeAmount: fee,
      feeCurrency: feeCurrency,
    );

void main() {
  group('PortfolioCurveCalculator', () {
    final now = DateTime.utc(2026, 12, 27, 15, 0);

    test('tracks lydValue, usdtBalance, and pnlLyd across buy, price move, and sell', () {
      final txs = [
        _tx(
          id: 1,
          utc: DateTime.utc(2026, 12, 24, 10, 0),
          type: WalletTxType.buy,
          usdt: 100.0,
          price: 10.0,
        ),
        _tx(
          id: 2,
          utc: DateTime.utc(2026, 12, 26, 12, 0),
          type: WalletTxType.sell,
          usdt: 40.0,
          price: 11.0,
          fee: 1.0,
          feeCurrency: FeeCurrency.usdt,
        ),
      ];
      final snaps = [
        _snap(DateTime.utc(2026, 12, 23, 0, 0), 9.8),
        _snap(DateTime.utc(2026, 12, 25, 12, 0), 10.5),
        _snap(DateTime.utc(2026, 12, 27, 10, 0), 11.2),
      ];

      final lydCurve = PortfolioCurveCalculator.buildCurve(
        transactions: txs,
        snapshots: snaps,
        liveSellPriceLyd: 11.5,
        timeframe: PortfolioTimeframe.d7,
        mode: PortfolioChartMode.lydValue,
        nowUtc: now,
      );

      // Final holdings: 100 - (40 + 1 fee) = 59 USDT
      expect(lydCurve.latest.usdtBalance, closeTo(59.0, 1e-6));
      // Final LYD value: 59 * 11.5 = 678.5
      expect(lydCurve.latest.lydValue, closeTo(678.5, 1e-6));
      // Total in: 1000 LYD. Total out: 40 * 11 = 440 LYD.
      // Net P&L: (440 + 678.5) - 1000 = +118.5 LYD
      expect(lydCurve.latest.pnlLyd, closeTo(118.5, 1e-6));

      final usdtCurve = PortfolioCurveCalculator.buildCurve(
        transactions: txs,
        snapshots: snaps,
        liveSellPriceLyd: 11.5,
        timeframe: PortfolioTimeframe.d7,
        mode: PortfolioChartMode.usdtBalance,
        nowUtc: now,
      );
      expect(usdtCurve.minVal, closeTo(0.0, 1e-6));
      expect(usdtCurve.maxVal, closeTo(100.0, 1e-6));

      final pnlCurve = PortfolioCurveCalculator.buildCurve(
        transactions: txs,
        snapshots: snaps,
        liveSellPriceLyd: 11.5,
        timeframe: PortfolioTimeframe.d7,
        mode: PortfolioChartMode.pnlLyd,
        nowUtc: now,
      );
      expect(pnlCurve.latest.valueFor(PortfolioChartMode.pnlLyd), closeTo(118.5, 1e-6));
    });

    test('creates vertical step transition for mid-window transaction and tracks min/max indices', () {
      final buyTime = DateTime.utc(2026, 12, 26, 12, 0);
      final txs = [
        _tx(id: 1, utc: buyTime, type: WalletTxType.buy, usdt: 50.0, price: 11.0),
      ];
      final snaps = [
        _snap(DateTime.utc(2026, 12, 26, 18, 0), 12.0),
      ];

      final curve = PortfolioCurveCalculator.buildCurve(
        transactions: txs,
        snapshots: snaps,
        liveSellPriceLyd: 11.5,
        timeframe: PortfolioTimeframe.d7,
        mode: PortfolioChartMode.lydValue,
        nowUtc: now,
      );

      final preStep = buyTime.subtract(const Duration(milliseconds: 1));
      final prePoint = curve.points.firstWhere((p) => p.timestampUtc == preStep);
      final buyPoint = curve.points.firstWhere((p) => p.timestampUtc == buyTime);

      expect(prePoint.usdtBalance, closeTo(0.0, 1e-6));
      expect(buyPoint.usdtBalance, closeTo(50.0, 1e-6));
      expect(curve.maxVal, closeTo(600.0, 1e-6)); // 50 * 12.0
      expect(curve.minVal, closeTo(0.0, 1e-6));
      expect(curve.points[curve.maxIndex].valueFor(PortfolioChartMode.lydValue), closeTo(600.0, 1e-6));
      expect(curve.points[curve.minIndex].valueFor(PortfolioChartMode.lydValue), closeTo(0.0, 1e-6));
    });

    test('computeTodayPnl excludes same-day deposit/buy principal', () {
      // Libya day starts at 2026-12-26 22:00 UTC (2026-12-27 00:00 Libya).
      final txs = [
        // Same-day buy at 11.0 with 1 USDT fee (paid 1100 LYD, received 99 USDT)
        _tx(
          id: 1,
          utc: DateTime.utc(2026, 12, 27, 8, 0),
          type: WalletTxType.buy,
          usdt: 100.0,
          price: 11.0,
          fee: 1.0,
          feeCurrency: FeeCurrency.usdt,
        ),
      ];
      final snaps = [
        _snap(DateTime.utc(2026, 12, 26, 21, 55), 11.0),
        _snap(DateTime.utc(2026, 12, 27, 10, 0), 11.0),
      ];

      // At live price 11.0, net P&L is (99 * 11) - 1100 = -11 LYD (only fee loss, NOT +1089 profit).
      final today = PortfolioCurveCalculator.computeTodayPnl(
        transactions: txs,
        snapshots: snaps,
        liveSellPriceLyd: 11.0,
        nowUtc: now,
      );

      expect(today.pnlLyd, closeTo(-11.0, 1e-6));
      expect(today.pnlPercent, closeTo(-1.0, 1e-6));
    });

    test('computeTodayPnl calculates exact gain and percent for carried holdings', () {
      final txs = [
        _tx(
          id: 1,
          utc: DateTime.utc(2026, 12, 20, 10, 0),
          type: WalletTxType.buy,
          usdt: 100.0,
          price: 10.0,
        ),
      ];
      final snaps = [
        // Price at Libya midnight (2026-12-26 22:00 UTC) was 10.00 -> value 1000 LYD
        _snap(DateTime.utc(2026, 12, 26, 21, 50), 10.0),
        _snap(DateTime.utc(2026, 12, 27, 12, 0), 10.5),
      ];

      // Live price is 11.0 -> today gain = +100 LYD (+10%)
      final today = PortfolioCurveCalculator.computeTodayPnl(
        transactions: txs,
        snapshots: snaps,
        liveSellPriceLyd: 11.0,
        nowUtc: now,
      );

      expect(today.pnlLyd, closeTo(100.0, 1e-6));
      expect(today.pnlPercent, closeTo(10.0, 1e-6));
    });

    test('handles empty transactions and empty snapshots safely without NaN', () {
      final curve = PortfolioCurveCalculator.buildCurve(
        transactions: const [],
        snapshots: const [],
        liveSellPriceLyd: 0.0,
        timeframe: PortfolioTimeframe.d1,
        mode: PortfolioChartMode.lydValue,
        nowUtc: now,
      );

      expect(curve.points.length, greaterThanOrEqualTo(2));
      expect(curve.latest.lydValue, 0.0);
      expect(curve.minVal, 0.0);
      expect(curve.maxVal, 0.0);
      expect(curve.minVal.isFinite, isTrue);

      final today = PortfolioCurveCalculator.computeTodayPnl(
        transactions: const [],
        snapshots: const [],
        liveSellPriceLyd: 0.0,
        nowUtc: now,
      );
      expect(today.pnlLyd, 0.0);
      expect(today.pnlPercent, 0.0);
      expect(today.pnlPercent.isNaN, isFalse);
    });
  });
}
