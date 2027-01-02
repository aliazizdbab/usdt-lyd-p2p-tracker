import 'dart:convert';
import 'dart:math' as math;

import 'price_snapshot.dart';

class P2POrderAd {
  const P2POrderAd({
    required this.advNo,
    required this.tradeType,
    required this.price,
    required this.tradableQuantity,
    required this.minSingleTransAmount,
    required this.maxSingleTransAmount,
    required this.advertiserName,
    this.monthOrderCount = 0,
    this.monthFinishRate = 0,
    this.positiveRate = 0,
    this.payMethods = const [],
    this.isMerchant = false,
  });

  final String advNo;
  final String tradeType; // 'BUY' (user buying USDT = Asks) or 'SELL' (user selling USDT = Bids)
  final double price;
  final double tradableQuantity;
  final double minSingleTransAmount;
  final double maxSingleTransAmount;
  final String advertiserName;
  final int monthOrderCount;
  final double monthFinishRate;
  final double positiveRate;
  final List<String> payMethods;
  final bool isMerchant;

  double get notionalLyd => price * tradableQuantity;

  Map<String, dynamic> toJson() => {
        'id': advNo,
        'side': tradeType,
        'p': price,
        'q': tradableQuantity,
        'min': minSingleTransAmount,
        'max': maxSingleTransAmount,
        'nick': advertiserName,
        'moc': monthOrderCount,
        'mfr': monthFinishRate,
        'pr': positiveRate,
        'pm': payMethods,
        'm': isMerchant ? 1 : 0,
      };

  factory P2POrderAd.fromJson(Map<String, dynamic> j) => P2POrderAd(
        advNo: (j['id'] ?? '').toString(),
        tradeType: (j['side'] ?? 'BUY').toString(),
        price: (j['p'] as num?)?.toDouble() ?? 0,
        tradableQuantity: (j['q'] as num?)?.toDouble() ?? 0,
        minSingleTransAmount: (j['min'] as num?)?.toDouble() ?? 0,
        maxSingleTransAmount: (j['max'] as num?)?.toDouble() ?? 0,
        advertiserName: (j['nick'] ?? '').toString(),
        monthOrderCount: (j['moc'] as num?)?.toInt() ?? 0,
        monthFinishRate: (j['mfr'] as num?)?.toDouble() ?? 0,
        positiveRate: (j['pr'] as num?)?.toDouble() ?? 0,
        payMethods: (j['pm'] is List)
            ? (j['pm'] as List).map((e) => e.toString()).toList()
            : const [],
        isMerchant: (j['m'] == 1 || j['m'] == true),
      );
}

enum P2POrderEventType { filled, cancelled, added, repriced }

class P2POrderEvent {
  const P2POrderEvent({
    required this.timestampUtc,
    required this.advNo,
    required this.side,
    required this.eventType,
    required this.price,
    required this.deltaUsdt,
    required this.remainingUsdt,
    required this.advertiserName,
    this.oldPrice,
  });

  final DateTime timestampUtc;
  final String advNo;
  final String side; // 'BUY' | 'SELL'
  final P2POrderEventType eventType;
  final double price;
  final double deltaUsdt;
  final double remainingUsdt;
  final String advertiserName;
  final double? oldPrice;

  Map<String, dynamic> toJson() => {
        'ts': timestampUtc.toIso8601String(),
        'id': advNo,
        'side': side,
        'type': eventType.name,
        'p': price,
        'dq': deltaUsdt,
        'rq': remainingUsdt,
        'nick': advertiserName,
        if (oldPrice != null) 'op': oldPrice,
      };

  factory P2POrderEvent.fromJson(Map<String, dynamic> j) {
    final tName = (j['type'] ?? 'filled').toString();
    final et = P2POrderEventType.values.firstWhere(
      (e) => e.name == tName,
      orElse: () => P2POrderEventType.filled,
    );
    return P2POrderEvent(
      timestampUtc: DateTime.tryParse((j['ts'] ?? '').toString())?.toUtc() ??
          DateTime.now().toUtc(),
      advNo: (j['id'] ?? '').toString(),
      side: (j['side'] ?? 'BUY').toString(),
      eventType: et,
      price: (j['p'] as num?)?.toDouble() ?? 0,
      deltaUsdt: (j['dq'] as num?)?.toDouble() ?? 0,
      remainingUsdt: (j['rq'] as num?)?.toDouble() ?? 0,
      advertiserName: (j['nick'] ?? '').toString(),
      oldPrice: (j['op'] as num?)?.toDouble(),
    );
  }
}

