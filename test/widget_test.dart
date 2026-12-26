import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/l10n/app_strings.dart';
import 'package:usdt_lyd_tracker/models/price_snapshot.dart';
import 'package:usdt_lyd_tracker/models/wallet_transaction.dart';
import 'package:usdt_lyd_tracker/services/cloud_history_service.dart';
import 'package:usdt_lyd_tracker/services/database_service.dart';
import 'package:usdt_lyd_tracker/services/market_data_service.dart';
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
}
