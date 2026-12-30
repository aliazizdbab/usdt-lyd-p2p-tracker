import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/models/price_series_key.dart';
import 'package:usdt_lyd_tracker/services/notification_price_parser.dart';

void main() {
  group('NotificationPriceParser', () {
    final ts = DateTime.utc(2026, 12, 30, 14, 25, 10);

    test('parses Alshasha-style single-line cash and check notification', () {
      final payload = CapturedNotificationPayload(
        packageName: 'dev.obj.alshasha',
        title: 'تحديث أسعار السوق الموازي',
        text: 'طرابلس كاش 11.18 | صك 11.45',
        timestampUtc: ts,
      );
      final rates = NotificationPriceParser.parse(payload);
      final byKey = {for (final r in rates) r.assetKey: r};
      expect(byKey['usd_cash']?.price, 11.18);
      expect(byKey['usd_cash_tripoli']?.price, 11.18);
      expect(byKey['usd_check']?.price, 11.45);
      expect(byKey['usd_cash']?.source, PriceSeriesKey.notifLiveSource);
    });

    test('parses Arabic-Indic numerals, gold, euro, and CBL official rates', () {
      final payload = CapturedNotificationPayload(
        packageName: 'org.telegram.messenger',
        title: 'أسعار العملات والذهب',
        text: '''
الدولار كاش: ١١.٢٥
الدولار صك: ١١.٥٢
اليورو: ١٢.٠٥
كسر ذهب عيار 21: 685
السعر الرسمي للمركزي:
سعر البيع: 4.88
سعر الشراء: 4.85
https://t.me/lydollar
14:25
''',
        timestampUtc: ts,
      );
      final rates = NotificationPriceParser.parse(payload);
      final byKey = {for (final r in rates) r.assetKey: r};
      expect(byKey['usd_cash']?.price, 11.25);
      expect(byKey['usd_check']?.price, 11.52);
      expect(byKey['eur']?.price, 12.05);
      expect(byKey['gold_21_scrap']?.price, 685.0);
      expect(byKey['cbl_sell']?.price, 4.88);
      expect(byKey['cbl_buy']?.price, 4.85);
    });

    test('ignores non-price chat notifications and URLs', () {
      final payload = CapturedNotificationPayload(
        packageName: 'com.whatsapp',
        title: 'أحمد',
        text: 'مرحبا كيف حالك اليوم الساعة 14:30 https://example.com/123',
        timestampUtc: ts,
      );
      final rates = NotificationPriceParser.parse(payload);
      expect(rates, isEmpty);
    });
  });
}