class P2PDepthPoint {
  const P2PDepthPoint({
    required this.price,
    required this.levelUsdt,
    required this.cumulativeUsdt,
  });

  final double price;
  final double levelUsdt;
  final double cumulativeUsdt;
}

class P2PLiquidityBucket {
  const P2PLiquidityBucket({
    required this.priceLevel,
    required this.side,
    required this.totalUsdt,
    required this.whaleUsdt,
    required this.largeUsdt,
    required this.midUsdt,
    required this.smallUsdt,
    required this.adCount,
    required this.cumulativeUsdt,
  });

  final double priceLevel;
  final String side; // 'SELL' (bids below mid) or 'BUY' (asks above mid)
  final double totalUsdt;
  final double whaleUsdt; // >= 10,000 USDT
  final double largeUsdt; // 2,000 - 10,000 USDT
  final double midUsdt; // 500 - 2,000 USDT
  final double smallUsdt; // < 500 USDT
  final int adCount;
  final double cumulativeUsdt;
}

class P2PLiquidityMapResult {
  const P2PLiquidityMapResult({
    required this.midPrice,
    required this.buckets,
    this.maxWallBelow,
    this.maxWallAbove,
    required this.totalBelowUsdt,
    required this.totalAboveUsdt,
  });

  final double midPrice;
  final List<P2PLiquidityBucket> buckets;
  final P2PLiquidityBucket? maxWallBelow;
  final P2PLiquidityBucket? maxWallAbove;
  final double totalBelowUsdt;
  final double totalAboveUsdt;

  double get maxWallBelowPct => (maxWallBelow != null && midPrice > 0)
      ? ((maxWallBelow!.priceLevel - midPrice) / midPrice) * 100.0
      : 0.0;

  double get maxWallAbovePct => (maxWallAbove != null && midPrice > 0)
      ? ((maxWallAbove!.priceLevel - midPrice) / midPrice) * 100.0
      : 0.0;
}

class P2PSlippageEstimate {
  const P2PSlippageEstimate({
    required this.targetUsdt,
    required this.filledUsdt,
    required this.vwapPrice,
    required this.bestPrice,
    required this.slippagePct,
    required this.ordersConsumed,
    required this.fullyFilled,
  });

  final double targetUsdt;
  final double filledUsdt;
  final double vwapPrice;
  final double bestPrice;
  final double slippagePct;
  final int ordersConsumed;
  final bool fullyFilled;
}

class P2PWhaleStats {
  const P2PWhaleStats({
    required this.top3SharePct,
    required this.whaleCount,
    required this.avgAdSizeUsdt,
    required this.merchantCount,
  });

  final double top3SharePct;
  final int whaleCount;
  final double avgAdSizeUsdt;
  final int merchantCount;
}

class P2POrderBookSnapshot {
  const P2POrderBookSnapshot({
    this.id,
    required this.timestampUtc,
    required this.timestampLibya,
    required this.buyAds,
    required this.sellAds,
    this.events = const [],
    this.filledUsdt = 0,
    this.cancelledUsdt = 0,
  });

  final int? id;
  final DateTime timestampUtc;
  final String timestampLibya;
  /// BUY tab on Binance P2P (merchants selling USDT to buyers — sorted lowest price first = Asks)
  final List<P2POrderAd> buyAds;
  /// SELL tab on Binance P2P (merchants buying USDT from sellers — sorted highest price first = Bids)
  final List<P2POrderAd> sellAds;
  final List<P2POrderEvent> events;
  final double filledUsdt;
  final double cancelledUsdt;

  double get bestBuyPrice => buyAds.isNotEmpty ? buyAds.first.price : 0.0;
  double get bestSellPrice => sellAds.isNotEmpty ? sellAds.first.price : 0.0;

  double get midPrice {
    if (bestBuyPrice > 0 && bestSellPrice > 0) {
      return (bestBuyPrice + bestSellPrice) / 2.0;
    }
    return bestBuyPrice > 0 ? bestBuyPrice : bestSellPrice;
  }

