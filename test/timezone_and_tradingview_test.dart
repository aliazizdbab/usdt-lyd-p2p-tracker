import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/models/app_settings.dart';
import 'package:usdt_lyd_tracker/services/timezone_service.dart';
import 'package:usdt_lyd_tracker/widgets/pro_tradingview_html.dart';

void main() {
  group('AppTimezone', () {
    tearDown(() => AppTimezone.setActive(AppTimezone.autoId));

    test('auto mode matches device system clock offset', () {
      AppTimezone.setActive(AppTimezone.autoId);
      expect(
        AppTimezone.activeOffsetMinutes,
        DateTime.now().timeZoneOffset.inMinutes,
      );
    });

    test('preset country offsets and labels work accurately', () {
      expect(AppTimezone.offsetMinutesFor('Africa/Tripoli'), 120);
      expect(AppTimezone.offsetMinutesFor('Asia/Riyadh'), 180);
      expect(AppTimezone.offsetMinutesFor('Asia/Dubai'), 240);
      expect(AppTimezone.offsetMinutesFor('Europe/London'), 0);
      expect(AppTimezone.offsetMinutesFor('America/New_York'), -300);

      expect(AppTimezone.utcOffsetLabel(120), 'UTC+2');
      expect(AppTimezone.utcOffsetLabel(180), 'UTC+3');
      expect(AppTimezone.utcOffsetLabel(-300), 'UTC-5');
      expect(AppTimezone.utcOffsetLabel(330), 'UTC+5:30');
    });

    test('toLocal and fromLocalToUtc round-trip exactly', () {
      AppTimezone.setActive('Asia/Dubai'); // UTC+4
      final utc = DateTime.utc(2026, 12, 29, 3, 45, 10);
      final local = AppTimezone.toLocal(utc);
      expect(local.hour, 7);
      expect(local.minute, 45);
      expect(AppTimezone.formatClock(utc), '07:45:10');
      expect(AppTimezone.formatFull(utc), '2026-12-29 07:45:10');

      final back = AppTimezone.fromLocalToUtc(local);
      expect(back, utc);
    });
  });

  group('AppSettings v3.0.0 defaults & backup round-trip', () {
    test('defaults to TradingView Pro and auto timezone', () {
      const defaults = AppSettings();
      expect(defaults.chartViewMode, ChartViewMode.tradingView);
      expect(defaults.timezoneId, AppTimezone.autoId);

      final modified = defaults.copyWith(
        chartViewMode: ChartViewMode.classic,
        timezoneId: 'Asia/Riyadh',
      );
      final json = modified.toBackupJson();
      expect(json['chart_view_mode'], 'classic');
      expect(json['timezone_id'], 'Asia/Riyadh');

      final restored = defaults.mergeFromBackupJson(json);
      expect(restored.chartViewMode, ChartViewMode.classic);
      expect(restored.timezoneId, 'Asia/Riyadh');
    });
  });

  group('TradingView Studio HTML engine', () {
    test('includes kinetic scroll, axis scaling, timezone clock, magnet, and drawing edit', () {
      final html = buildProTradingViewHtml('');
      for (final token in const [
        'kineticScroll',
        'TrackingModeExitMode',
        'axisPressedMouseMove',
        'axisDoubleClickReset',
        'setProMagnet',
        'openTimezonePicker',
        'drawingDeleted',
        'drawingUpdated',
        'btn-latest',
        'scale-log',
        'scale-pct',
        'scale-auto',
        'tzOffsetSec',
      ]) {
        expect(html, contains(token), reason: 'Missing token: $token');
      }
    });
  });
}
