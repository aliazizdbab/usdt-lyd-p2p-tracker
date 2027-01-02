import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/models/app_settings.dart';
import 'package:usdt_lyd_tracker/models/chart_drawing.dart';
import 'package:usdt_lyd_tracker/services/chart_series_processor.dart';
import 'package:usdt_lyd_tracker/widgets/pro_tradingview_html.dart';

void main() {
  group('ChartDrawing serialization', () {
    test('round-trips all 8 drawing tools via SQLite map and JSON', () {
      final now = DateTime.utc(2026, 12, 26, 15);
      for (final tool in DrawingTool.values
          .where((t) => t != DrawingTool.none && t != DrawingTool.eraser)) {
        final d = ChartDrawing(
          id: 42,
          chartKey: 'custom_compare',
          tool: tool,
          points: [
            const ChartDrawingPoint(timeSec: 1700000000, price: 11.25),
            if (tool.requiredPoints >= 2)
              const ChartDrawingPoint(timeSec: 1700003600, price: 11.55),
            if (tool.requiredPoints >= 3)
              const ChartDrawingPoint(timeSec: 1700007200, price: 11.35),
          ],
          colorHex: tool.defaultColorHex,
          text: tool == DrawingTool.note ? 'دعم قوي' : '',
          createdUtc: now,
        );

        final fromDb = ChartDrawing.fromMap(d.toMap());
        expect(fromDb.tool, tool);
        expect(fromDb.points.length, tool.requiredPoints);
        expect(fromDb.chartKey, 'custom_compare');
        expect(fromDb.text, d.text);

        final fromJson = ChartDrawing.fromMap(d.toJson());
        expect(fromJson.tool, tool);
        expect(fromJson.points.first.price, 11.25);
      }
    });
  });

  group('ChartSeriesProcessor', () {
    test('cleanSeries sorts, deduplicates, drops invalid, and removes isolated spike', () {
      final cleaned = ChartSeriesProcessor.cleanSeries(const [
        TimedValue(timeSec: 300, value: 11.50),
        TimedValue(timeSec: 100, value: 11.45),
        TimedValue(timeSec: 200, value: 12.60), // isolated spike > 5% while neighbors agree
        TimedValue(timeSec: 300, value: 11.48), // duplicate keeps latest
        TimedValue(timeSec: 400, value: -1.0), // invalid dropped
        TimedValue(timeSec: 500, value: 11.51),
      ]);

      expect(cleaned.map((p) => p.timeSec).toList(), [100, 300, 500]);
      expect(cleaned[1].value, 11.48);
    });

    test('processMultiSeries overlapOnly trims cleanly to common range', () {
      final res = ChartSeriesProcessor.processMultiSeries(
        rawByKey: {
          'usd_cash': const [
            TimedValue(timeSec: 100, value: 11.20),
            TimedValue(timeSec: 200, value: 11.25),
            TimedValue(timeSec: 300, value: 11.30),
            TimedValue(timeSec: 400, value: 11.28),
          ],
          'p2p_buy': const [
            TimedValue(timeSec: 300, value: 11.60),
            TimedValue(timeSec: 400, value: 11.65),
          ],
        },
        overlapOnly: true,
        percentMode: false,
      );

      expect(res['usd_cash']!.solidPoints.map((p) => p.timeSec).toList(), [300, 400]);
      expect(res['p2p_buy']!.solidPoints.map((p) => p.timeSec).toList(), [300, 400]);
      expect(res['p2p_buy']!.dashedSegments, isEmpty);
    });

    test('processMultiSeries full range generates dashed gap-fill extension segments', () {
      final res = ChartSeriesProcessor.processMultiSeries(
        rawByKey: {
          'usd_cash': const [
            TimedValue(timeSec: 100, value: 11.20),
            TimedValue(timeSec: 400, value: 11.28),
          ],
          'p2p_buy': const [
            TimedValue(timeSec: 300, value: 11.60),
            TimedValue(timeSec: 400, value: 11.65),
          ],
        },
        overlapOnly: false,
        percentMode: false,
      );

      final p2p = res['p2p_buy']!;
      expect(p2p.dashedSegments.length, 1);
      expect(p2p.dashedSegments.first.first.timeSec, 100);
      expect(p2p.dashedSegments.first.last.timeSec, 300);
      expect(p2p.dashedSegments.first.first.value, 11.60);
    });

    test('cursorDeltaVsLive computes exact diff and percentage', () {
      final d = ChartSeriesProcessor.cursorDeltaVsLive(11.40, 12.00);
      expect(d.diff, closeTo(-0.60, 0.0001));
      expect(d.pct, closeTo(-5.0, 0.0001));
    });
  });

  group('Wallet avg buy overlay settings & engine', () {
    test('AppSettings.showWalletAvgBuyLine defaults true and round-trips JSON', () {
      const defaults = AppSettings();
      expect(defaults.showWalletAvgBuyLine, isTrue);

      final toggled = defaults.copyWith(showWalletAvgBuyLine: false);
      expect(toggled.showWalletAvgBuyLine, isFalse);

      final json = toggled.toBackupJson();
      expect(json['show_wallet_avg_buy_line'], isFalse);

      final restored = defaults.mergeFromBackupJson(json);
      expect(restored.showWalletAvgBuyLine, isFalse);
    });

    test('buildProTradingViewHtml wires walletAvgBuy price line & autoscale', () {
      final html = buildProTradingViewHtml('');
      expect(html, contains('walletAvgBuy'));
      expect(html, contains('walletAvgAutoscale'));
      expect(html, contains('minBarSpacing: 0.5'));
      expect(html, contains('defaultVisibleBars'));
      expect(html, contains('setVisibleLogicalRange'));
    });

    test('buildOhlcBuckets connects 1-tick buckets via prevClose and aggregates multi-tick buckets', () {
      final ticks = [
        const TimedValue(timeSec: 300, value: 11.10),
        const TimedValue(timeSec: 600, value: 11.25),
        const TimedValue(timeSec: 900, value: 11.18),
        const TimedValue(timeSec: 960, value: 11.30),
        const TimedValue(timeSec: 1020, value: 11.20),
      ];
      final bars = ChartSeriesProcessor.buildOhlcBuckets(ticks, 300);
      expect(bars.length, 3);

      // Bar 0: single tick at 300
      expect(bars[0].open, 11.10);
      expect(bars[0].close, 11.10);

      // Bar 1: single tick at 600 -> open connects from prevClose (11.10), real bullish body!
      expect(bars[1].open, 11.10);
      expect(bars[1].high, 11.25);
      expect(bars[1].low, 11.10);
      expect(bars[1].close, 11.25);

      // Bar 2: 3 ticks at 900..1020 -> open=11.25, high=11.30, low=11.18, close=11.20
      expect(bars[2].open, 11.25);
      expect(bars[2].high, 11.30);
      expect(bars[2].low, 11.18);
      expect(bars[2].close, 11.20);
    });

    test('buildOhlcBuckets fills exact 5m contiguous grid across a 25-minute gap', () {
      final ticks = [
        const TimedValue(timeSec: 300, value: 11.05),
        const TimedValue(timeSec: 1800, value: 11.00), // 25 minutes later
      ];
      final bars = ChartSeriesProcessor.buildOhlcBuckets(ticks, 300);

      // Must produce 6 exact 5-minute bars: 300, 600, 900, 1200, 1500, 1800
      expect(bars.length, 6);
      for (var i = 1; i < bars.length; i++) {
        expect(bars[i].timeSec - bars[i - 1].timeSec, 300);
      }

      // Quiet intermediate 5m slots are flat doji bars at 11.05
      for (var i = 1; i < 5; i++) {
        expect(bars[i].open, 11.05);
        expect(bars[i].close, 11.05);
        expect(bars[i].high, 11.05);
        expect(bars[i].low, 11.05);
      }

      // Final 5m candle at 1800 opens at 11.05 and drops cleanly to 11.00
      expect(bars.last.timeSec, 1800);
      expect(bars.last.open, 11.05);
      expect(bars.last.close, 11.00);
    });

    test('buildOhlcBuckets respects maxBars cap and seeds prevClose before window', () {
      final ticks = [
        const TimedValue(timeSec: 0, value: 10.50),
        const TimedValue(timeSec: 30000, value: 11.00), // 100 bars later on 5m
      ];
      final bars = ChartSeriesProcessor.buildOhlcBuckets(
        ticks,
        300,
        maxBars: 10,
      );
      expect(bars.length, 10);
      expect(bars.first.timeSec, 30000 - 9 * 300);
      expect(bars.first.open, 10.50);
      expect(bars.last.timeSec, 30000);
      expect(bars.last.open, 10.50);
      expect(bars.last.close, 11.00);
    });

    test('buildOhlcBuckets supports calendarUnit month and year across 2020-2026', () {
      final ticks = [
        TimedValue(
          timeSec: DateTime.utc(2020, 1, 15).millisecondsSinceEpoch ~/ 1000,
          value: 4.20,
        ),
        TimedValue(
          timeSec: DateTime.utc(2020, 3, 10).millisecondsSinceEpoch ~/ 1000,
          value: 4.60,
        ),
        TimedValue(
          timeSec: DateTime.utc(2022, 6, 5).millisecondsSinceEpoch ~/ 1000,
          value: 5.10,
        ),
        TimedValue(
          timeSec: DateTime.utc(2026, 2, 1).millisecondsSinceEpoch ~/ 1000,
          value: 11.40,
        ),
      ];

      final yearly = ChartSeriesProcessor.buildOhlcBuckets(
        ticks,
        365 * 86400,
        calendarUnit: 'year',
      );
      // 2020, 2021, 2022, 2023, 2024, 2025, 2026 => 7 contiguous calendar years
      expect(yearly.length, 7);
      expect(DateTime.fromMillisecondsSinceEpoch(yearly.first.timeSec * 1000, isUtc: true).year, 2020);
      expect(DateTime.fromMillisecondsSinceEpoch(yearly.last.timeSec * 1000, isUtc: true).year, 2026);
      expect(yearly.first.open, 4.20);
      expect(yearly.first.close, 4.60);
      // 2021 carry-forward doji at 4.60
      expect(yearly[1].open, 4.60);
      expect(yearly[1].close, 4.60);
      expect(yearly.last.close, 11.40);

      final monthly = ChartSeriesProcessor.buildOhlcBuckets(
        ticks.sublist(0, 2),
        30 * 86400,
        calendarUnit: 'month',
      );
      // Jan 2020, Feb 2020 (doji), Mar 2020 => 3 exact months
      expect(monthly.length, 3);
      expect(DateTime.fromMillisecondsSinceEpoch(monthly[1].timeSec * 1000, isUtc: true).month, 2);
      expect(monthly[1].open, 4.20);
      expect(monthly[1].close, 4.20);
      expect(monthly[2].open, 4.20);
      expect(monthly[2].close, 4.60);
    });

    test('buildOhlcBuckets supports Monday-aligned calendarUnit week', () {
      final ticks = [
        TimedValue(
          timeSec: DateTime.utc(2026, 1, 7).millisecondsSinceEpoch ~/ 1000, // Wed
          value: 10.10,
        ),
        TimedValue(
          timeSec: DateTime.utc(2026, 1, 21).millisecondsSinceEpoch ~/ 1000, // Wed 2 weeks later
          value: 10.80,
        ),
      ];
      final weekly = ChartSeriesProcessor.buildOhlcBuckets(
        ticks,
        7 * 86400,
        calendarUnit: 'week',
      );
      expect(weekly.length, 3);
      for (final b in weekly) {
        final dt = DateTime.fromMillisecondsSinceEpoch(b.timeSec * 1000, isUtc: true);
        expect(dt.weekday, DateTime.monday);
      }
      expect(weekly[1].open, 10.10);
      expect(weekly[1].close, 10.10);
      expect(weekly[2].close, 10.80);
    });
  });
}
