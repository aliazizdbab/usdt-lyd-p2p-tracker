class PriceSnapshot {
  const PriceSnapshot({
    this.id,
    required this.timestampUtc,
    required this.timestampLibya,
    required this.buyBestPrice,
    required this.buyAvgPrice,
    required this.sellBestPrice,
    required this.sellAvgPrice,
    required this.spread,
    required this.spreadPercent,
    this.buySampleCount = 0,
    this.sellSampleCount = 0,
  });

  final int? id;
  final DateTime timestampUtc;
  final String timestampLibya;
  final double buyBestPrice;
  final double buyAvgPrice;
  final double sellBestPrice;
  final double sellAvgPrice;
  final double spread;
  final double spreadPercent;
  final int buySampleCount;
  final int sellSampleCount;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'timestamp_utc': timestampUtc.toIso8601String(),
        'timestamp_libya': timestampLibya,
        'buy_best_price': buyBestPrice,
        'buy_avg_price': buyAvgPrice,
        'sell_best_price': sellBestPrice,
        'sell_avg_price': sellAvgPrice,
        'spread': spread,
        'spread_percent': spreadPercent,
        'buy_sample_count': buySampleCount,
        'sell_sample_count': sellSampleCount,
      };

  factory PriceSnapshot.fromMap(Map<String, Object?> map) {
    final rawUtc = (map['timestamp_utc'] as String?) ?? DateTime.now().toUtc().toIso8601String();
    final parsedUtc = DateTime.tryParse(rawUtc)?.toUtc() ?? DateTime.now().toUtc();
    return PriceSnapshot(
      id: map['id'] as int?,
      timestampUtc: parsedUtc,
      timestampLibya: (map['timestamp_libya'] as String?) ?? formatLibyaTime(parsedUtc),
      buyBestPrice: (map['buy_best_price'] as num).toDouble(),
      buyAvgPrice: (map['buy_avg_price'] as num).toDouble(),
      sellBestPrice: (map['sell_best_price'] as num).toDouble(),
      sellAvgPrice: (map['sell_avg_price'] as num).toDouble(),
      spread: (map['spread'] as num).toDouble(),
      spreadPercent: (map['spread_percent'] as num?)?.toDouble() ?? 0.0,
      buySampleCount: (map['buy_sample_count'] as int?) ?? 0,
      sellSampleCount: (map['sell_sample_count'] as int?) ?? 0,
    );
  }

  /// Libya uses UTC+2 (Eastern European Time) year-round.
  static DateTime toLibyaDateTime(DateTime utc) =>
      utc.toUtc().add(const Duration(hours: 2));

  static String formatLibyaTime(DateTime utc) {
    final ly = toLibyaDateTime(utc);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${ly.year}-${two(ly.month)}-${two(ly.day)} ${two(ly.hour)}:${two(ly.minute)}:${two(ly.second)}';
  }

  String toCsvRow() => [
        timestampUtc.toIso8601String(),
        timestampLibya,
        buyBestPrice.toStringAsFixed(4),
        buyAvgPrice.toStringAsFixed(4),
        sellBestPrice.toStringAsFixed(4),
        sellAvgPrice.toStringAsFixed(4),
        spread.toStringAsFixed(4),
        spreadPercent.toStringAsFixed(2),
        buySampleCount.toString(),
        sellSampleCount.toString(),
      ].join(',');

  static const String csvHeader =
      'timestamp_utc,timestamp_libya,buy_best_price,buy_avg_price,sell_best_price,sell_avg_price,spread_lyd,spread_percent,buy_sample_count,sell_sample_count';
}

class P2POffer {
  const P2POffer({
    required this.price,
    required this.tradableQuantity,
    required this.minSingleTransAmount,
    required this.maxSingleTransAmount,
    required this.advertiserName,
    required this.isPromoted,
  });

  final double price;
  final double tradableQuantity;
  final double minSingleTransAmount;
  final double maxSingleTransAmount;
  final String advertiserName;
  final bool isPromoted;
}
