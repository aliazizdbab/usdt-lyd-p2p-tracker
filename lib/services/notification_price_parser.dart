import 'dart:io';

import 'package:flutter/services.dart';

import '../models/lydollar_models.dart';
import '../models/price_series_key.dart';
import '../models/price_snapshot.dart';

class CapturedNotificationPayload {
  const CapturedNotificationPayload({
    required this.packageName,
    required this.title,
    required this.text,
    required this.timestampUtc,
  });

  final String packageName;
  final String title;
  final String text;
  final DateTime timestampUtc;

  factory CapturedNotificationPayload.fromMap(Map<Object?, Object?> map) {
    final tsMs = (map['timestampMs'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    return CapturedNotificationPayload(
      packageName: (map['packageName'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      text: (map['text'] as String?) ?? '',
      timestampUtc: DateTime.fromMillisecondsSinceEpoch(tsMs, isUtc: true),
    );
  }
}

/// Pure Dart parser for Arabic & English currency price notifications
/// captured locally on the user's Android device (Alshasha, Telegram channels, etc.).
class NotificationPriceParser {
  NotificationPriceParser._();

  static String _normalizeDigits(String s) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      final idx = ar.indexOf(ch);
      if (idx >= 0) {
        buf.write(idx.toString());
      } else if (ch == '٫') {
        buf.write('.');
      } else {
        buf.write(ch);
      }
    }
    return buf.toString();
  }

  static List<LydollarRatePoint> parse(CapturedNotificationPayload payload) {
    final combined = _normalizeDigits('${payload.title}\n${payload.text}').trim();
    if (combined.isEmpty) return const [];

    final tsUtc = payload.timestampUtc.toUtc();
    final tsLibya = PriceSnapshot.formatLibyaTime(tsUtc);
    final minuteBucketId =
        600000000 + (tsUtc.millisecondsSinceEpoch ~/ 60000);

    final out = <LydollarRatePoint>[];
    final seen = <String>{};

    void add(
      String key,
      String ar,
      String en,
      LydollarCategory cat,
      String unit,
      double price,
      double minV,
      double maxV,
    ) {
      if (seen.contains(key)) return;
      if (!price.isFinite || price < minV || price > maxV) return;
      seen.add(key);
      out.add(
        LydollarRatePoint(
          msgId: minuteBucketId,
          assetKey: key,
          labelAr: ar,
          labelEn: en,
          category: cat,
          unit: unit,
          price: double.parse(price.toStringAsFixed(4)),
          timestampUtc: tsUtc,
          timestampLibya: tsLibya,
          source: PriceSeriesKey.notifLiveSource,
        ),
      );
    }

    final numRe = RegExp(r'(\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d+(?:\.\d+)?)');
    final isOfficialPost = combined.contains('المركزي') ||
        combined.contains('السعر الرسمي') ||
        combined.contains('رسمي');

    // Split by newlines or pipes/bullets so single-line alerts like
    // "طرابلس كاش 11.18 | صك 11.45" parse both values cleanly.
    final segments = combined
        .split(RegExp(r'[\n|•·]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);

    for (final seg in segments) {
      if (seg.contains('http://') || seg.contains('https://')) continue;
      // Skip pure clock timestamps like 17:20
      if (RegExp(r'^[^\d]*\d{1,2}:\d{2}\s*$').hasMatch(seg)) continue;

      // Extract the price number: prefer the value right of ':' or '=', else last number
      // so strings like "كسر ذهب عيار 21: 685" pick 685 instead of 21.
      final sepIdx = seg.indexOf(':');
      final eqIdx = seg.indexOf('=');
      final splitAt = sepIdx >= 0 ? sepIdx : eqIdx;
      final valuePart = splitAt >= 0 ? seg.substring(splitAt + 1) : seg;
      final matches = numRe.allMatches(valuePart).toList();
      final fallbackMatches =
          matches.isNotEmpty ? matches : numRe.allMatches(seg).toList();
      if (fallbackMatches.isEmpty) continue;
      final price = double.tryParse(
        fallbackMatches.last.group(1)!.replaceAll(',', ''),
      );
      if (price == null || price <= 0) continue;

      final lower = seg.toLowerCase();

      if (seg.contains('صك') || seg.contains('صكوك')) {
        if (seg.contains('التجارة') || seg.contains('التنمية')) {
          add('usd_check_bcd', 'صك التجارة والتنمية', 'Check — BCD Bank',
              LydollarCategory.currency, 'LYD', price, 4.0, 30.0);
        } else if (seg.contains('الجمهورية')) {
          add('usd_check_jumhouria', 'صك مصرف الجمهورية',
              'Check — Jumhouria Bank', LydollarCategory.currency, 'LYD', price,
              4.0, 30.0);
        } else if (seg.contains('الوحدة')) {
          add('usd_check_wahda', 'صك مصرف الوحدة', 'Check — Wahda Bank',
              LydollarCategory.currency, 'LYD', price, 4.0, 30.0);
        } else {
          add('usd_check', 'الدولار صك', 'USD Check',
              LydollarCategory.currency, 'LYD', price, 4.0, 30.0);
        }
        continue;
      }

      if (seg.contains('يورو') || lower.contains('eur')) {
        add('eur', 'اليورو', 'Euro (EUR)', LydollarCategory.currency, 'LYD',
            price, 4.0, 35.0);
        continue;
      }

      if (seg.contains('باوند') || seg.contains('استرليني') || seg.contains('إسترليني')) {
        add('gbp', 'الجنيه الإسترليني', 'British Pound (GBP)',
            LydollarCategory.currency, 'LYD', price, 5.0, 40.0);
        continue;
      }

      if (seg.contains('تونسي')) {
        add('tnd', 'الدينار التونسي', 'Tunisian Dinar',
            LydollarCategory.currency, 'LYD', price, 0.5, 15.0);
        continue;
      }

      if (seg.contains('مصري')) {
        add('egp', 'الجنيه المصري', 'Egyptian Pound',
            LydollarCategory.currency, 'LYD', price, 0.05, 100.0);
        continue;
      }

      if (seg.contains('ليرة')) {
        add('try_lira', 'الليرة التركية', 'Turkish Lira',
            LydollarCategory.currency, 'LYD', price, 0.05, 200.0);
        continue;
      }

      if (seg.contains('ذهب')) {
        if (seg.contains('24')) {
          add('gold_24_scrap', 'كسر الذهب عيار 24', 'Gold 24K Scrap',
              LydollarCategory.metals, 'LYD', price, 100.0, 7000.0);
        } else if (seg.contains('21')) {
          add('gold_21_scrap', 'كسر الذهب عيار 21', 'Gold 21K Scrap',
              LydollarCategory.metals, 'LYD', price, 100.0, 6000.0);
        } else {
          add('gold_18_scrap', 'كسر الذهب عيار 18', 'Gold 18K Scrap',
              LydollarCategory.metals, 'LYD', price, 100.0, 5000.0);
        }
        continue;
      }

      if (isOfficialPost &&
          (seg.contains('رسمي') ||
              seg.contains('المركزي') ||
              seg.contains('سعر البيع') ||
              seg.contains('سعر الشراء'))) {
        if (seg.contains('شراء') || seg.contains('الشراء')) {
          add('cbl_buy', 'الرسمي المركزي (شراء)', 'CBL Official (Buy)',
              LydollarCategory.official, 'LYD', price, 1.0, 15.0);
        } else {
          add('cbl_sell', 'الرسمي المركزي (بيع)', 'CBL Official (Sell)',
              LydollarCategory.official, 'LYD', price, 1.0, 15.0);
        }
        continue;
      }

      if (seg.contains('دولار') ||
          seg.contains('كاش') ||
          seg.contains('موازي') ||
          seg.contains('المشير') ||
          seg.contains('طرابلس') ||
          seg.contains('بنغازي') ||
          lower.contains('usd')) {
        if (seg.contains('طرابلس')) {
          add('usd_cash_tripoli', 'الدولار كاش — طرابلس', 'USD Cash — Tripoli',
              LydollarCategory.currency, 'LYD', price, 4.0, 30.0);
        } else if (seg.contains('بنغازي')) {
          add('usd_cash_benghazi', 'الدولار كاش — بنغازي',
              'USD Cash — Benghazi', LydollarCategory.currency, 'LYD', price,
              4.0, 30.0);
        }
        add('usd_cash', 'الدولار كاش (الموازي)', 'USD Cash (Parallel)',
            LydollarCategory.currency, 'LYD', price, 4.0, 30.0);
      }
    }

    return out;
  }
}

class NotificationPriceBridge {
  NotificationPriceBridge._();

  static const MethodChannel _channel = MethodChannel(
    'ly.p2p.usdt_lyd_tracker/price_notifications',
  );

  static Future<bool> isPermissionGranted() async {
    if (!Platform.isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>('isPermissionGranted');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openPermissionSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openPermissionSettings');
    } catch (_) {}
  }

  static Future<List<CapturedNotificationPayload>>
      consumeBufferedNotifications() async {
    if (!Platform.isAndroid) return const [];
    try {
      final raw = await _channel
          .invokeMethod<List<Object?>>('consumeBufferedNotifications');
      if (raw == null || raw.isEmpty) return const [];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(CapturedNotificationPayload.fromMap)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static void setOnLiveNotificationListener(
    void Function(CapturedNotificationPayload payload)? listener,
  ) {
    if (!Platform.isAndroid) return;
    if (listener == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onPriceNotification' && call.arguments is Map) {
        listener(
          CapturedNotificationPayload.fromMap(
            call.arguments as Map<Object?, Object?>,
          ),
        );
      }
    });
  }
}
