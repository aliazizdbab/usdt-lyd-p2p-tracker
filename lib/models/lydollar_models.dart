import 'price_snapshot.dart';

enum LydollarCategory { currency, official, metals, other }

class LydollarRatePoint {
  const LydollarRatePoint({
    this.id,
    required this.msgId,
    required this.assetKey,
    required this.labelAr,
    required this.labelEn,
    required this.category,
    required this.unit,
    required this.price,
    required this.timestampUtc,
    required this.timestampLibya,
    this.source = 'lydollar',
  });

  final int? id;
  final int msgId;
  final String assetKey;
  final String labelAr;
  final String labelEn;
  final LydollarCategory category;
  final String unit;
  final double price;
  final DateTime timestampUtc;
  final String timestampLibya;
  final String source;

  static String sourceLabel(String source, {required bool isArabic}) {
    switch (source) {
      case 'notif_live':
        return isArabic ? 'إشعارات لحظية' : 'Live Alerts';
      case 'lydollar':
        return '@lydollar';
      case 'almashhad':
        return isArabic ? 'المشهد الليبي' : 'Almashhad';
      case 'dollar2day':
        return 'Dollar2Day';
      case 'derived':
        return isArabic ? 'مؤشر محسوب' : 'Derived';
      default:
        return source;
    }
  }

  String labelFor({required bool isArabic}) => isArabic ? labelAr : labelEn;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'msg_id': msgId,
        'asset_key': assetKey,
        'label_ar': labelAr,
        'label_en': labelEn,
        'category': category.name,
        'unit': unit,
        'price': price,
        'timestamp_utc': timestampUtc.toIso8601String(),
        'timestamp_libya': timestampLibya,
        'source': source,
      };

  Map<String, dynamic> toJson() => {
        'msg_id': msgId,
        'asset_key': assetKey,
        'label_ar': labelAr,
        'label_en': labelEn,
        'category': category.name,
        'unit': unit,
        'price': price,
        'timestamp_utc': timestampUtc.toIso8601String(),
        'timestamp_libya': timestampLibya,
        'source': source,
      };

  factory LydollarRatePoint.fromMap(Map<String, Object?> map) {
    final rawUtc = (map['timestamp_utc'] as String?) ??
        DateTime.now().toUtc().toIso8601String();
    final parsedUtc =
        DateTime.tryParse(rawUtc)?.toUtc() ?? DateTime.now().toUtc();
    final rawCat = (map['category'] as String?) ?? 'other';
    return LydollarRatePoint(
      id: map['id'] as int?,
      msgId: (map['msg_id'] as num?)?.toInt() ?? 0,
      assetKey: (map['asset_key'] as String?) ?? 'other',
      labelAr: (map['label_ar'] as String?) ?? '',
      labelEn: (map['label_en'] as String?) ?? '',
      category: LydollarCategory.values.firstWhere(
        (e) => e.name == rawCat,
        orElse: () => LydollarCategory.other,
      ),
      unit: (map['unit'] as String?) ?? 'LYD',
      price: (map['price'] as num?)?.toDouble() ?? 0.0,
      timestampUtc: parsedUtc,
      timestampLibya: (map['timestamp_libya'] as String?) ??
          PriceSnapshot.formatLibyaTime(parsedUtc),
      source: (map['source'] as String?) ?? 'lydollar',
    );
  }
}

class LydollarAssetSummary {
  const LydollarAssetSummary({
    required this.assetKey,
    required this.labelAr,
    required this.labelEn,
    required this.category,
    required this.unit,
    required this.latestPrice,
    this.previousPrice,
    required this.latestUtc,
    required this.latestLibya,
    required this.pointCount,
    required this.sparkline,
    this.change24hPercent,
    this.change7dPercent,
    this.latestSource = 'lydollar',
  });

  final String assetKey;
  final String labelAr;
  final String labelEn;
  final LydollarCategory category;
  final String unit;
  final double latestPrice;
  final double? previousPrice;
  final DateTime latestUtc;
  final String latestLibya;
  final int pointCount;
  final List<double> sparkline;
  final double? change24hPercent;
  final double? change7dPercent;
  final String latestSource;

  String labelFor({required bool isArabic}) => isArabic ? labelAr : labelEn;

  double? get deltaPrev =>
      previousPrice != null ? latestPrice - previousPrice! : null;

  double? get deltaPrevPercent =>
      (previousPrice != null && previousPrice! > 0)
          ? ((latestPrice - previousPrice!) / previousPrice!) * 100.0
          : null;
}

class LydollarNewsItem {
  const LydollarNewsItem({
    required this.msgId,
    required this.timestampUtc,
    required this.timestampLibya,
    required this.title,
    required this.body,
    this.articleUrl,
  });

  final int msgId;
  final DateTime timestampUtc;
  final String timestampLibya;
  final String title;
  final String body;
  final String? articleUrl;

  Map<String, Object?> toMap() => {
        'msg_id': msgId,
        'timestamp_utc': timestampUtc.toIso8601String(),
        'timestamp_libya': timestampLibya,
        'title': title,
        'body': body,
        'article_url': articleUrl,
      };

  Map<String, dynamic> toJson() => toMap();

  factory LydollarNewsItem.fromMap(Map<String, Object?> map) {
    final rawUtc = (map['timestamp_utc'] as String?) ??
        DateTime.now().toUtc().toIso8601String();
    final parsedUtc =
        DateTime.tryParse(rawUtc)?.toUtc() ?? DateTime.now().toUtc();
    return LydollarNewsItem(
      msgId: (map['msg_id'] as num?)?.toInt() ?? 0,
      timestampUtc: parsedUtc,
      timestampLibya: (map['timestamp_libya'] as String?) ??
          PriceSnapshot.formatLibyaTime(parsedUtc),
      title: (map['title'] as String?) ?? '',
      body: (map['body'] as String?) ?? '',
      articleUrl: map['article_url'] as String?,
    );
  }
}

class LydollarCanonicalOrder {
  static const List<String> keys = [
    'usd_cash',
    'usd_check',
    'check_premium',
    'usd_cash_tripoli',
    'usd_cash_benghazi',
    'usd_cash_zliten',
    'usd_check_bcd',
    'usd_check_jumhouria',
    'usd_check_wahda',
    'usd_turkey',
    'cbl_sell',
    'cbl_buy',
    'eur',
    'gbp',
    'sar',
    'tnd',
    'egp',
    'try_lira',
    'gold_18_scrap',
    'gold_21_scrap',
    'gold_24_scrap',
    'gold_18_used',
    'gold_18_new',
    'silver_turkish',
    'gold_oz_usd',
    'silver_oz_usd',
  ];

  static int rankOf(String key) {
    final idx = keys.indexOf(key);
    return idx >= 0 ? idx : 1000;
  }
}
