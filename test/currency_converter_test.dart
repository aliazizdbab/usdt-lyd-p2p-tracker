import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/models/app_settings.dart';
import 'package:usdt_lyd_tracker/models/lydollar_models.dart';
import 'package:usdt_lyd_tracker/models/price_snapshot.dart';
import 'package:usdt_lyd_tracker/models/wallet_transaction.dart';
import 'package:usdt_lyd_tracker/services/currency_converter_engine.dart';
import 'package:usdt_lyd_tracker/services/wallet_calculator.dart';

void main() {
  final now = DateTime.utc(2026, 12, 26, 16);
  final p2p = PriceSnapshot(
    timestampUtc: now,
    timestampLibya: PriceSnapshot.formatLibyaTime(now),
    buyBestPrice: 11.70,
    buyAvgPrice: 11.72,
    sellBestPrice: 11.62,
    sellAvgPrice: 11.60,
    spread: 0.08,
    spreadPercent: 0.68,
  );
  final libya = [
    LydollarAssetSummary(
      assetKey: 'usd_cash',
      labelAr: 'الدولار كاش',
      labelEn: 'USD Cash',
      category: LydollarCategory.currency,
      unit: 'LYD',
      latestPrice: 11.25,
      latestUtc: now,
      latestLibya: PriceSnapshot.formatLibyaTime(now),
      pointCount: 10,
      sparkline: const [11.20, 11.25],
    ),
    LydollarAssetSummary(
      assetKey: 'usd_check',
      labelAr: 'الدولار صك',
      labelEn: 'USD Check',
      category: LydollarCategory.currency,
      unit: 'LYD',
      latestPrice: 11.47,
      latestUtc: now,
      latestLibya: PriceSnapshot.formatLibyaTime(now),
      pointCount: 10,
      sparkline: const [11.45, 11.47],
    ),
    LydollarAssetSummary(
      assetKey: 'cbl_sell',
      labelAr: 'الرسمي المركزي',
      labelEn: 'CBL Official',
      category: LydollarCategory.official,
      unit: 'LYD',
      latestPrice: 6.55,
      latestUtc: now,
      latestLibya: PriceSnapshot.formatLibyaTime(now),
      pointCount: 5,
      sparkline: const [6.55],
    ),
    LydollarAssetSummary(
      assetKey: 'tnd',
      labelAr: 'الدينار الليبي بالتونسي',
      labelEn: 'LYD to TND',
      category: LydollarCategory.currency,
      unit: 'TND',
      latestPrice: 0.29, // 1 LYD = 0.29 TND -> 1 TND = 3.448 LYD
      latestUtc: now,
      latestLibya: PriceSnapshot.formatLibyaTime(now),
      pointCount: 5,
      sparkline: const [0.29],
    ),
    LydollarAssetSummary(
      assetKey: 'gold_oz_usd',
      labelAr: 'أونصة الذهب عالمياً',
      labelEn: 'Gold Ounce',
      category: LydollarCategory.metals,
      unit: 'USD',
      latestPrice: 2600,
      latestUtc: now,
      latestLibya: PriceSnapshot.formatLibyaTime(now),
      pointCount: 5,
      sparkline: const [2600],
    ),
    LydollarAssetSummary(
      assetKey: 'check_premium',
      labelAr: 'علاوة الصكوك',
      labelEn: 'Check Premium',
      category: LydollarCategory.currency,
      unit: 'LYD',
      latestPrice: 0.22,
      latestUtc: now,
      latestLibya: PriceSnapshot.formatLibyaTime(now),
      pointCount: 5,
      sparkline: const [0.22],
    ),
  ];

  test('buildCatalog converts inverse FX & USD metals and excludes check_premium', () {
    final cat = CurrencyConverterEngine.buildCatalog(
      latestP2p: p2p,
      libyaSummaries: libya,
    );
    expect(CurrencyConverterEngine.findByKey(cat, 'check_premium'), isNull);
    expect(CurrencyConverterEngine.findByKey(cat, 'tnd')!.lydPerUnit, closeTo(1 / 0.29, 0.001));
    expect(CurrencyConverterEngine.findByKey(cat, 'gold_oz_usd')!.lydPerUnit, closeTo(2600 * 11.25, 0.1));
  });

  test('converts 600 USD Check to LYD with official/cash/P2P comparison', () {
    final cat = CurrencyConverterEngine.buildCatalog(
      latestP2p: p2p,
      libyaSummaries: libya,
    );
    final check = CurrencyConverterEngine.findByKey(cat, 'usd_check')!;
    final lyd = CurrencyConverterEngine.findByKey(cat, 'lyd')!;

    final res = CurrencyConverterEngine.convert(
      inputAmount: 600,
      from: check,
      to: lyd,
      catalog: cat,
    );
    expect(res.netOutput, closeTo(6882.0, 0.01));
    expect(res.officialEquivalentLyd, closeTo(3930.0, 0.01));
    expect(res.cashEquivalentLyd, closeTo(6750.0, 0.01));
    expect(res.p2pEquivalentLyd, closeTo(7020.0, 0.01));
  });

  test('applies Buy (+) and Sell (-) commission in % and fixed USD/USDT/LYD', () {
    final cat = CurrencyConverterEngine.buildCatalog(
      latestP2p: p2p,
      libyaSummaries: libya,
    );
    final check = CurrencyConverterEngine.findByKey(cat, 'usd_check')!;
    final lyd = CurrencyConverterEngine.findByKey(cat, 'lyd')!;

    final buyPct = CurrencyConverterEngine.convert(
      inputAmount: 100,
      from: check,
      to: lyd,
      catalog: cat,
      commissionEnabled: true,
      commissionSide: CommissionSide.buy,
      commissionMode: CommissionMode.percent,
      commissionValue: 1.0,
    );
    expect(buyPct.commissionLyd, closeTo(11.47, 0.01));
    expect(buyPct.netOutput, closeTo(1158.47, 0.01));

    final sellFixedUsdt = CurrencyConverterEngine.convert(
      inputAmount: 100,
      from: check,
      to: lyd,
      catalog: cat,
      commissionEnabled: true,
      commissionSide: CommissionSide.sell,
      commissionMode: CommissionMode.fixed,
      commissionCurrency: CommissionCurrency.usdt,
      commissionValue: 2.0,
    );
    expect(sellFixedUsdt.commissionLyd, closeTo(23.40, 0.01));
    expect(sellFixedUsdt.netOutput, closeTo(1147 - 23.40, 0.01));
  });

  test('AppSettings commission fields round-trip through backup JSON', () {
    const s = AppSettings(
      calcCommEnabled: true,
      calcCommSide: 'sell',
      calcCommMode: 'fixed',
      calcCommCurrency: 'usdt',
      calcCommValue: 2.5,
    );
    final restored = const AppSettings().mergeFromBackupJson(s.toBackupJson());
    expect(restored.calcCommEnabled, true);
    expect(restored.calcCommSide, 'sell');
    expect(restored.calcCommMode, 'fixed');
    expect(restored.calcCommCurrency, 'usdt');
    expect(restored.calcCommValue, 2.5);
  });

  group('WalletCalculator.resolveInput Binance receipt modes', () {
    test('buy byLydTotal: 142 LYD @ 11.71, fee 0.06 USDT', () {
      final r = WalletCalculator.resolveInput(
        type: WalletTxType.buy,
        mode: TxEntryMode.byLydTotal,
        inputValue: 142.0,
        priceLyd: 11.71,
        feeAmount: 0.06,
        feeCurrency: FeeCurrency.usdt,
      );
      expect(r.totalLyd, closeTo(142.0, 0.01));
      expect(r.grossUsdt, closeTo(142.0 / 11.71, 0.0001));
      expect(r.netWalletUsdtDelta, closeTo((142.0 / 11.71) - 0.06, 0.0001));

      final summary = WalletCalculator.calculate([
        WalletTransaction(
          timestampUtc: now,
          timestampLibya: PriceSnapshot.formatLibyaTime(now),
          type: WalletTxType.buy,
          usdtAmount: r.grossUsdt,
          priceLyd: r.priceLyd,
          feeAmount: r.feeAmount,
          feeCurrency: r.feeCurrency,
        ),
      ], 11.62);
      expect(summary.totalInLyd, closeTo(142.0, 0.01));
      expect(summary.currentUsdt, closeTo((142.0 / 11.71) - 0.06, 0.0001));
    });

    test('buy byNetUsdt: 12.06 net USDT @ 11.71, fee 0.06 USDT avoids double deduction', () {
      final r = WalletCalculator.resolveInput(
        type: WalletTxType.buy,
        mode: TxEntryMode.byNetUsdt,
        inputValue: 12.06,
        priceLyd: 11.71,
        feeAmount: 0.06,
        feeCurrency: FeeCurrency.usdt,
      );
      expect(r.grossUsdt, closeTo(12.12, 0.0001));
      expect(r.netWalletUsdtDelta, closeTo(12.06, 0.0001));

      final summary = WalletCalculator.calculate([
        WalletTransaction(
          timestampUtc: now,
          timestampLibya: PriceSnapshot.formatLibyaTime(now),
          type: WalletTxType.buy,
          usdtAmount: r.grossUsdt,
          priceLyd: r.priceLyd,
          feeAmount: r.feeAmount,
          feeCurrency: r.feeCurrency,
        ),
      ], 11.62);
      expect(summary.currentUsdt, closeTo(12.06, 0.0001));
      expect(summary.totalInLyd, closeTo(12.12 * 11.71, 0.01));
    });

    test('sell byLydTotal: 142 LYD @ 11.71, fee 0.06 USDT', () {
      final r = WalletCalculator.resolveInput(
        type: WalletTxType.sell,
        mode: TxEntryMode.byLydTotal,
        inputValue: 142.0,
        priceLyd: 11.71,
        feeAmount: 0.06,
        feeCurrency: FeeCurrency.usdt,
      );
      expect(r.totalLyd, closeTo(142.0, 0.01));
      expect(r.grossUsdt, closeTo(142.0 / 11.71, 0.0001));
      expect(r.netWalletUsdtDelta, closeTo(-((142.0 / 11.71) + 0.06), 0.0001));
    });
  });
}
