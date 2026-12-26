import 'dart:math' as math;

import '../models/lydollar_models.dart';
import '../models/price_snapshot.dart';

enum CalcCategory { parallel, checks, p2p, official, metals }

enum CommissionSide { buy, sell }

enum CommissionMode { percent, fixed }

enum CommissionCurrency { lyd, usd, usdt }

class ConverterAsset {
  const ConverterAsset({
    required this.key,
    required this.labelAr,
    required this.labelEn,
    required this.shortBadge,
    required this.unit,
    required this.lydPerUnit,
    required this.category,
    this.updatedLibya = '',
    this.source = '',
  });

  final String key;
  final String labelAr;
  final String labelEn;
  final String shortBadge;
  final String unit;
  final double lydPerUnit;
  final CalcCategory category;
  final String updatedLibya;
  final String source;

  String labelFor({required bool isArabic}) => isArabic ? labelAr : labelEn;
}

class ConversionResult {
  const ConversionResult({
    required this.inputAmount,
    required this.effectiveRate,
    required this.grossOutput,
    required this.commissionLyd,
    required this.commissionInOutput,
    required this.netOutput,
    this.officialEquivalentLyd,
    this.cashEquivalentLyd,
    this.p2pEquivalentLyd,
  });

  final double inputAmount;
  final double effectiveRate;
  final double grossOutput;
  final double commissionLyd;
  final double commissionInOutput;
  final double netOutput;
  final double? officialEquivalentLyd;
  final double? cashEquivalentLyd;
  final double? p2pEquivalentLyd;
}

class CurrencyConverterEngine {
  CurrencyConverterEngine._();

  static const ConverterAsset lydAsset = ConverterAsset(
    key: 'lyd',
    labelAr: 'دينار ليبي',
    labelEn: 'Libyan Dinar',
    shortBadge: 'د.ل',
    unit: 'LYD',
    lydPerUnit: 1.0,
    category: CalcCategory.parallel,
  );

