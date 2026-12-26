import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/lydollar_models.dart';
import '../models/price_snapshot.dart';
import 'database_service.dart';

class LydollarParseResult {
  const LydollarParseResult({
    required this.rates,
    required this.news,
    this.oldestMsgId,
  });

  final List<LydollarRatePoint> rates;
  final List<LydollarNewsItem> news;
  final int? oldestMsgId;
}

class LydollarSyncSummary {
  const LydollarSyncSummary({
    required this.ratesSaved,
    required this.newsSaved,
    this.oldestMsgId,
  });

  final int ratesSaved;
  final int newsSaved;
  final int? oldestMsgId;
}

class LydollarService {
  LydollarService({http.Client? client}) : _client = client ?? http.Client();

  static const String channelUrl = 'https://t.me/s/lydollar';
  static const Map<String, String> _headers = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'ar,en;q=0.9',
  };

  final http.Client _client;

  /// Syncs cloud archive `history-data/lydollar.json` (if present) AND scrapes
  /// latest [pages] pages directly from `https://t.me/s/lydollar`.
  Future<LydollarSyncSummary> syncRecent({
    required String githubRepo,
    int pages = 5,
  }) async {
    final db = DatabaseService.instance;
    final allRates = <LydollarRatePoint>[];
    final allNews = <LydollarNewsItem>[];
    int? oldestId;

    // 1. Pull cloud archive first (fast backfill when app is freshly installed).
    try {
      final cacheBust = DateTime.now().millisecondsSinceEpoch;
      final cloudUri = Uri.parse(
        'https://raw.githubusercontent.com/$githubRepo/history-data/lydollar.json?t=$cacheBust',
      );
      final resp = await _client
          .get(cloudUri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic>) {
          if (decoded['rates'] is List) {
            for (final r in decoded['rates'] as List<dynamic>) {
              if (r is Map<String, dynamic>) {
                allRates.add(LydollarRatePoint.fromMap(r));
              }
            }
          }
          if (decoded['news'] is List) {
            for (final n in decoded['news'] as List<dynamic>) {
              if (n is Map<String, dynamic>) {
                allNews.add(LydollarNewsItem.fromMap(n));
              }
            }
          }
        }
      }
    } catch (_) {}

    // 2. Scrape latest pages directly from public Telegram channel preview.
    try {
      final live = await _scrapePages(pages: pages);
      allRates.addAll(live.rates);
      allNews.addAll(live.news);
      oldestId = live.oldestMsgId;
    } catch (_) {}

    await db.upsertLydollarRates(allRates);
    await db.upsertLydollarNews(allNews);

    return LydollarSyncSummary(
      ratesSaved: allRates.length,
      newsSaved: allNews.length,
      oldestMsgId: oldestId ?? await db.getOldestLydollarMsgId(),
    );
  }

  /// Fast single-page sync fetching only the latest 20 posts from @lydollar.
  /// Used for near-real-time 30s foreground polling, tab switches, and background ticks.
  Future<LydollarSyncSummary> syncLatestPageOnly() async {
    final parsed = await _scrapePages(pages: 1);
    final db = DatabaseService.instance;
    await db.upsertLydollarRates(parsed.rates);
    await db.upsertLydollarNews(parsed.news);

    return LydollarSyncSummary(
      ratesSaved: parsed.rates.length,
      newsSaved: parsed.news.length,
      oldestMsgId: parsed.oldestMsgId,
    );
  }

  /// Paginates backwards from [beforeMsgId] to load older history into SQLite.
  Future<LydollarSyncSummary> loadOlderHistory({
    required int beforeMsgId,
    int pages = 5,
  }) async {
    final parsed = await _scrapePages(pages: pages, startBeforeId: beforeMsgId);
    final db = DatabaseService.instance;
    await db.upsertLydollarRates(parsed.rates);
    await db.upsertLydollarNews(parsed.news);

    return LydollarSyncSummary(
      ratesSaved: parsed.rates.length,
      newsSaved: parsed.news.length,
      oldestMsgId: parsed.oldestMsgId ?? beforeMsgId,
    );
  }

  Future<LydollarParseResult> _scrapePages({
    required int pages,
    int? startBeforeId,
  }) async {
    final allRates = <LydollarRatePoint>[];
    final allNews = <LydollarNewsItem>[];
    int? nextBefore = startBeforeId;
    int? lowestSeen;

    for (var i = 0; i < pages; i++) {
      final url = nextBefore != null ? '$channelUrl?before=$nextBefore' : channelUrl;
      final resp = await _client
          .get(Uri.parse(url), headers: _headers)
          .timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) break;

      final parsed = parseTelegramHtml(resp.body);
      allRates.addAll(parsed.rates);
      allNews.addAll(parsed.news);

      final pageOldest = parsed.oldestMsgId;
      if (pageOldest == null) break;
      if (lowestSeen != null && pageOldest >= lowestSeen) break;
      lowestSeen = pageOldest;
      nextBefore = pageOldest;
    }

    return LydollarParseResult(
      rates: allRates,
      news: allNews,
      oldestMsgId: lowestSeen,
    );
  }

  /// Pure HTML parser for `https://t.me/s/lydollar`.
  static LydollarParseResult parseTelegramHtml(String html) {
    final rates = <LydollarRatePoint>[];
    final news = <LydollarNewsItem>[];
    int? oldestMsgId;

    final parts = html.split('data-post="lydollar/');
    if (parts.length <= 1) {
      return const LydollarParseResult(rates: [], news: []);
    }

    final dtRegex = RegExp(r'datetime="([^"]+)"');
    final txtRegex = RegExp(
      r'<div class="tgme_widget_message_text[^"]*"[^>]*>(.*?)</div>',
      dotAll: true,
    );

    for (var i = 1; i < parts.length; i++) {
      final block = parts[i];
      final quoteIdx = block.indexOf('"');
      if (quoteIdx <= 0) continue;
      final msgId = int.tryParse(block.substring(0, quoteIdx));
      if (msgId == null) continue;
      if (oldestMsgId == null || msgId < oldestMsgId) {
        oldestMsgId = msgId;
      }

      final dtMatch = dtRegex.firstMatch(block);
      final rawDt = dtMatch?.group(1);
      final tsUtc = (rawDt != null ? DateTime.tryParse(rawDt)?.toUtc() : null) ??
          DateTime.now().toUtc();
      final tsLibya = PriceSnapshot.formatLibyaTime(tsUtc);

      final txtMatch = txtRegex.firstMatch(block);
      if (txtMatch == null) continue;

      final cleanText = _stripHtml(txtMatch.group(1) ?? '');
      if (cleanText.isEmpty) continue;

      final extractedRates = _extractRatesFromPost(
        msgId: msgId,
        text: cleanText,
        tsUtc: tsUtc,
        tsLibya: tsLibya,
      );
      rates.addAll(extractedRates);

      // Extract economic news/analysis posts (not rate-only posts or prayers)
      if (extractedRates.isEmpty) {
        final newsItem = _extractNewsItem(
          msgId: msgId,
          text: cleanText,
          tsUtc: tsUtc,
          tsLibya: tsLibya,
        );
        if (newsItem != null) {
          news.add(newsItem);
        }
      }
    }

    return LydollarParseResult(
      rates: rates,
      news: news,
      oldestMsgId: oldestMsgId,
    );
  }

  static List<LydollarRatePoint> _extractRatesFromPost({
    required int msgId,
    required String text,
    required DateTime tsUtc,
    required String tsLibya,
  }) {
    final out = <LydollarRatePoint>[];
    final seenKeys = <String>{};
    final isOfficialPost = text.contains('المصرف المركزي') ||
        text.contains('السعر الرسمي') ||
        text.contains('المركزي') ||
        (text.contains('سعر البيع:') && text.contains('سعر الشراء:'));

    final lines = text.split('\n');
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty ||
          line.contains('http') ||
          line.contains('@lydollar') ||
          line.startsWith('⏰')) {
        continue;
      }

      // Skip standalone time lines like "16:55"
      final normLine = _normalizeDigits(line);
      if (RegExp(r'^[^\d]*\d{1,2}:\d{2}\s*$').hasMatch(normLine)) continue;

      final sepMatch = RegExp(r'[=:]').firstMatch(normLine);
      if (sepMatch == null) continue;

      final rawLabel = normLine.substring(0, sepMatch.start).trim();
      final rawValPart = normLine.substring(sepMatch.end).trim();

      // Match first decimal/integer price (ignoring karat numbers in the label)
      final numMatch =
          RegExp(r'(\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d+(?:\.\d+)?)')
              .firstMatch(rawValPart);
      if (numMatch == null) continue;
      final price = double.tryParse(numMatch.group(1)!.replaceAll(',', ''));
      if (price == null || price <= 0) continue;

      final classified = _classifyLine(
        label: rawLabel,
        valPart: rawValPart,
        price: price,
        isOfficialPost: isOfficialPost,
      );
      if (classified == null) continue;
      if (seenKeys.contains(classified.key)) continue;
      seenKeys.add(classified.key);

      out.add(
        LydollarRatePoint(
          msgId: msgId,
          assetKey: classified.key,
          labelAr: classified.labelAr,
          labelEn: classified.labelEn,
          category: classified.category,
          unit: classified.unit,
          price: price,
          timestampUtc: tsUtc,
          timestampLibya: tsLibya,
        ),
      );
    }

    return out;
  }

  static _AssetMeta? _classifyLine({
    required String label,
    required String valPart,
    required double price,
    required bool isOfficialPost,
  }) {
    final l = label.replaceAll(' ', '');

    // Official Central Bank rates
    if (isOfficialPost && (label.contains('سعر البيع') || l == 'البيع')) {
      if (price >= 3.0 && price <= 15.0) {
        return const _AssetMeta(
          'cbl_sell',
          'الرسمي المركزي (بيع)',
          'CBL Official (Sell)',
          LydollarCategory.official,
          'LYD',
        );
      }
    }
    if (isOfficialPost && (label.contains('سعر الشراء') || l == 'الشراء')) {
      if (price >= 3.0 && price <= 15.0) {
        return const _AssetMeta(
          'cbl_buy',
          'الرسمي المركزي (شراء)',
          'CBL Official (Buy)',
          LydollarCategory.official,
          'LYD',
        );
      }
    }

    // Global metals in USD
    if (label.contains('أونصة') || label.contains('اونصة')) {
      if (label.contains('ذهب') || label.contains('الذهب')) {
        if (price >= 500 && price <= 20000) {
          return const _AssetMeta(
            'gold_oz_usd',
            'أونصة الذهب عالمياً',
            'Gold Ounce (Global)',
            LydollarCategory.metals,
            'USD',
          );
        }
      }
      if (label.contains('فضة') || label.contains('الفضة')) {
        if (price >= 5 && price <= 500) {
          return const _AssetMeta(
            'silver_oz_usd',
            'أونصة الفضة عالمياً',
            'Silver Ounce (Global)',
            LydollarCategory.metals,
            'USD',
          );
        }
      }
      return null;
    }

    // Silver
    if (label.contains('فضة') || label.contains('الفضة')) {
      if (price >= 1 && price <= 500) {
        return const _AssetMeta(
          'silver_turkish',
          'فضة نادر تركية',
          'Turkish Silver',
          LydollarCategory.metals,
          'LYD',
        );
      }
      return null;
    }

    // Gold (scrap, used, new)
    if (label.contains('ذهب') || label.contains('الذهب')) {
      if (label.contains('كسر')) {
        if (l.contains('21') && price >= 100 && price <= 6000) {
          return const _AssetMeta(
            'gold_21_scrap',
            'كسر الذهب عيار 21',
            'Gold 21K Scrap',
            LydollarCategory.metals,
            'LYD',
          );
        }
        if (l.contains('24') && price >= 100 && price <= 7000) {
          return const _AssetMeta(
            'gold_24_scrap',
            'كسر الذهب عيار 24',
            'Gold 24K Scrap',
            LydollarCategory.metals,
            'LYD',
          );
        }
        if (price >= 100 && price <= 5000) {
          return const _AssetMeta(
            'gold_18_scrap',
            'كسر الذهب عيار 18',
            'Gold 18K Scrap',
            LydollarCategory.metals,
            'LYD',
          );
        }
      }
      if (label.contains('مستعمل') && price >= 100 && price <= 5000) {
        return const _AssetMeta(
          'gold_18_used',
          'ذهب مستعمل عيار 18',
          'Gold 18K Used',
          LydollarCategory.metals,
          'LYD',
        );
      }
      if (label.contains('جديد') && price >= 100 && price <= 6000) {
        return const _AssetMeta(
          'gold_18_new',
          'ذهب جديد عيار 18',
          'Gold 18K New',
          LydollarCategory.metals,
          'LYD',
        );
      }
      return null;
    }

    // Tunisian Dinar (handles "دينار.ليبي=0.29 دينار.تونسي" AND "التونسي=...")
    if (label.contains('تونسي') || valPart.contains('تونسي')) {
      if (price >= 0.05 && price <= 15.0) {
        final isPerLyd = valPart.contains('تونسي');
        return _AssetMeta(
          'tnd',
          isPerLyd ? 'الدينار الليبي بالتونسي' : 'الدينار التونسي',
          isPerLyd ? 'LYD to TND' : 'Tunisian Dinar',
          LydollarCategory.currency,
          isPerLyd ? 'TND' : 'LYD',
        );
      }
      return null;
    }

    // Egyptian Pound
    if (label.contains('مصري') || valPart.contains('مصري') || label.contains('جنيه')) {
      if (price > 0 && price <= 100) {
        final isPerLyd = valPart.contains('مصري') || valPart.contains('جنيه');
        return _AssetMeta(
          'egp',
          isPerLyd ? 'الدينار الليبي بالمصري' : 'الجنيه المصري',
          isPerLyd ? 'LYD to EGP' : 'Egyptian Pound',
          LydollarCategory.currency,
          isPerLyd ? 'EGP' : 'LYD',
        );
      }
      return null;
    }

    // Turkish Lira
    if (label.contains('ليرة') || valPart.contains('ليرة')) {
      if (price > 0 && price <= 200) {
        final isPerLyd = valPart.contains('ليرة');
        return _AssetMeta(
          'try_lira',
          isPerLyd ? 'الدينار الليبي بالليرة' : 'الليرة التركية',
          isPerLyd ? 'LYD to TRY' : 'Turkish Lira',
          LydollarCategory.currency,
          isPerLyd ? 'TRY' : 'LYD',
        );
      }
      return null;
    }

    // Check / Certified check
    if (label.contains('صك') || label.contains('الصك')) {
      if (price >= 4.0 && price <= 30.0) {
        return const _AssetMeta(
          'usd_check',
          'الدولار صك',
          'USD Check',
          LydollarCategory.currency,
          'LYD',
        );
      }
      return null;
    }

    // Turkey transfer
    if (label.contains('حوالة') || (label.contains('تركيا') && label.contains('دولار'))) {
      if (price >= 4.0 && price <= 30.0) {
        return const _AssetMeta(
          'usd_turkey',
          'حوالة دولار تركيا',
          'USD Turkey Transfer',
          LydollarCategory.currency,
          'LYD',
        );
      }
      return null;
    }

    // Euro
    if (label.contains('يورو') || label.contains('اليورو')) {
      if (price >= 4.0 && price <= 35.0) {
        return const _AssetMeta(
          'eur',
          'اليورو',
          'Euro (EUR)',
          LydollarCategory.currency,
          'LYD',
        );
      }
      return null;
    }

    // GBP
    if (label.contains('باوند') || label.contains('استرليني')) {
      if (price >= 5.0 && price <= 40.0) {
        return const _AssetMeta(
          'gbp',
          'الجنيه الإسترليني',
          'British Pound (GBP)',
          LydollarCategory.currency,
          'LYD',
        );
      }
      return null;
    }

    // USD Cash (parallel market)
    if (label.contains('الدولار') || label.contains('دولار')) {
      if (price >= 4.0 && price <= 30.0 && !label.contains('رسمي') && !label.contains('مصرف')) {
        return const _AssetMeta(
          'usd_cash',
          'الدولار كاش (الموازي)',
          'USD Cash (Parallel)',
          LydollarCategory.currency,
          'LYD',
        );
      }
      return null;
    }

    // Dynamic catch-all: any other "Arabic label = number دينار" line
    if (valPart.contains('دينار') && price > 0 && price <= 100000) {
      final cleanLabel = label
          .replaceAll(RegExp(r'[^\u0600-\u06FFa-zA-Z0-9\s]'), '')
          .trim();
      if (cleanLabel.length >= 2 && cleanLabel.length <= 32) {
        final slug = cleanLabel.replaceAll(RegExp(r'\s+'), '_');
        return _AssetMeta(
          'other_$slug',
          cleanLabel,
          cleanLabel,
          LydollarCategory.other,
          'LYD',
        );
      }
    }

    return null;
  }

  static LydollarNewsItem? _extractNewsItem({
    required int msgId,
    required String text,
    required DateTime tsUtc,
    required String tsLibya,
  }) {
    final urlMatch = RegExp(r'https?://\S+').firstMatch(text);
    final url = urlMatch?.group(0);

    final hasEconKeyword = text.contains('الدولار') ||
        text.contains('الصكوك') ||
        text.contains('المركزي') ||
        text.contains('الذهب') ||
        text.contains('العملات') ||
        text.contains('الموازي') ||
        text.contains('مصرف') ||
        text.contains('اليورو') ||
        text.contains('الفضة');

    if (url == null && !hasEconKeyword) return null;
    // Skip short greetings or prayer-only posts
    if (text.contains('اللَّهُم') || text.contains('اللهم') && url == null) {
      return null;
    }

    final lines = text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && !e.startsWith('http') && !e.contains('@lydollar'))
        .toList();
    if (lines.isEmpty) return null;

    var title = lines.first
        .replaceAll(RegExp(r'^[🚨💸💵🪙💎⚡🟢🔴🔥\s]+'), '')
        .trim();
    if (title.length > 140) {
      title = '${title.substring(0, 140)}…';
    }
    final body = lines
        .skip(1)
        .where((l) => !l.contains('التفاصيل') && !l.contains('تفاصيل'))
        .join('\n')
        .trim();

    return LydollarNewsItem(
      msgId: msgId,
      timestampUtc: tsUtc,
      timestampLibya: tsLibya,
      title: title,
      body: body,
      articleUrl: url,
    );
  }

  static String _stripHtml(String raw) {
    var s = raw
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '');
    s = s
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ');
    return s.trim();
  }

  static String _normalizeDigits(String input) {
    const ar = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    var out = input;
    for (var i = 0; i < 10; i++) {
      out = out.replaceAll(ar[i], '$i');
    }
    return out;
  }

  void dispose() => _client.close();
}

class _AssetMeta {
  const _AssetMeta(
    this.key,
    this.labelAr,
    this.labelEn,
    this.category,
    this.unit,
  );
  final String key;
  final String labelAr;
  final String labelEn;
  final LydollarCategory category;
  final String unit;
}