  double get spread =>
      (bestBuyPrice > 0 && bestSellPrice > 0) ? (bestBuyPrice - bestSellPrice) : 0.0;

  double get spreadPct =>
      midPrice > 0 ? (spread / midPrice) * 100.0 : 0.0;

  /// Total USDT available on SELL tab (Bids / Buyers of USDT with LYD demand)
  double get totalBidUsdt =>
      sellAds.fold(0.0, (sum, a) => sum + a.tradableQuantity);

  /// Total USDT available on BUY tab (Asks / Sellers of USDT supply)
  double get totalAskUsdt =>
      buyAds.fold(0.0, (sum, a) => sum + a.tradableQuantity);

  /// Bid / Demand dominance percentage (0..100)
  double get bidPressurePct {
    final tot = totalBidUsdt + totalAskUsdt;
    return tot > 0 ? (totalBidUsdt / tot) * 100.0 : 50.0;
  }

  double get askPressurePct => 100.0 - bidPressurePct;

  P2POrderBookSnapshot copyWith({
    int? id,
    List<P2POrderEvent>? events,
    double? filledUsdt,
    double? cancelledUsdt,
  }) =>
      P2POrderBookSnapshot(
        id: id ?? this.id,
        timestampUtc: timestampUtc,
        timestampLibya: timestampLibya,
        buyAds: buyAds,
        sellAds: sellAds,
        events: events ?? this.events,
        filledUsdt: filledUsdt ?? this.filledUsdt,
        cancelledUsdt: cancelledUsdt ?? this.cancelledUsdt,
      );

