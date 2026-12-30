import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'lydollar_models.dart';
import 'price_snapshot.dart';

/// Unified representation of any price series across the entire app:
/// - Binance P2P keys: `p2p_buy`, `p2p_sell`, `p2p_buy_avg`, `p2p_sell_avg`, `p2p_spread`
/// - Source-specific Libya keys: `<assetKey>@<source>`, e.g. `usd_cash@dollar2day`,
///   `usd_cash@almashhad`, `usd_cash@lydollar`, `usd_check@lydollar`
/// - Legacy aggregate Libya keys: `usd_cash`, `usd_check`, `cbl_sell` (all sources merged)
class PriceSeriesKey {
  const PriceSeriesKey({
    required this.rawKey,
    required this.assetKey,
    required this.source,
    required this.isP2p,
  });

  static const String binanceP2pSource = 'binance_p2p';
  static const String notifLiveSource = 'notif_live';
  static const String lydollarSource = 'lydollar';
  static const String almashhadSource = 'almashhad';
  static const String dollar2daySource = 'dollar2day';
  static const String derivedSource = 'derived';

  static const List<String> p2pKeys = [
    'p2p_buy',
    'p2p_sell',
    'p2p_buy_avg',
    'p2p_sell_avg',
    'p2p_spread',
  ];

  static const List<String> orderedSources = [
    binanceP2pSource,
    notifLiveSource,
    lydollarSource,
    almashhadSource,
    dollar2daySource,
    derivedSource,
  ];

  final String rawKey;
  final String assetKey;

  /// Null for legacy combined keys (all sources combined); non-null for P2P or
  /// explicit `assetKey@source` keys.
  final String? source;
  final bool isP2p;

  static bool isP2pKey(String rawKey) => p2pKeys.contains(rawKey);

  factory PriceSeriesKey.parse(String rawKey) {
    final trimmed = rawKey.trim();
    if (isP2pKey(trimmed)) {
      return PriceSeriesKey(
        rawKey: trimmed,
        assetKey: trimmed,
        source: binanceP2pSource,
        isP2p: true,
      );
    }
    final atIdx = trimmed.indexOf('@');
    if (atIdx > 0 && atIdx < trimmed.length - 1) {
      final asset = trimmed.substring(0, atIdx);
      final src = trimmed.substring(atIdx + 1);
      return PriceSeriesKey(
        rawKey: trimmed,
        assetKey: asset,
        source: src,
        isP2p: false,
      );
    }
    return PriceSeriesKey(
      rawKey: trimmed,
      assetKey: trimmed,
      source: null,
      isP2p: false,
    );
  }

  static String compose(String assetKey, String? source) {
    if (isP2pKey(assetKey)) return assetKey;
    if (source == null || source.isEmpty) return assetKey;
    return '$assetKey@$source';
  }

  static int sourceRank(String source) {
    final idx = orderedSources.indexOf(source);
    return idx >= 0 ? idx : 99;
  }

  static String sourceLabel(String? source, {required bool isArabic}) {
    switch (source) {
      case null:
      case '':
      case 'all':
        return isArabic ? 'الكل (مدمج)' : 'All (Merged)';
      case binanceP2pSource:
        return 'Binance P2P';
      case notifLiveSource:
        return isArabic ? 'إشعارات لحظية' : 'Live Alerts';
      case lydollarSource:
        return '@lydollar';
      case almashhadSource:
        return isArabic ? 'المشهد الليبي' : 'Almashhad';
      case dollar2daySource:
        return 'Dollar2Day';
      case derivedSource:
        return isArabic ? 'مؤشر مشتق' : 'Derived';
      default:
        return source;
    }
  }

  static Color sourceColor(String? source) {
    switch (source) {
      case binanceP2pSource:
        return AppColors.binanceGold;
      case notifLiveSource:
        return const Color(0xFF06B6D4);
      case lydollarSource:
        return const Color(0xFF38BDF8);
      case almashhadSource:
        return const Color(0xFFA855F7);
      case dollar2daySource:
        return AppColors.buyGreen;
      case derivedSource:
        return const Color(0xFFF59E0B);
      default:
        return AppColors.textSecondary;
    }
  }

  static String p2pLabel(String key, {required bool isArabic, bool compact = false}) {
    switch (key) {
      case 'p2p_buy':
        return compact
            ? (isArabic ? 'شراء P2P' : 'P2P Buy')
            : (isArabic ? 'شراء P2P (أفضل)' : 'P2P Buy (Best)');
      case 'p2p_sell':
        return compact
            ? (isArabic ? 'بيع P2P' : 'P2P Sell')
            : (isArabic ? 'بيع P2P (أفضل)' : 'P2P Sell (Best)');
      case 'p2p_buy_avg':
        return isArabic ? 'شراء P2P (متوسط 5)' : 'P2P Buy (Avg 5)';
      case 'p2p_sell_avg':
        return isArabic ? 'بيع P2P (متوسط 5)' : 'P2P Sell (Avg 5)';
      case 'p2p_spread':
        return isArabic ? 'سبريد P2P' : 'P2P Spread';
      default:
        return key;
    }
  }

  static String labelForKey(
    String rawKey,
    List<LydollarAssetSummary> summaries, {
    required bool isArabic,
    bool includeSourceSuffix = true,
    bool compact = false,
  }) {
    final parsed = PriceSeriesKey.parse(rawKey);
    if (parsed.isP2p) {
      return p2pLabel(parsed.assetKey, isArabic: isArabic, compact: compact);
    }

    LydollarAssetSummary? match;
    if (parsed.source != null) {
      for (final s in summaries) {
        if (s.assetKey == parsed.assetKey && s.latestSource == parsed.source) {
          match = s;
          break;
        }
      }
    }
    match ??= summaries.cast<LydollarAssetSummary?>().firstWhere(
          (s) => s?.assetKey == parsed.assetKey,
          orElse: () => null,
        );

    final base = match != null
        ? match.labelFor(isArabic: isArabic)
        : parsed.assetKey;
    if (includeSourceSuffix && parsed.source != null) {
      return '$base (${sourceLabel(parsed.source, isArabic: isArabic)})';
    }
    return base;
  }

  static double? livePriceForKey(
    String rawKey, {
    PriceSnapshot? latestP2p,
    List<LydollarAssetSummary> bySourceSummaries = const [],
    List<LydollarAssetSummary> combinedSummaries = const [],
  }) {
    final parsed = PriceSeriesKey.parse(rawKey);
    if (parsed.isP2p) {
      if (latestP2p == null) return null;
      return switch (parsed.assetKey) {
        'p2p_buy' => latestP2p.buyBestPrice,
        'p2p_sell' => latestP2p.sellBestPrice,
        'p2p_buy_avg' => latestP2p.buyAvgPrice,
        'p2p_sell_avg' => latestP2p.sellAvgPrice,
        'p2p_spread' => latestP2p.spread,
        _ => null,
      };
    }
    if (parsed.source != null) {
      for (final s in bySourceSummaries) {
        if (s.assetKey == parsed.assetKey && s.latestSource == parsed.source) {
          return s.latestPrice;
        }
      }
    }
    for (final s in combinedSummaries) {
      if (s.assetKey == parsed.assetKey) return s.latestPrice;
    }
    for (final s in bySourceSummaries) {
      if (s.assetKey == parsed.assetKey) return s.latestPrice;
    }
    return null;
  }
}
