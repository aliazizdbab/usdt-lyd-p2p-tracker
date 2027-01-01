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
  static const String almashhadCategoryUrl =
      'https://almashhadlibya.com/category/economic-news/currency-prices/';
  static const String dollar2dayUrl = 'https://dollar2day.com/';
  static DateTime? _lastSecondarySyncUtc;

  static const Map<String, String> _headers = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'ar,en;q=0.9',
  };

  final http.Client _client;

  /// Syncs cloud archive `history-data/lydollar.json` (if present), scrapes
  /// latest [pages] pages from `@lydollar`, and fetches secondary sources
  /// (`almashhadlibya.com` + `dollar2day.com`) with outlier cross-check and
  /// derived `check_premium`.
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
          .timeout(const Duration(seconds: 30));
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

    // 3. Secondary web sources (Almashhad + Dollar2Day).
    final sec = await _fetchSecondarySources();
    allRates.addAll(sec.rates);
    allNews.addAll(sec.news);
    _lastSecondarySyncUtc = DateTime.now().toUtc();

    final validated = _filterSecondaryOutliers(allRates);
    await db.upsertLydollarRates(validated);
    await db.upsertLydollarNews(allNews);
    await _upsertDerivedCheckPremium(db);

    return LydollarSyncSummary(
      ratesSaved: validated.length,
      newsSaved: allNews.length,
      oldestMsgId: oldestId ?? await db.getOldestLydollarMsgId(),
    );
  }

  /// Fast single-page sync fetching only the latest 20 posts from @lydollar.
  /// Secondary sources are throttled to once every 5 minutes during 30s polling.
  Future<LydollarSyncSummary> syncLatestPageOnly() async {
    final db = DatabaseService.instance;
    final parsed = await _scrapePages(pages: 1);
    final allRates = <LydollarRatePoint>[...parsed.rates];
    final allNews = <LydollarNewsItem>[...parsed.news];

    final now = DateTime.now().toUtc();
    final shouldFetchSecondary = _lastSecondarySyncUtc == null ||
        now.difference(_lastSecondarySyncUtc!) >= const Duration(minutes: 3);
    if (shouldFetchSecondary) {
      _lastSecondarySyncUtc = now;
      final sec = await _fetchSecondarySources();
      allRates.addAll(sec.rates);
      allNews.addAll(sec.news);
    }

    final validated = _filterSecondaryOutliers(allRates);
    await db.upsertLydollarRates(validated);
    await db.upsertLydollarNews(allNews);
    await _upsertDerivedCheckPremium(db);

    return LydollarSyncSummary(
      ratesSaved: validated.length,
      newsSaved: allNews.length,
      oldestMsgId: parsed.oldestMsgId,
    );
  }

  Future<LydollarParseResult> _fetchSecondarySources() async {
    final rates = <LydollarRatePoint>[];
    final news = <LydollarNewsItem>[];
    final results = await Future.wait([
      fetchAlmashhadRecent(),
      fetchDollar2DayRates(),
    ]);
    rates.addAll(results[0].rates);
    news.addAll(results[0].news);
    rates.addAll(results[1].rates);
    return LydollarParseResult(rates: rates, news: news);
  }

  /// Rejects secondary-source `usd_cash` / `usd_check` readings outside 4..30
  /// or deviating > 15% from a recent `@lydollar` baseline within 48h.
  List<LydollarRatePoint> _filterSecondaryOutliers(List<LydollarRatePoint> points) {
    final now = DateTime.now().toUtc();
    final baselines = <String, LydollarRatePoint>{};
    for (final p in points) {
      if (p.source != 'lydollar') continue;
      if (p.assetKey != 'usd_cash' && p.assetKey != 'usd_check') continue;
      if (now.difference(p.timestampUtc).inHours > 48) continue;
      final prev = baselines[p.assetKey];
      if (prev == null || p.timestampUtc.isAfter(prev.timestampUtc)) {
        baselines[p.assetKey] = p;
      }
    }

    return points.where((p) {
      if (p.source == 'lydollar' ||
          p.source == 'derived' ||
          p.source == 'notif_live') {
        return true;
      }
      if (p.assetKey == 'usd_cash' || p.assetKey == 'usd_check') {
        if (p.price < 3.0 || p.price > 30.0) return false;
        final base = baselines[p.assetKey];
        if (base != null && base.price > 0) {
          final deltaHours =
              p.timestampUtc.difference(base.timestampUtc).abs().inHours;
          if (deltaHours <= 48) {
            final dev = (p.price - base.price).abs() / base.price;
            if (dev > 0.15) return false;
          }
        }
      }
      return true;
    }).toList();
  }

  Future<void> _upsertDerivedCheckPremium(DatabaseService db) async {
    try {
      final summaries = await db.getAllLydollarAssetSummaries();
      LydollarAssetSummary? cash;
      LydollarAssetSummary? check;
      for (final s in summaries) {
        if (s.assetKey == 'usd_cash') cash = s;
        if (s.assetKey == 'usd_check') check = s;
      }
      if (cash == null || check == null) return;
      if (cash.latestPrice <= 0 || check.latestPrice <= 0) return;

      final latestTs = cash.latestUtc.isAfter(check.latestUtc)
          ? cash.latestUtc
          : check.latestUtc;
      final premium =
          double.parse((check.latestPrice - cash.latestPrice).toStringAsFixed(3));
      final bucketId = 700000000 + (latestTs.millisecondsSinceEpoch ~/ 300000);
      await db.upsertLydollarRates([
        LydollarRatePoint(
          msgId: bucketId,
          assetKey: 'check_premium',
          labelAr: 'علاوة الصكوك (الصك − الكاش)',
          labelEn: 'Check Premium (Check - Cash)',
          category: LydollarCategory.currency,
          unit: 'LYD',
          price: premium,
          timestampUtc: latestTs,
          timestampLibya: PriceSnapshot.formatLibyaTime(latestTs),
          source: 'derived',
        ),
      ]);
    } catch (_) {}
  }

  /// Fetches the top 2 currency articles from `almashhadlibya.com`.
  Future<LydollarParseResult> fetchAlmashhadRecent() async {
    final rates = <LydollarRatePoint>[];
    final news = <LydollarNewsItem>[];
    try {
      final resp = await _client
          .get(Uri.parse(almashhadCategoryUrl), headers: _headers)
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) {
        return const LydollarParseResult(rates: [], news: []);
      }

      final idMatches = RegExp(
        r'https://almashhadlibya\.com/economic-news/currency-prices/(\d+)',
      ).allMatches(resp.body);
      final ids = <int>[];
      for (final m in idMatches) {
        final id = int.tryParse(m.group(1) ?? '');
        if (id != null && !ids.contains(id)) {
          ids.add(id);
          if (ids.length >= 2) break;
        }
      }

      final nowUtc = DateTime.now().toUtc();
      for (final id in ids) {
        try {
          final url = 'https://almashhadlibya.com/economic-news/currency-prices/$id';
          final artResp = await _client
              .get(Uri.parse(url), headers: _headers)
              .timeout(const Duration(seconds: 10));
          if (artResp.statusCode != 200) continue;
          final parsed = parseAlmashhadArticleHtml(artResp.body, id, nowUtc);
          rates.addAll(parsed.rates);
          news.addAll(parsed.news);
        } catch (_) {}
      }
    } catch (_) {}
    return LydollarParseResult(rates: rates, news: news);
  }

  /// Fetches parallel & official rates from `https://dollar2day.com/`.
  Future<LydollarParseResult> fetchDollar2DayRates() async {
    try {
      final resp = await _client
          .get(Uri.parse(dollar2dayUrl), headers: _headers)
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) {
        return const LydollarParseResult(rates: [], news: []);
      }
      final rates = parseDollar2DayHtml(resp.body, DateTime.now().toUtc());
      return LydollarParseResult(rates: rates, news: const []);
    } catch (_) {
      return const LydollarParseResult(rates: [], news: []);
    }
  }

  /// Pure static parser for an Almashhad currency article HTML page.
  static LydollarParseResult parseAlmashhadArticleHtml(
    String html,
    int articleId,
    DateTime fallbackUtc,
  ) {
    final msgId = 900000000 + articleId;
    final dtMatch = RegExp(
      r'article:published_time"\s+content="([^"]+)"|datePublished"\s*:\s*"([^"]+)"',
    ).firstMatch(html);
    final rawDt = dtMatch?.group(1) ?? dtMatch?.group(2);
    final tsUtc = (rawDt != null ? DateTime.tryParse(rawDt)?.toUtc() : null) ??
        fallbackUtc.toUtc();
    final tsLibya = PriceSnapshot.formatLibyaTime(tsUtc);

    final titleMatch = RegExp(r'<h1[^>]*>(.*?)</h1>', dotAll: true).firstMatch(html);
    final title = titleMatch != null ? _stripHtml(titleMatch.group(1) ?? '') : '';

    final paragraphs = RegExp(r'<p[^>]*>(.*?)</p>', dotAll: true)
        .allMatches(html)
        .map((m) => _normalizeDigits(_stripHtml(m.group(1) ?? '')))
        .where((p) => p.isNotEmpty)
        .toList();

    final fullText = paragraphs.join('\n');
    final rates = <LydollarRatePoint>[];
    final seen = <String>{};

    void addRate(
      String key,
      String labelAr,
      String labelEn,
      LydollarCategory category,
      String unit,
      double price,
      double minV,
      double maxV,
    ) {
      if (seen.contains(key)) return;
      if (price < minV || price > maxV) return;
      seen.add(key);
      rates.add(
        LydollarRatePoint(
          msgId: msgId,
          assetKey: key,
          labelAr: labelAr,
          labelEn: labelEn,
          category: category,
          unit: unit,
          price: double.parse(price.toStringAsFixed(4)),
          timestampUtc: tsUtc,
          timestampLibya: tsLibya,
          source: 'almashhad',
        ),
      );
    }

    double? extractAfter(String text, String pattern) {
      final m = RegExp(pattern).firstMatch(text);
      if (m == null) return null;
      return double.tryParse((m.group(1) ?? '').replaceAll(',', ''));
    }

    // Cash general
    final cashGen = extractAfter(
      fullText,
      r'(\d+(?:\.\d+)?)\s*دينار\w*\s*(?:للدولار\s*)?نقد',
    );
    if (cashGen != null) {
      addRate(
        'usd_cash',
        'الدولار كاش (الموازي)',
        'USD Cash (Parallel)',
        LydollarCategory.currency,
        'LYD',
        cashGen,
        4.0,
        30.0,
      );
    }

    // Check general
    final checkGen = extractAfter(
      fullText,
      r'(\d+(?:\.\d+)?)\s*دينار\w*\s*(?:عبر\s*(?:التعاملات\s*)?)?بالصكوك',
    );
    if (checkGen != null) {
      addRate(
        'usd_check',
        'الدولار صك',
        'USD Check',
        LydollarCategory.currency,
        'LYD',
        checkGen,
        4.0,
        30.0,
      );
    }

    // City cash rates
    final tripoli = extractAfter(fullText, r'طرابلس[^.\d]{0,30}(\d{1,2}\.\d{1,3})');
    if (tripoli != null) {
      addRate(
        'usd_cash_tripoli',
        'الدولار كاش — طرابلس',
        'USD Cash — Tripoli',
        LydollarCategory.currency,
        'LYD',
        tripoli,
        4.0,
        30.0,
      );
    }
    final benghazi = extractAfter(fullText, r'بنغازي[^.\d]{0,30}(\d{1,2}\.\d{1,3})');
    if (benghazi != null) {
      addRate(
        'usd_cash_benghazi',
        'الدولار كاش — بنغازي',
        'USD Cash — Benghazi',
        LydollarCategory.currency,
        'LYD',
        benghazi,
        4.0,
        30.0,
      );
    }
    final zliten = extractAfter(fullText, r'زليتن[^.\d]{0,30}(\d{1,2}\.\d{1,3})');
    if (zliten != null) {
      addRate(
        'usd_cash_zliten',
        'الدولار كاش — زليتن',
        'USD Cash — Zliten',
        LydollarCategory.currency,
        'LYD',
        zliten,
        4.0,
        30.0,
      );
    }

    // Bank check rates
    final bcd = extractAfter(
      fullText,
      r'التجارة\s+والتنمية\s*[:\-]?\s*(\d{1,2}\.\d{1,3})',
    );
    if (bcd != null) {
      addRate(
        'usd_check_bcd',
        'صك التجارة والتنمية',
        'Check — BCD Bank',
        LydollarCategory.currency,
        'LYD',
        bcd,
        4.0,
        30.0,
      );
    }
    final jumhouria = extractAfter(
      fullText,
      r'الجمهورية\s*[:\-]?\s*(\d{1,2}\.\d{1,3})',
    );
    if (jumhouria != null) {
      addRate(
        'usd_check_jumhouria',
        'صك مصرف الجمهورية',
        'Check — Jumhouria Bank',
        LydollarCategory.currency,
        'LYD',
        jumhouria,
        4.0,
        30.0,
      );
    }
    final wahda = extractAfter(
      fullText,
      r'الوحدة\s*[:\-]?\s*(\d{1,2}\.\d{1,3})',
    );
    if (wahda != null) {
      addRate(
        'usd_check_wahda',
        'صك مصرف الوحدة',
        'Check — Wahda Bank',
        LydollarCategory.currency,
        'LYD',
        wahda,
        4.0,
        30.0,
      );
    }

    // If general usd_cash / usd_check weren't explicitly stated, use city/bank mean
    if (!seen.contains('usd_cash') && tripoli != null) {
      addRate(
        'usd_cash',
        'الدولار كاش (الموازي)',
        'USD Cash (Parallel)',
        LydollarCategory.currency,
        'LYD',
        tripoli,
        4.0,
        30.0,
      );
    }
    if (!seen.contains('usd_check')) {
      final bankVals = [bcd, jumhouria, wahda].whereType<double>().toList();
      if (bankVals.isNotEmpty) {
        final avgCheck = bankVals.reduce((a, b) => a + b) / bankVals.length;
        addRate(
          'usd_check',
          'الدولار صك',
          'USD Check',
          LydollarCategory.currency,
          'LYD',
          avgCheck,
          4.0,
          30.0,
        );
      }
    }

    final newsList = <LydollarNewsItem>[];
    if (title.isNotEmpty) {
      final summary = paragraphs
          .firstWhere(
            (p) => p.length > 40 && !p.contains('امساكية') && !p.contains('adsbygoogle'),
            orElse: () => '',
          );
      newsList.add(
        LydollarNewsItem(
          msgId: msgId,
          timestampUtc: tsUtc,
          timestampLibya: tsLibya,
          title: title.length > 140 ? '${title.substring(0, 140)}…' : title,
          body: summary.length > 320 ? '${summary.substring(0, 320)}…' : summary,
          articleUrl:
              'https://almashhadlibya.com/economic-news/currency-prices/$articleId',
        ),
      );
    }

    return LydollarParseResult(rates: rates, news: newsList);
  }

  /// Pure static parser for `https://dollar2day.com/` HTML tables.
  static List<LydollarRatePoint> parseDollar2DayHtml(
    String html,
    DateTime nowUtc,
  ) {
    final tsUtc = nowUtc.toUtc();
    final tsLibya = PriceSnapshot.formatLibyaTime(tsUtc);
    final msgId = 800000000 + (tsUtc.millisecondsSinceEpoch ~/ 60000);
    final out = <LydollarRatePoint>[];
    final seen = <String>{};

    final tables = RegExp(r'<table[^>]*>(.*?)</table>', dotAll: true)
        .allMatches(html)
        .map((m) => m.group(1) ?? '')
        .toList();
    if (tables.isEmpty) return out;

    // Prefer the wider comparison table (>= 4 columns) if present.
    final targetTable = tables.length >= 2 ? tables[1] : tables.first;
    final rows = RegExp(r'<tr[^>]*>(.*?)</tr>', dotAll: true).allMatches(targetTable);

    final numRe = RegExp(r'(\d+(?:\.\d+)?)');
    for (final r in rows) {
      final cells = RegExp(r'<t[dh][^>]*>(.*?)</t[dh]>', dotAll: true)
          .allMatches(r.group(1) ?? '')
          .map((c) => _normalizeDigits(_stripHtml(c.group(1) ?? '')))
          .toList();
      if (cells.length < 2) continue;
      final name = cells[0];
      final parMatch = numRe.firstMatch(cells[1]);
      if (parMatch == null) continue;
      final parPrice = double.tryParse(parMatch.group(1)!);
      if (parPrice == null || parPrice <= 0) continue;

      void add(String key, String ar, String en, LydollarCategory cat, double v, double minV, double maxV) {
        if (seen.contains(key) || v < minV || v > maxV) return;
        seen.add(key);
        out.add(
          LydollarRatePoint(
            msgId: msgId,
            assetKey: key,
            labelAr: ar,
            labelEn: en,
            category: cat,
            unit: 'LYD',
            price: v,
            timestampUtc: tsUtc,
            timestampLibya: tsLibya,
            source: 'dollar2day',
          ),
        );
      }

      if (name.contains('الدولار')) {
        add('usd_cash', 'الدولار كاش (الموازي)', 'USD Cash (Parallel)', LydollarCategory.currency, parPrice, 4.0, 30.0);
        if (cells.length >= 3) {
          final offMatch = numRe.firstMatch(cells[2]);
          final offPrice = offMatch != null ? double.tryParse(offMatch.group(1)!) : null;
          if (offPrice != null) {
            add('cbl_sell', 'الرسمي المركزي (بيع)', 'CBL Official (Sell)', LydollarCategory.official, offPrice, 3.0, 15.0);
          }
        }
      } else if (name.contains('اليورو')) {
        add('eur', 'اليورو', 'Euro (EUR)', LydollarCategory.currency, parPrice, 4.0, 35.0);
      } else if (name.contains('الإسترليني') || name.contains('الاسترليني')) {
        add('gbp', 'الجنيه الإسترليني', 'British Pound (GBP)', LydollarCategory.currency, parPrice, 5.0, 40.0);
      } else if (name.contains('التونسي')) {
        add('tnd', 'الدينار التونسي', 'Tunisian Dinar', LydollarCategory.currency, parPrice, 0.5, 15.0);
      } else if (name.contains('السعودي')) {
        add('sar', 'الريال السعودي', 'Saudi Riyal (SAR)', LydollarCategory.currency, parPrice, 0.5, 15.0);
      } else if (name.contains('الليرة') || name.contains('التركية')) {
        add('try_lira', 'الليرة التركية', 'Turkish Lira', LydollarCategory.currency, parPrice, 0.01, 10.0);
      }
    }

    return out;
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

    // Official Central Bank rates (relaxed to >= 1.0 for 2020 pre-devaluation)
    if (isOfficialPost && (label.contains('سعر البيع') || l == 'البيع')) {
      if (price >= 1.0 && price <= 15.0) {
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
      if (price >= 1.0 && price <= 15.0) {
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
      if (price >= 3.0 && price <= 30.0) {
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
      if (price >= 3.0 && price <= 30.0) {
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
      if (price >= 3.0 && price <= 35.0) {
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
      if (price >= 4.0 && price <= 40.0) {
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
      if (price >= 3.0 && price <= 30.0 && !label.contains('رسمي') && !label.contains('مصرف')) {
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
