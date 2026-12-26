import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/l10n/app_strings.dart';
import 'package:usdt_lyd_tracker/models/price_snapshot.dart';

void main() {
  test('PriceSnapshot formats Libya time as UTC+2 and builds CSV row', () {
    final utc = DateTime.utc(2026, 12, 26, 1, 30, 0);
    final lyStr = PriceSnapshot.formatLibyaTime(utc);
    expect(lyStr, '2026-12-26 03:30:00');

    final snap = PriceSnapshot(
      timestampUtc: utc,
      timestampLibya: lyStr,
      buyBestPrice: 11.78,
      buyAvgPrice: 11.81,
      sellBestPrice: 11.65,
      sellAvgPrice: 11.62,
      spread: 0.13,
      spreadPercent: 1.12,
      buySampleCount: 5,
      sellSampleCount: 5,
    );

    final map = snap.toMap();
    final restored = PriceSnapshot.fromMap(map);
    expect(restored.buyBestPrice, 11.78);
    expect(restored.sellBestPrice, 11.65);
    expect(snap.toCsvRow(), contains('2026-12-26 03:30:00'));
  });

  test('AppStrings supports Arabic and English', () {
    const ar = AppStrings(isArabic: true);
    const en = AppStrings(isArabic: false);
    expect(ar.refreshNow, isNotEmpty);
    expect(en.refreshNow, 'Refresh Now');
    expect(ar.buyChartTitle, contains('الشراء'));
    expect(en.sellChartTitle, contains('Sell'));
  });
}
