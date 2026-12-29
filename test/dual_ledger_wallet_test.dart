import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/models/price_snapshot.dart';
import 'package:usdt_lyd_tracker/models/wallet_transaction.dart';
import 'package:usdt_lyd_tracker/services/portfolio_curve_calculator.dart';
import 'package:usdt_lyd_tracker/services/wallet_calculator.dart';

WalletTransaction _tx({
  int? id,
  required DateTime utc,
  required WalletTxType type,
  double usdt = 0.0,
  double price = 0.0,
  double fee = 0.0,
  FeeCurrency feeCur = FeeCurrency.usdt,
  TxFundingMode funding = TxFundingMode.external,
  String note = '',
}) =>
    WalletTransaction(
      id: id,
      timestampUtc: utc,
      timestampLibya: PriceSnapshot.formatLibyaTime(utc),
      type: type,
      usdtAmount: usdt,
      priceLyd: price,
      feeAmount: fee,
      feeCurrency: feeCur,
      fundingMode: funding,
      note: note,
    );

void main() {
  group('Dual-Ledger Wallet Accounting (Dip Trading & Per-Tx P&L %)', () {
    test('sell high / buy back lower keeps external capital clean and books +50 LYD cash', () {
      final t1 = DateTime.utc(2026, 12, 20, 10, 0);
      final t2 = DateTime.utc(2026, 12, 21, 10, 0);
      final t3 = DateTime.utc(2026, 12, 22, 10, 0);

      final txs = [
        _tx(
          id: 1,
          utc: t1,
          type: WalletTxType.buy,
          usdt: 100,
          price: 12.00,
          funding: TxFundingMode.external,
        ),
        _tx(
          id: 2,
          utc: t2,
          type: WalletTxType.sell,
          usdt: 100,
          price: 11.80,
          funding: TxFundingMode.walletCash,
        ),
        _tx(
          id: 3,
          utc: t3,
          type: WalletTxType.buy,
          usdt: 100,
          price: 11.30,
          funding: TxFundingMode.walletCash,
        ),
      ];

      final summary = WalletCalculator.calculate(txs, 11.80);

      expect(summary.currentUsdt, closeTo(100.0, 1e-6));
      expect(summary.currentLydCash, closeTo(50.0, 1e-6));
      expect(summary.currentMarketValueLyd, closeTo(1180.0, 1e-6));
      expect(summary.totalEquityLyd, closeTo(1230.0, 1e-6));
      // External capital must stay 1200 (never double-counted to 2330!)
      expect(summary.totalInLyd, closeTo(1200.0, 1e-6));
      expect(summary.totalOutLyd, closeTo(0.0, 1e-6));
      expect(summary.totalNetPnlLyd, closeTo(30.0, 1e-6));
      expect(summary.totalNetPnlPercent, closeTo(2.50, 1e-4));
      expect(summary.dipTradingGainLyd, closeTo(50.0, 1e-6));

      // Evaluated transactions are newest-first: [t3 buy, t2 sell, t1 buy]
      final evRebuy = summary.evaluatedTransactions[0];
      final evSell = summary.evaluatedTransactions[1];
      final evFirstBuy = summary.evaluatedTransactions[2];

      // Sell tx has both realized LYD and realized %
      expect(evSell.realizedPnlLyd, closeTo(-20.0, 1e-6));
      expect(evSell.realizedPnlPercent, closeTo(-1.6667, 1e-3));

      // Re-buy tx has BOTH live P&L (LYD & %) AND dip re-buy gain (LYD & %)
      expect(evRebuy.livePnlLyd, closeTo(50.0, 1e-6));
      expect(evRebuy.livePnlPercent, closeTo(50.0 / 1130.0 * 100.0, 1e-3));
      expect(evRebuy.dipRebuyGainLyd, closeTo(50.0, 1e-6));
      expect(evRebuy.dipRebuyGainPercent, closeTo(0.50 / 11.80 * 100.0, 1e-3));
      expect(evRebuy.usedWalletCashLyd, closeTo(1130.0, 1e-6));
      expect(evRebuy.externalInflowLyd, closeTo(0.0, 1e-6));

      // First buy tx has live unrealized P&L against live sell 11.80
      expect(evFirstBuy.livePnlLyd, closeTo(-20.0, 1e-6));
      expect(evFirstBuy.livePnlPercent, closeTo(-1.6667, 1e-3));
    });

    test('withdrawing the +50 LYD cash profit keeps Net P&L identical', () {
      final txs = [
        _tx(id: 1, utc: DateTime.utc(2026, 12, 20), type: WalletTxType.buy, usdt: 100, price: 12.00),
        _tx(id: 2, utc: DateTime.utc(2026, 12, 21), type: WalletTxType.sell, usdt: 100, price: 11.80, funding: TxFundingMode.walletCash),
        _tx(id: 3, utc: DateTime.utc(2026, 12, 22), type: WalletTxType.buy, usdt: 100, price: 11.30, funding: TxFundingMode.walletCash),
        _tx(id: 4, utc: DateTime.utc(2026, 12, 23), type: WalletTxType.withdrawLyd, price: 50.0),
      ];

      final summary = WalletCalculator.calculate(txs, 11.80);
      expect(summary.currentLydCash, closeTo(0.0, 1e-6));
      expect(summary.totalOutLyd, closeTo(50.0, 1e-6));
      expect(summary.totalEquityLyd, closeTo(1180.0, 1e-6));
      expect(summary.totalNetPnlLyd, closeTo(30.0, 1e-6));
      expect(summary.totalNetPnlPercent, closeTo(2.50, 1e-4));
    });

    test('walletCash buy exceeding available cash auto-splits excess as external capital', () {
      final txs = [
        _tx(id: 1, utc: DateTime.utc(2026, 12, 20), type: WalletTxType.depositLyd, price: 1000.0),
        _tx(
          id: 2,
          utc: DateTime.utc(2026, 12, 21),
          type: WalletTxType.buy,
          usdt: 150,
          price: 10.0,
          funding: TxFundingMode.walletCash,
        ),
      ];

      final summary = WalletCalculator.calculate(txs, 10.0);
      expect(summary.currentLydCash, closeTo(0.0, 1e-6));
      expect(summary.currentUsdt, closeTo(150.0, 1e-6));
      expect(summary.totalInLyd, closeTo(1500.0, 1e-6));
      expect(summary.evaluatedTransactions.first.usedWalletCashLyd, closeTo(1000.0, 1e-6));
      expect(summary.evaluatedTransactions.first.externalInflowLyd, closeTo(500.0, 1e-6));
    });

    test('smartAutoClassify converts historical sell & post-sell buy cleanly', () {
      final oldTxs = [
        _tx(id: 1, utc: DateTime.utc(2026, 12, 20), type: WalletTxType.buy, usdt: 100, price: 12.0),
        _tx(id: 2, utc: DateTime.utc(2026, 12, 21), type: WalletTxType.sell, usdt: 100, price: 11.8),
        _tx(id: 3, utc: DateTime.utc(2026, 12, 22), type: WalletTxType.buy, usdt: 100, price: 11.3),
      ];

      final classified = WalletCalculator.smartAutoClassify(oldTxs);
      expect(classified[0].fundingMode, TxFundingMode.external);
      expect(classified[1].fundingMode, TxFundingMode.walletCash);
      expect(classified[2].fundingMode, TxFundingMode.walletCash);

      final summary = WalletCalculator.calculate(classified, 11.80);
      expect(summary.totalInLyd, closeTo(1200.0, 1e-6));
      expect(summary.currentLydCash, closeTo(50.0, 1e-6));
      expect(summary.totalNetPnlLyd, closeTo(30.0, 1e-6));
    });

    test('PortfolioCurveCalculator preserves total equity when holding wallet LYD cash', () {
      final now = DateTime.utc(2026, 12, 25, 12, 0);
      final txs = [
        _tx(
          id: 1,
          utc: DateTime.utc(2026, 12, 23, 10, 0),
          type: WalletTxType.buy,
          usdt: 100,
          price: 12.0,
          funding: TxFundingMode.external,
        ),
        _tx(
          id: 2,
          utc: DateTime.utc(2026, 12, 24, 10, 0),
          type: WalletTxType.sell,
          usdt: 100,
          price: 11.8,
          funding: TxFundingMode.walletCash,
        ),
      ];

      final curve = PortfolioCurveCalculator.buildCurve(
        transactions: txs,
        snapshots: const [],
        liveSellPriceLyd: 11.2,
        timeframe: PortfolioTimeframe.d7,
        mode: PortfolioChartMode.lydValue,
        nowUtc: now,
      );

      // Even though USDT = 0, portfolio equity stays at 1180 LYD cash!
      expect(curve.latest.usdtBalance, closeTo(0.0, 1e-6));
      expect(curve.latest.lydCashBalance, closeTo(1180.0, 1e-6));
      expect(curve.latest.lydValue, closeTo(1180.0, 1e-6));
      expect(curve.latest.pnlLyd, closeTo(-20.0, 1e-6));
    });

    test('WalletTransaction serialization defaults legacy rows without funding_mode to external', () {
      final legacy = WalletTransaction.fromMap({
        'id': 7,
        'timestamp_utc': '2026-12-20T10:00:00.000Z',
        'timestamp_libya': '2026-12-20 12:00:00',
        'tx_type': 'buy',
        'usdt_amount': 50.0,
        'price_lyd': 11.5,
      });
      expect(legacy.fundingMode, TxFundingMode.external);

      final cashSell = _tx(
        id: 8,
        utc: DateTime.utc(2026, 12, 21),
        type: WalletTxType.sell,
        usdt: 50.0,
        price: 11.9,
        funding: TxFundingMode.walletCash,
      );
      final restored = WalletTransaction.fromMap(cashSell.toMap());
      expect(restored.fundingMode, TxFundingMode.walletCash);
      expect(restored.type, WalletTxType.sell);
    });
  });
}
