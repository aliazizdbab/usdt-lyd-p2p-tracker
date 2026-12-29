import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/models/app_settings.dart';
import 'package:usdt_lyd_tracker/models/lydollar_models.dart';
import 'package:usdt_lyd_tracker/models/pinned_custom_chart.dart';
import 'package:usdt_lyd_tracker/models/price_series_key.dart';
import 'package:usdt_lyd_tracker/models/price_snapshot.dart';

void main() {
  group('PriceSeriesKey & Source Classification', () {
    test('parses P2P, composite asset@source, and legacy combined keys accurately', () {
      final p2p = PriceSeriesKey.parse('p2p_buy');
      expect(p2p.isP2p, isTrue);
      expect(p2p.assetKey, 'p2p_buy');
      expect(p2p.source, PriceSeriesKey.binanceP2pSource);

      final d2d = PriceSeriesKey.parse('usd_cash@dollar2day');
      expect(d2d.isP2p, isFalse);
      expect(d2d.assetKey, 'usd_cash');
      expect(d2d.source, 'dollar2day');

      final legacy = PriceSeriesKey.parse('usd_check');
      expect(legacy.isP2p, isFalse);
      expect(legacy.assetKey, 'usd_check');
      expect(legacy.source, isNull);

      expect(PriceSeriesKey.compose('usd_cash', 'almashhad'), 'usd_cash@almashhad');
      expect(PriceSeriesKey.compose('usd_cash', null), 'usd_cash');
      expect(PriceSeriesKey.compose('p2p_sell', 'binance_p2p'), 'p2p_sell');
    });

    test('resolves exact source-specific label and live price', () {
      final now = DateTime.utc(2026, 12, 30, 0, 0);
      final bySource = [
        LydollarAssetSummary(
          assetKey: 'usd_cash',
          labelAr: 'الدولار كاش',
          labelEn: 'USD Cash',
          category: LydollarCategory.currency,
          unit: 'LYD',
          latestPrice: 11.24,
          previousPrice: 11.20,
          latestUtc: now,
          latestLibya: '2026-12-30 02:00:00',
          pointCount: 5,
          sparkline: const [11.20, 11.24],
          latestSource: 'dollar2day',
        ),
        LydollarAssetSummary(
          assetKey: 'usd_cash',
          labelAr: 'الدولار كاش',
          labelEn: 'USD Cash',
          category: LydollarCategory.currency,
          unit: 'LYD',
          latestPrice: 11.32,
          previousPrice: 11.30,
          latestUtc: now,
          latestLibya: '2026-12-30 02:00:00',
          pointCount: 10,
          sparkline: const [11.30, 11.32],
          latestSource: 'lydollar',
        ),
      ];
      final snap = PriceSnapshot(
        timestampUtc: now,
        timestampLibya: '2026-12-30 02:00:00',
        buyBestPrice: 11.67,
        buyAvgPrice: 11.68,
        sellBestPrice: 11.62,
        sellAvgPrice: 11.61,
        spread: 0.05,
        spreadPercent: 0.43,
      );

      expect(
        PriceSeriesKey.livePriceForKey(
          'usd_cash@dollar2day',
          latestP2p: snap,
          bySourceSummaries: bySource,
        ),
        closeTo(11.24, 1e-6),
      );
      expect(
        PriceSeriesKey.livePriceForKey(
          'usd_cash@lydollar',
          latestP2p: snap,
          bySourceSummaries: bySource,
        ),
        closeTo(11.32, 1e-6),
      );
      expect(
        PriceSeriesKey.livePriceForKey(
          'p2p_buy',
          latestP2p: snap,
          bySourceSummaries: bySource,
        ),
        closeTo(11.67, 1e-6),
      );
      expect(
        PriceSeriesKey.labelForKey(
          'usd_cash@dollar2day',
          bySource,
          isArabic: true,
        ),
        'الدولار كاش (Dollar2Day)',
      );
    });
  });

  group('PinnedCustomChart Serialization', () {
    test('roundtrips SQLite map and JSON backup cleanly', () {
      final chart = PinnedCustomChart(
        id: 4,
        title: 'مقارنة الدولار كاش بين المصادر',
        seriesKeys: const [
          'usd_cash@lydollar',
          'usd_cash@almashhad',
          'usd_cash@dollar2day',
          'p2p_buy',
        ],
        timeframe: TimeframeFilter.d30,
        percentMode: true,
        overlapOnly: false,
        isPinned: true,
        sortOrder: 2,
        createdUtc: DateTime.utc(2026, 12, 30, 1, 0),
      );

      expect(chart.drawingChartKey, 'pinned_chart_4');

      final fromDb = PinnedCustomChart.fromMap(chart.toMap());
      expect(fromDb.id, 4);
      expect(fromDb.title, chart.title);
      expect(fromDb.seriesKeys, chart.seriesKeys);
      expect(fromDb.timeframe, TimeframeFilter.d30);
      expect(fromDb.percentMode, isTrue);
      expect(fromDb.overlapOnly, isFalse);
      expect(fromDb.isPinned, isTrue);
      expect(fromDb.sortOrder, 2);

      final fromJson = PinnedCustomChart.fromMap(chart.toJson());
      expect(fromJson.seriesKeys, chart.seriesKeys);
      expect(fromJson.percentMode, isTrue);
      expect(fromJson.isPinned, isTrue);
    });
  });
}