  static List<ConverterAsset> buildCatalog({
    required PriceSnapshot? latestP2p,
    required List<LydollarAssetSummary> libyaSummaries,
  }) {
    final assets = <ConverterAsset>[lydAsset];

    // Find USD cash reference so USD-quoted global metals convert to LYD accurately.
    double usdCashRef = 0.0;
    for (final s in libyaSummaries) {
      if (s.assetKey == 'usd_cash' && s.latestPrice > 0) {
        usdCashRef = s.latestPrice;
        break;
      }
    }
    if (usdCashRef <= 0 && latestP2p != null && latestP2p.buyBestPrice > 0) {
      usdCashRef = latestP2p.buyBestPrice;
    }

    // Binance P2P assets
    if (latestP2p != null) {
      if (latestP2p.buyBestPrice > 0) {
        assets.add(
          ConverterAsset(
            key: 'p2p_usdt_buy',
            labelAr: 'USDT بايننس (شراء)',
            labelEn: 'USDT P2P (Buy)',
            shortBadge: 'USDT',
            unit: 'USDT',
            lydPerUnit: latestP2p.buyBestPrice,
            category: CalcCategory.p2p,
            updatedLibya: latestP2p.timestampLibya,
            source: 'Binance P2P',
          ),
        );
      }
      if (latestP2p.sellBestPrice > 0) {
        assets.add(
          ConverterAsset(
            key: 'p2p_usdt_sell',
            labelAr: 'USDT بايننس (بيع)',
            labelEn: 'USDT P2P (Sell)',
            shortBadge: 'USDT',
            unit: 'USDT',
            lydPerUnit: latestP2p.sellBestPrice,
            category: CalcCategory.p2p,
            updatedLibya: latestP2p.timestampLibya,
            source: 'Binance P2P',
          ),
        );
      }
      if (latestP2p.buyAvgPrice > 0) {
        assets.add(
          ConverterAsset(
            key: 'p2p_usdt_buy_avg',
            labelAr: 'USDT بايننس (متوسط شراء 5)',
            labelEn: 'USDT P2P (Avg5 Buy)',
            shortBadge: 'USDT',
            unit: 'USDT',
            lydPerUnit: latestP2p.buyAvgPrice,
            category: CalcCategory.p2p,
            updatedLibya: latestP2p.timestampLibya,
            source: 'Binance P2P',
          ),
        );
      }
      if (latestP2p.sellAvgPrice > 0) {
        assets.add(
          ConverterAsset(
            key: 'p2p_usdt_sell_avg',
            labelAr: 'USDT بايننس (متوسط بيع 5)',
            labelEn: 'USDT P2P (Avg5 Sell)',
            shortBadge: 'USDT',
            unit: 'USDT',
            lydPerUnit: latestP2p.sellAvgPrice,
            category: CalcCategory.p2p,
            updatedLibya: latestP2p.timestampLibya,
            source: 'Binance P2P',
          ),
        );
      }
    }

    // All Libya market rates (currencies, checks, banks, cities, official, metals)
    for (final s in libyaSummaries) {
      if (s.assetKey == 'check_premium' || s.latestPrice <= 0) continue;

      double lydPerUnit;
      if (s.unit == 'USD') {
        if (usdCashRef <= 0) continue;
        lydPerUnit = s.latestPrice * usdCashRef;
      } else if (s.unit == 'TND' || s.unit == 'EGP' || s.unit == 'TRY') {
        // Quoted as foreign currency per 1 LYD -> invert to LYD per 1 unit.
        lydPerUnit = 1.0 / s.latestPrice;
      } else {
        lydPerUnit = s.latestPrice;
      }

      if (lydPerUnit <= 0 || lydPerUnit.isNaN || lydPerUnit.isInfinite) {
        continue;
      }

      final cat = _classifyCategory(s);
      assets.add(
        ConverterAsset(
          key: s.assetKey,
          labelAr: s.labelAr,
          labelEn: s.labelEn,
          shortBadge: _badgeFor(s.assetKey, s.category),
          unit: s.assetKey.startsWith('gold_') || s.assetKey.startsWith('silver_')
              ? 'g'
              : s.assetKey.toUpperCase(),
          lydPerUnit: lydPerUnit,
          category: cat,
          updatedLibya: s.latestLibya,
          source: LydollarRatePoint.sourceLabel(
            s.latestSource,
            isArabic: true,
          ),
        ),
      );
    }

    return assets;
  }

  static CalcCategory _classifyCategory(LydollarAssetSummary s) {
    if (s.category == LydollarCategory.official) return CalcCategory.official;
    if (s.category == LydollarCategory.metals) return CalcCategory.metals;
    if (s.assetKey.contains('check')) return CalcCategory.checks;
    return CalcCategory.parallel;
  }

  static String _badgeFor(String key, LydollarCategory cat) {
    if (key.contains('check')) return 'صك';
    if (key.startsWith('usd')) return '\$';
    if (key == 'eur') return '€';
    if (key == 'gbp') return '£';
    if (key == 'sar') return 'ر.س';
    if (key == 'tnd') return 'ت.د';
    if (key == 'egp') return 'ج.م';
    if (key == 'try_lira') return '₺';
    if (key == 'cbl_sell' || key == 'cbl_buy') return 'مصرف';
    if (cat == LydollarCategory.metals) {
      if (key.contains('silver')) return 'Ag';
      if (key.contains('24')) return '24K';
      if (key.contains('21')) return '21K';
      return '18K';
    }
    return 'د';
  }

  static ConverterAsset? findByKey(List<ConverterAsset> catalog, String key) {
    for (final a in catalog) {
      if (a.key == key) return a;
    }
    return null;
  }