  List<String> get allPaymentMethods {
    final counts = <String, int>{};
    for (final a in [...buyAds, ...sellAds]) {
      for (final pm in a.payMethods) {
        if (pm.trim().isNotEmpty) {
          counts[pm] = (counts[pm] ?? 0) + 1;
        }
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.map((e) => e.key).take(10).toList();
  }

  P2POrderBookSnapshot filterByPayment(String? paymentMethod) {
    if (paymentMethod == null || paymentMethod.isEmpty) return this;
    return P2POrderBookSnapshot(
      id: id,
      timestampUtc: timestampUtc,
      timestampLibya: timestampLibya,
      buyAds: buyAds
          .where((a) => a.payMethods.contains(paymentMethod))
          .toList(),
      sellAds: sellAds
          .where((a) => a.payMethods.contains(paymentMethod))
          .toList(),
      events: events,
      filledUsdt: filledUsdt,
      cancelledUsdt: cancelledUsdt,
    );
  }

  Map<String, Object?> toDbMap() => {
        'timestamp_utc': timestampUtc.toIso8601String(),
        'timestamp_libya': timestampLibya,
        'mid_price': double.parse(midPrice.toStringAsFixed(4)),
        'spread': double.parse(spread.toStringAsFixed(4)),
        'total_buy_usdt': double.parse(totalBidUsdt.toStringAsFixed(2)),
        'total_sell_usdt': double.parse(totalAskUsdt.toStringAsFixed(2)),
        'filled_usdt': double.parse(filledUsdt.toStringAsFixed(2)),
        'cancelled_usdt': double.parse(cancelledUsdt.toStringAsFixed(2)),
        'payload_json': jsonEncode({
          'buy': buyAds.map((e) => e.toJson()).toList(),
          'sell': sellAds.map((e) => e.toJson()).toList(),
          'events': events.map((e) => e.toJson()).toList(),
        }),
      };

  factory P2POrderBookSnapshot.fromDbMap(Map<String, Object?> map) {
    final tsUtc =
        DateTime.tryParse((map['timestamp_utc'] as String?) ?? '')?.toUtc() ??
            DateTime.now().toUtc();
    final tsLibya = (map['timestamp_libya'] as String?) ??
        PriceSnapshot.formatLibyaTime(tsUtc);
    List<P2POrderAd> buy = const [];
    List<P2POrderAd> sell = const [];
    List<P2POrderEvent> evs = const [];
    try {
      final raw = map['payload_json'] as String?;
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        buy = ((decoded['buy'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) => P2POrderAd.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        sell = ((decoded['sell'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) => P2POrderAd.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        evs = ((decoded['events'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) => P2POrderEvent.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      }
    } catch (_) {}

    return P2POrderBookSnapshot(
      id: (map['id'] as num?)?.toInt(),
      timestampUtc: tsUtc,
      timestampLibya: tsLibya,
      buyAds: buy,
      sellAds: sell,
      events: evs,
      filledUsdt: (map['filled_usdt'] as num?)?.toDouble() ?? 0.0,
      cancelledUsdt: (map['cancelled_usdt'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Pure-Dart analytical engine for P2P Order Book flow, depth curves,
/// liquidity wall clustering, slippage impact, and whale concentration.
class P2POrderBookAnalyzer {
  P2POrderBookAnalyzer._();

  /// Compares two consecutive snapshots to infer executed (filled),
  /// cancelled/pulled, newly added, and repriced P2P ads.
  static List<P2POrderEvent> diffSnapshots(
    P2POrderBookSnapshot? prev,
    P2POrderBookSnapshot curr,
  ) {
    if (prev == null) return const [];
    final events = <P2POrderEvent>[];

    void diffSide(List<P2POrderAd> oldList, List<P2POrderAd> newList, String side) {
      final oldById = {for (final a in oldList) a.advNo: a};
      final newById = {for (final a in newList) a.advNo: a};
      // Track merchant order counts in the new snapshot (across both sides)
      final newOrderCountByNick = <String, int>{};
      for (final a in [...curr.buyAds, ...curr.sellAds]) {
        final curMax = newOrderCountByNick[a.advertiserName] ?? 0;
        if (a.monthOrderCount > curMax) {
          newOrderCountByNick[a.advertiserName] = a.monthOrderCount;
        }
      }

      // 1. Check updated / filled / repriced existing ads
      for (final entry in newById.entries) {
        final id = entry.key;
        final curAd = entry.value;
        final oldAd = oldById[id];
        if (oldAd == null) {
          events.add(
            P2POrderEvent(
              timestampUtc: curr.timestampUtc,
              advNo: id,
              side: side,
              eventType: P2POrderEventType.added,
              price: curAd.price,
              deltaUsdt: curAd.tradableQuantity,
              remainingUsdt: curAd.tradableQuantity,
              advertiserName: curAd.advertiserName,
            ),
          );
          continue;
        }

        final qtyDrop = oldAd.tradableQuantity - curAd.tradableQuantity;
        if (qtyDrop >= 1.0) {
          events.add(
            P2POrderEvent(
              timestampUtc: curr.timestampUtc,
              advNo: id,
              side: side,
              eventType: P2POrderEventType.filled,
              price: curAd.price,
              deltaUsdt: double.parse(qtyDrop.toStringAsFixed(2)),
              remainingUsdt: curAd.tradableQuantity,
              advertiserName: curAd.advertiserName,
            ),
          );
        }

        if ((curAd.price - oldAd.price).abs() >= 0.005) {
          events.add(
            P2POrderEvent(
              timestampUtc: curr.timestampUtc,
              advNo: id,
              side: side,
              eventType: P2POrderEventType.repriced,
              price: curAd.price,
              oldPrice: oldAd.price,
              deltaUsdt: curAd.tradableQuantity,
              remainingUsdt: curAd.tradableQuantity,
              advertiserName: curAd.advertiserName,
            ),
          );
        }
      }

      // 2. Check disappeared ads -> distinguish Filled vs Cancelled/Pulled
      for (final entry in oldById.entries) {
        if (newById.containsKey(entry.key)) continue;
        final oldAd = entry.value;
        final latestMoc = newOrderCountByNick[oldAd.advertiserName];
        final orderCountIncremented =
            latestMoc != null && latestMoc > oldAd.monthOrderCount;
        final nearMinNotional = oldAd.minSingleTransAmount > 0 &&
            (oldAd.tradableQuantity * oldAd.price) <=
                (oldAd.minSingleTransAmount * 1.5);
        final isLikelyFilled = orderCountIncremented ||
            nearMinNotional ||
            oldAd.tradableQuantity <= 60.0;

        events.add(
          P2POrderEvent(
            timestampUtc: curr.timestampUtc,
            advNo: oldAd.advNo,
            side: side,
            eventType: isLikelyFilled
                ? P2POrderEventType.filled
                : P2POrderEventType.cancelled,
            price: oldAd.price,
            deltaUsdt: double.parse(oldAd.tradableQuantity.toStringAsFixed(2)),
            remainingUsdt: 0,
            advertiserName: oldAd.advertiserName,
          ),
        );
      }
    }

    diffSide(prev.buyAds, curr.buyAds, 'BUY');
    diffSide(prev.sellAds, curr.sellAds, 'SELL');
    return events;
  }

  /// Builds cumulative Bid (green, left) and Ask (red, right) depth curves.
  static ({List<P2PDepthPoint> bids, List<P2PDepthPoint> asks}) buildDepthCurves(
    List<P2POrderAd> sellAds, // Bids (people buying USDT from sellers)
    List<P2POrderAd> buyAds, // Asks (people selling USDT to buyers)
  ) {
    // Group bids by price (descending from best bid)
    final bidMap = <double, double>{};
    for (final a in sellAds) {
      final p = double.parse(a.price.toStringAsFixed(2));
      bidMap[p] = (bidMap[p] ?? 0) + a.tradableQuantity;
    }
    final bidPrices = bidMap.keys.toList()..sort((a, b) => b.compareTo(a));
    final bidsDesc = <P2PDepthPoint>[];
    var cumBid = 0.0;
    for (final p in bidPrices) {
      final lv = bidMap[p]!;
      cumBid += lv;
      bidsDesc.add(P2PDepthPoint(price: p, levelUsdt: lv, cumulativeUsdt: cumBid));
    }
    // Reverse so X-axis is ascending price (left -> center)
    final bids = bidsDesc.reversed.toList();

    // Group asks by price (ascending from best ask)
    final askMap = <double, double>{};
    for (final a in buyAds) {
      final p = double.parse(a.price.toStringAsFixed(2));
      askMap[p] = (askMap[p] ?? 0) + a.tradableQuantity;
    }
    final askPrices = askMap.keys.toList()..sort();
    final asks = <P2PDepthPoint>[];
    var cumAsk = 0.0;
    for (final p in askPrices) {
      final lv = askMap[p]!;
      cumAsk += lv;
      asks.add(P2PDepthPoint(price: p, levelUsdt: lv, cumulativeUsdt: cumAsk));
    }

    return (bids: bids, asks: asks);
  }

  /// Builds Coinglass-style Liquidity Wall Map grouped by price buckets and order tiers.
  static P2PLiquidityMapResult buildLiquidityMap(
    P2POrderBookSnapshot snap, {
    double bucketStep = 0.02,
  }) {
    final mid = snap.midPrice;
    if (mid <= 0) {
      return const P2PLiquidityMapResult(
        midPrice: 0,
        buckets: [],
        totalBelowUsdt: 0,
        totalAboveUsdt: 0,
      );
    }

    double bucketize(double p) =>
        double.parse(((p / bucketStep).round() * bucketStep).toStringAsFixed(3));

    final belowAcc = <double, List<P2POrderAd>>{};
    final aboveAcc = <double, List<P2POrderAd>>{};

    for (final a in snap.sellAds) {
      final b = bucketize(a.price);
      belowAcc.putIfAbsent(b, () => []).add(a);
    }
    for (final a in snap.buyAds) {
      final b = bucketize(a.price);
      aboveAcc.putIfAbsent(b, () => []).add(a);
    }

    P2PLiquidityBucket makeBucket(
      double level,
      String side,
      List<P2POrderAd> ads,
      double cum,
    ) {
      var w = 0.0, l = 0.0, m = 0.0, s = 0.0;
      for (final a in ads) {
        final q = a.tradableQuantity;
        if (q >= 10000) {
          w += q;
        } else if (q >= 2000) {
          l += q;
        } else if (q >= 500) {
          m += q;
        } else {
          s += q;
        }
      }
      return P2PLiquidityBucket(
        priceLevel: level,
        side: side,
        totalUsdt: w + l + m + s,
        whaleUsdt: w,
        largeUsdt: l,
        midUsdt: m,
        smallUsdt: s,
        adCount: ads.length,
        cumulativeUsdt: cum,
      );
    }

    // Below mid (Bids): cumulative builds outward from mid toward lower prices
    final belowKeys = belowAcc.keys.toList()..sort((a, b) => b.compareTo(a));
    final belowDesc = <P2PLiquidityBucket>[];
    var cumBelow = 0.0;
    P2PLiquidityBucket? maxBelow;
    for (final lv in belowKeys) {
      final ads = belowAcc[lv]!;
      final sum = ads.fold(0.0, (a, b) => a + b.tradableQuantity);
      cumBelow += sum;
      final bk = makeBucket(lv, 'SELL', ads, cumBelow);
      belowDesc.add(bk);
      if (maxBelow == null || bk.totalUsdt > maxBelow.totalUsdt) {
        maxBelow = bk;
      }
    }

    // Above mid (Asks): cumulative builds outward from mid toward higher prices
    final aboveKeys = aboveAcc.keys.toList()..sort();
    final aboveAsc = <P2PLiquidityBucket>[];
    var cumAbove = 0.0;
    P2PLiquidityBucket? maxAbove;
    for (final lv in aboveKeys) {
      final ads = aboveAcc[lv]!;
      final sum = ads.fold(0.0, (a, b) => a + b.tradableQuantity);
      cumAbove += sum;
      final bk = makeBucket(lv, 'BUY', ads, cumAbove);
      aboveAsc.add(bk);
      if (maxAbove == null || bk.totalUsdt > maxAbove.totalUsdt) {
        maxAbove = bk;
      }
    }

    return P2PLiquidityMapResult(
      midPrice: mid,
      buckets: [...belowDesc.reversed, ...aboveAsc],
      maxWallBelow: maxBelow,
      maxWallAbove: maxAbove,
      totalBelowUsdt: cumBelow,
      totalAboveUsdt: cumAbove,
    );
  }

  /// Simulates sweeping the order book for [targetUsdt] to compute VWAP & slippage %.
  static P2PSlippageEstimate estimateSlippage(
    List<P2POrderAd> ads,
    double targetUsdt, {
    required bool isBuyUsdt,
  }) {
    if (ads.isEmpty || targetUsdt <= 0) {
      return P2PSlippageEstimate(
        targetUsdt: targetUsdt,
        filledUsdt: 0,
        vwapPrice: 0,
        bestPrice: 0,
        slippagePct: 0,
        ordersConsumed: 0,
        fullyFilled: false,
      );
    }
    final sorted = List<P2POrderAd>.from(ads)
      ..sort(
        (a, b) => isBuyUsdt
            ? a.price.compareTo(b.price)
            : b.price.compareTo(a.price),
      );
    final best = sorted.first.price;
    var rem = targetUsdt;
    var costLyd = 0.0;
    var consumed = 0;
    for (final a in sorted) {
      if (rem <= 0) break;
      final take = math.min(rem, a.tradableQuantity);
      if (take <= 0) continue;
      costLyd += take * a.price;
      rem -= take;
      consumed++;
    }
    final filled = targetUsdt - rem;
    final vwap = filled > 0 ? costLyd / filled : 0.0;
    final slip = (best > 0 && vwap > 0)
        ? ((vwap - best).abs() / best) * 100.0
        : 0.0;
    return P2PSlippageEstimate(
      targetUsdt: targetUsdt,
      filledUsdt: filled,
      vwapPrice: vwap,
      bestPrice: best,
      slippagePct: slip,
      ordersConsumed: consumed,
      fullyFilled: rem <= 1e-6,
    );
  }

  static P2PWhaleStats computeWhaleStats(List<P2POrderAd> ads) {
    if (ads.isEmpty) {
      return const P2PWhaleStats(
        top3SharePct: 0,
        whaleCount: 0,
        avgAdSizeUsdt: 0,
        merchantCount: 0,
      );
    }
    final total = ads.fold(0.0, (s, a) => s + a.tradableQuantity);
    final byQty = List<P2POrderAd>.from(ads)
      ..sort((a, b) => b.tradableQuantity.compareTo(a.tradableQuantity));
    final top3 = byQty.take(3).fold(0.0, (s, a) => s + a.tradableQuantity);
    final whales = ads.where((a) => a.tradableQuantity >= 5000).length;
    final merchants = ads.where((a) => a.isMerchant).length;
    return P2PWhaleStats(
      top3SharePct: total > 0 ? (top3 / total) * 100.0 : 0.0,
      whaleCount: whales,
      avgAdSizeUsdt: total / ads.length,
      merchantCount: merchants,
    );
  }
}
