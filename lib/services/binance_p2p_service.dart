import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../models/p2p_order_book.dart';
import '../models/price_snapshot.dart';

class BinanceP2PException implements Exception {
  BinanceP2PException(this.message);
  final String message;

  @override
  String toString() => 'BinanceP2PException: $message';
}

class BinanceP2PService {
  BinanceP2PService({http.Client? client}) : _client = client ?? http.Client();

  static const String endpoint =
      'https://p2p.binance.com/bapi/c2c/v2/friendly/c2c/adv/search';

  static const Map<String, String> _headers = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
    'Origin': 'https://p2p.binance.com',
    'Referer': 'https://p2p.binance.com/en/trade/all-payments/USDT?fiat=LYD',
  };

  final http.Client _client;

  /// Fetches both BUY and SELL offers for USDT/LYD and returns a snapshot.
  ///
  /// Uses retry logic with exponential backoff for temporary network errors
  /// or Binance rate limits (HTTP 429 / 5xx).
  Future<PriceSnapshot> fetchSnapshot({
    bool filterOutliers = true,
    int maxRetries = 3,
  }) async {
    final results = await Future.wait([
      _fetchOffers(tradeType: 'BUY', maxRetries: maxRetries),
      _fetchOffers(tradeType: 'SELL', maxRetries: maxRetries),
    ]);

    final rawBuy = results[0];
    final rawSell = results[1];

    final buyOffers = filterOutliers ? _filterValidOffers(rawBuy) : rawBuy;
    final sellOffers = filterOutliers ? _filterValidOffers(rawSell) : rawSell;

    if (buyOffers.isEmpty || sellOffers.isEmpty) {
      throw BinanceP2PException(
        'Insufficient valid USDT/LYD offers returned by Binance P2P.',
      );
    }

    // BUY tab: lowest price first is best for buyers.
    buyOffers.sort((a, b) => a.price.compareTo(b.price));
    // SELL tab: highest price first is best for sellers.
    sellOffers.sort((a, b) => b.price.compareTo(a.price));

    final buyBest = buyOffers.first.price;
    final buyTop5 = buyOffers.take(5).map((e) => e.price).toList();
    final buyAvg = buyTop5.reduce((a, b) => a + b) / buyTop5.length;

    final sellBest = sellOffers.first.price;
    final sellTop5 = sellOffers.take(5).map((e) => e.price).toList();
    final sellAvg = sellTop5.reduce((a, b) => a + b) / sellTop5.length;

    final spread = buyBest - sellBest;
    final base = sellBest > 0 ? sellBest : buyBest;
    final spreadPercent = base > 0 ? (spread / base) * 100 : 0.0;

    final nowUtc = DateTime.now().toUtc();
    return PriceSnapshot(
      timestampUtc: nowUtc,
      timestampLibya: PriceSnapshot.formatLibyaTime(nowUtc),
      buyBestPrice: _round4(buyBest),
      buyAvgPrice: _round4(buyAvg),
      sellBestPrice: _round4(sellBest),
      sellAvgPrice: _round4(sellAvg),
      spread: _round4(spread),
      spreadPercent: _round2(spreadPercent),
      buySampleCount: buyTop5.length,
      sellSampleCount: sellTop5.length,
    );
  }

  Future<List<P2POffer>> _fetchOffers({
    required String tradeType,
    required int maxRetries,
  }) async {
    final payload = jsonEncode({
      'asset': 'USDT',
      'fiat': 'LYD',
      'merchantCheck': false,
      'page': 1,
      'payTypes': const <String>[],
      'publisherType': null,
      'rows': 10,
      'tradeType': tradeType,
    });

    Object? lastError;

    for (var attempt = 0; attempt < maxRetries; attempt++) {
      try {
        final response = await _client
            .post(Uri.parse(endpoint), headers: _headers, body: payload)
            .timeout(const Duration(seconds: 15));

        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body) as Map<String, dynamic>;
          final data = (decoded['data'] as List<dynamic>?) ?? const [];
          final offers = <P2POffer>[];

          for (final item in data) {
            if (item is! Map<String, dynamic>) continue;
            final adv = item['adv'] as Map<String, dynamic>?;
            final advertiser = item['advertiser'] as Map<String, dynamic>?;
            if (adv == null) continue;

            final price = double.tryParse(adv['price']?.toString() ?? '');
            if (price == null || price <= 0) continue;

            final tradable =
                double.tryParse(adv['tradableQuantity']?.toString() ?? '') ?? 0;
            final minAmt =
                double.tryParse(adv['minSingleTransAmount']?.toString() ?? '') ??
                    0;
            final maxAmt =
                double.tryParse(adv['maxSingleTransAmount']?.toString() ?? '') ??
                    0;
            final privilegeDesc = item['privilegeDesc']?.toString() ?? '';
            final isPromoted =
                privilegeDesc.isNotEmpty || item['privilegeType'] != null;

            offers.add(
              P2POffer(
                price: price,
                tradableQuantity: tradable,
                minSingleTransAmount: minAmt,
                maxSingleTransAmount: maxAmt,
                advertiserName: advertiser?['nickName']?.toString() ?? '',
                isPromoted: isPromoted,
              ),
            );
          }

          if (offers.isEmpty) {
            throw BinanceP2PException('Empty $tradeType list from Binance.');
          }
          return offers;
        }

        if (response.statusCode == 429 || response.statusCode >= 500) {
          lastError = BinanceP2PException(
            'HTTP ${response.statusCode} for $tradeType',
          );
        } else {
          throw BinanceP2PException(
            'Unexpected HTTP ${response.statusCode} for $tradeType',
          );
        }
      } catch (e) {
        lastError = e;
      }

      if (attempt < maxRetries - 1) {
        final delayMs = 800 * pow(2, attempt).toInt();
        await Future<void>.delayed(Duration(milliseconds: delayMs));
      }
    }

    throw BinanceP2PException(
      'Failed to fetch $tradeType prices after $maxRetries attempts: $lastError',
    );
  }

  /// Removes promoted ads (when non-promoted ads exist) and extreme price outliers.
  List<P2POffer> _filterValidOffers(List<P2POffer> offers) {
    if (offers.isEmpty) return offers;

    // 1. Exclude promoted/sponsored ads if enough organic offers remain.
    final nonPromoted = offers.where((o) => !o.isPromoted).toList();
    var working = nonPromoted.length >= 5 ? nonPromoted : List<P2POffer>.from(offers);

    // 2. Keep offers with positive tradable quantity.
    final tradable = working.where((o) => o.tradableQuantity > 0).toList();
    if (tradable.length >= 3) {
      working = tradable;
    }

    // 3. Outlier filtering using median ± 12% band (or IQR fallback).
    if (working.length >= 5) {
      final sortedPrices = working.map((o) => o.price).toList()..sort();
      final median = sortedPrices[sortedPrices.length ~/ 2];
      final lower = median * 0.88;
      final upper = median * 1.12;
      final filtered =
          working.where((o) => o.price >= lower && o.price <= upper).toList();
      if (filtered.length >= 3) {
        working = filtered;
      }
    }

    return working;
  }

  double _round4(double v) => (v * 10000).round() / 10000;
  double _round2(double v) => (v * 100).round() / 100;

  /// Fetches multi-page active BUY and SELL order books (up to 40 ads per side)
  /// with full merchant/payment metadata for Order Book, Depth Chart & Liquidity Map.
  Future<P2POrderBookSnapshot> fetchFullOrderBook({
    int pages = 2,
    int rowsPerPage = 20,
    int maxRetries = 2,
  }) async {
    Future<List<P2POrderAd>> fetchSide(String tradeType) async {
      final byId = <String, P2POrderAd>{};
      for (var page = 1; page <= pages; page++) {
        final payload = jsonEncode({
          'asset': 'USDT',
          'fiat': 'LYD',
          'merchantCheck': false,
          'page': page,
          'payTypes': const <String>[],
          'publisherType': null,
          'rows': rowsPerPage,
          'tradeType': tradeType,
        });
        for (var attempt = 0; attempt < maxRetries; attempt++) {
          try {
            final response = await _client
                .post(Uri.parse(endpoint), headers: _headers, body: payload)
                .timeout(const Duration(seconds: 15));
            if (response.statusCode == 200) {
              final decoded =
                  jsonDecode(response.body) as Map<String, dynamic>;
              final data = (decoded['data'] as List<dynamic>?) ?? const [];
              if (data.isEmpty) return byId.values.toList();
              for (final item in data) {
                if (item is! Map<String, dynamic>) continue;
                final adv = item['adv'] as Map<String, dynamic>?;
                final advertiser = item['advertiser'] as Map<String, dynamic>?;
                if (adv == null) continue;
                final advNo = adv['advNo']?.toString() ?? '';
                final price = double.tryParse(adv['price']?.toString() ?? '');
                if (advNo.isEmpty || price == null || price <= 0) continue;
                final tradable = double.tryParse(
                        adv['tradableQuantity']?.toString() ?? '') ??
                    0.0;
                final minAmt = double.tryParse(
                        adv['minSingleTransAmount']?.toString() ?? '') ??
                    0.0;
                final maxAmt = double.tryParse(
                        adv['maxSingleTransAmount']?.toString() ?? '') ??
                    0.0;
                final methods = <String>[];
                final rawMethods = adv['tradeMethods'];
                if (rawMethods is List) {
                  for (final m in rawMethods) {
                    if (m is Map) {
                      final name = (m['tradeMethodShortName'] ??
                              m['tradeMethodName'] ??
                              m['identifier'] ??
                              '')
                          .toString()
                          .trim();
                      if (name.isNotEmpty && !methods.contains(name)) {
                        methods.add(name);
                      }
                    }
                  }
                }
                byId[advNo] = P2POrderAd(
                  advNo: advNo,
                  tradeType: tradeType,
                  price: price,
                  tradableQuantity: tradable,
                  minSingleTransAmount: minAmt,
                  maxSingleTransAmount: maxAmt,
                  advertiserName: advertiser?['nickName']?.toString() ?? '',
                  monthOrderCount:
                      (advertiser?['monthOrderCount'] as num?)?.toInt() ?? 0,
                  monthFinishRate:
                      (advertiser?['monthFinishRate'] as num?)?.toDouble() ?? 0,
                  positiveRate:
                      (advertiser?['positiveRate'] as num?)?.toDouble() ?? 0,
                  payMethods: methods,
                  isMerchant:
                      (advertiser?['userType']?.toString() ?? '') == 'merchant',
                );
              }
              if (data.length < rowsPerPage) {
                return byId.values.toList();
              }
              break;
            }
          } catch (_) {
            if (attempt == maxRetries - 1) break;
            await Future<void>.delayed(
                Duration(milliseconds: 500 * (attempt + 1)));
          }
        }
      }
      return byId.values.toList();
    }

    final results = await Future.wait([
      fetchSide('BUY'),
      fetchSide('SELL'),
    ]);
    final buyAds = results[0]..sort((a, b) => a.price.compareTo(b.price));
    final sellAds = results[1]..sort((a, b) => b.price.compareTo(a.price));
    final nowUtc = DateTime.now().toUtc();
    return P2POrderBookSnapshot(
      timestampUtc: nowUtc,
      timestampLibya: PriceSnapshot.formatLibyaTime(nowUtc),
      buyAds: buyAds,
      sellAds: sellAds,
    );
  }

  /// Downloads 24/7 cloud archived P2P depth snapshots for historical reference dates.
  Future<List<P2POrderBookSnapshot>> fetchCloudDepthArchive(
    String githubRepo,
  ) async {
    try {
      final t = DateTime.now().millisecondsSinceEpoch;
      final uri = Uri.parse(
        'https://raw.githubusercontent.com/$githubRepo/history-data/p2p_depth.json?t=$t',
      );
      final resp = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) return const [];
      final decoded = jsonDecode(resp.body);
      if (decoded is! Map<String, dynamic> || decoded['snapshots'] is! List) {
        return const [];
      }
      final out = <P2POrderBookSnapshot>[];
      for (final raw in decoded['snapshots'] as List) {
        if (raw is! Map) continue;
        final m = Map<String, dynamic>.from(raw);
        final tsUtc =
            DateTime.tryParse((m['ts'] ?? '').toString())?.toUtc() ??
                DateTime.now().toUtc();
        final buy = ((m['buy'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => P2POrderAd.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        final sell = ((m['sell'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => P2POrderAd.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        final evs = ((m['events'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => P2POrderEvent.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        out.add(
          P2POrderBookSnapshot(
            timestampUtc: tsUtc,
            timestampLibya: (m['ts_ly'] ?? PriceSnapshot.formatLibyaTime(tsUtc))
                .toString(),
            buyAds: buy,
            sellAds: sell,
            events: evs,
            filledUsdt: (m['filled'] as num?)?.toDouble() ?? 0.0,
            cancelledUsdt: (m['cancelled'] as num?)?.toDouble() ?? 0.0,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  void dispose() => _client.close();
}