  static ConverterAsset? primaryForCategory(
    List<ConverterAsset> catalog,
    CalcCategory cat,
  ) {
    final preferred = switch (cat) {
      CalcCategory.parallel => 'usd_cash',
      CalcCategory.checks => 'usd_check',
      CalcCategory.p2p => 'p2p_usdt_buy',
      CalcCategory.official => 'cbl_sell',
      CalcCategory.metals => 'gold_18_scrap',
    };
    final hit = findByKey(catalog, preferred);
    if (hit != null) return hit;
    for (final a in catalog) {
      if (a.key != 'lyd' && a.category == cat) return a;
    }
    return null;
  }

  static ConversionResult convert({
    required double inputAmount,
    required ConverterAsset from,
    required ConverterAsset to,
    required List<ConverterAsset> catalog,
    double? customRateOverride,
    bool commissionEnabled = false,
    CommissionSide commissionSide = CommissionSide.buy,
    CommissionMode commissionMode = CommissionMode.percent,
    CommissionCurrency commissionCurrency = CommissionCurrency.lyd,
    double commissionValue = 0.0,
  }) {
    final safeAmt = math.max(0.0, inputAmount);
    final crossRate = (customRateOverride != null && customRateOverride > 0)
        ? customRateOverride
        : (to.lydPerUnit > 0 ? from.lydPerUnit / to.lydPerUnit : 0.0);

    final grossOutput = safeAmt * crossRate;
    final grossLyd = (customRateOverride != null && customRateOverride > 0)
        ? grossOutput * to.lydPerUnit
        : safeAmt * from.lydPerUnit;

    double commLyd = 0.0;
    if (commissionEnabled && commissionValue > 0 && safeAmt > 0) {
      if (commissionMode == CommissionMode.percent) {
        commLyd = grossLyd * (commissionValue / 100.0);
      } else {
        final usdRef = findByKey(catalog, 'usd_cash')?.lydPerUnit ??
            findByKey(catalog, 'p2p_usdt_buy')?.lydPerUnit ??
            1.0;
        final usdtRef = findByKey(catalog, 'p2p_usdt_buy')?.lydPerUnit ?? usdRef;
        commLyd = switch (commissionCurrency) {
          CommissionCurrency.lyd => commissionValue,
          CommissionCurrency.usd => commissionValue * usdRef,
          CommissionCurrency.usdt => commissionValue * usdtRef,
        };
      }
    }

    final commInOut = to.lydPerUnit > 0 ? commLyd / to.lydPerUnit : 0.0;
    final netOutput = commissionEnabled && commissionValue > 0
        ? (commissionSide == CommissionSide.buy
            ? grossOutput + commInOut
            : math.max(0.0, grossOutput - commInOut))
        : grossOutput;

    // Live side-by-side reference equivalents for USD/Check/USDT amounts
    double? officialEq;
    double? cashEq;
    double? p2pEq;
    final isUsdLike = from.key.startsWith('usd_') || from.key.startsWith('p2p_usdt');
    if (isUsdLike && safeAmt > 0) {
      final off = findByKey(catalog, 'cbl_sell');
      final cash = findByKey(catalog, 'usd_cash');
      final p2p = findByKey(catalog, 'p2p_usdt_buy');
      if (off != null) officialEq = safeAmt * off.lydPerUnit;
      if (cash != null && from.key != 'usd_cash') {
        cashEq = safeAmt * cash.lydPerUnit;
      }
      if (p2p != null && !from.key.startsWith('p2p_usdt')) {
        p2pEq = safeAmt * p2p.lydPerUnit;
      }
    }

    return ConversionResult(
      inputAmount: safeAmt,
      effectiveRate: crossRate,
      grossOutput: grossOutput,
      commissionLyd: commLyd,
      commissionInOutput: commInOut,
      netOutput: netOutput,
      officialEquivalentLyd: officialEq,
      cashEquivalentLyd: cashEq,
      p2pEquivalentLyd: p2pEq,
    );
  }
}
