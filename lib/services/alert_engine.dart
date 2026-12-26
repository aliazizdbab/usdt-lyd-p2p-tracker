import '../models/alert_rule.dart';
import '../models/app_settings.dart';
import '../models/price_snapshot.dart';
import 'wallet_calculator.dart';

class AlertTriggerMatch {
  const AlertTriggerMatch({
    required this.updatedRule,
    required this.event,
    required this.shouldNotify,
  });

  final AlertRule updatedRule;
  final AlertEvent event;
  final bool shouldNotify;
}

class AlertEngine {
  AlertEngine._();

  /// Checks whether [utc] falls within configured Libya-time quiet hours.
  /// Handles wrap-around ranges such as 23 -> 7 as well as daytime 13 -> 16.
  static bool isInQuietHours(
    DateTime utc, {
    required bool enabled,
    required int startHour,
    required int endHour,
  }) {
    if (!enabled) return false;
    final start = startHour % 24;
    final end = endHour % 24;
    if (start == end) return false;

    final lyHour = PriceSnapshot.toLibyaDateTime(utc).hour;
    if (start < end) {
      return lyHour >= start && lyHour < end;
    }
    return lyHour >= start || lyHour < end;
  }

  /// Evaluates all enabled [rules] against [latest], [recentHistory], [walletSummary],
  /// and optional [libyaRates] (keys: `usd_cash`, `usd_check`, `check_premium`).
  static List<AlertTriggerMatch> evaluate({
    required List<AlertRule> rules,
    required PriceSnapshot latest,
    required List<PriceSnapshot> recentHistory,
    required WalletSummary walletSummary,
    required AppSettings settings,
    required bool isArabic,
    Map<String, double> libyaRates = const {},
    DateTime? nowUtc,
  }) {
    final now = (nowUtc ?? DateTime.now().toUtc()).toUtc();
    final silenced = isInQuietHours(
      now,
      enabled: settings.quietHoursEnabled,
      startHour: settings.quietStartHour,
      endHour: settings.quietEndHour,
    );

    final matches = <AlertTriggerMatch>[];

    for (final rule in rules) {
      if (!rule.isEnabled) continue;

      if (rule.repeatMode == AlertRepeatMode.repeat &&
          rule.lastTriggeredUtc != null) {
        final elapsed = now.difference(rule.lastTriggeredUtc!).inMinutes;
        if (elapsed < rule.cooldownMinutes) {
          continue;
        }
      }

      final match = _evaluateSingle(
        rule: rule,
        latest: latest,
        recentHistory: recentHistory,
        walletSummary: walletSummary,
        libyaRates: libyaRates,
        isArabic: isArabic,
        nowUtc: now,
        silenced: silenced,
      );
      if (match != null) {
        matches.add(match);
      }
    }

    return matches;
  }

  static AlertTriggerMatch? _evaluateSingle({
    required AlertRule rule,
    required PriceSnapshot latest,
    required List<PriceSnapshot> recentHistory,
    required WalletSummary walletSummary,
    required Map<String, double> libyaRates,
    required bool isArabic,
    required DateTime nowUtc,
    required bool silenced,
  }) {
    final lyd = isArabic ? 'د.ل' : 'LYD';
    String? title;
    String? body;
    double? value;

    switch (rule.category) {
      case AlertCategory.priceTarget:
        double? currentOpt;
        if (rule.metric == AlertMetric.usdCash) {
          final v = libyaRates['usd_cash'];
          if (v != null && v > 0) currentOpt = v;
        } else if (rule.metric == AlertMetric.usdCheck) {
          final v = libyaRates['usd_check'];
          if (v != null && v > 0) currentOpt = v;
        } else {
          currentOpt = _pickPriceMetric(latest, rule.metric);
        }
        if (currentOpt == null) return null;
        final current = currentOpt;
        final hit = rule.condition == AlertCondition.above
            ? current >= rule.threshold
            : current <= rule.threshold;
        if (!hit) return null;

        value = current;
        final label = _metricLabel(rule.metric, isArabic);
        final op = rule.condition == AlertCondition.above ? '≥' : '≤';
        title = isArabic
            ? 'تنبيه سعر: $label'
            : 'Price Alert: $label';
        body = isArabic
            ? 'وصل السعر إلى ${current.toStringAsFixed(2)} $lyd ($op ${rule.threshold.toStringAsFixed(2)} $lyd)'
            : 'Reached ${current.toStringAsFixed(2)} $lyd ($op ${rule.threshold.toStringAsFixed(2)} $lyd)';

      case AlertCategory.volatility:
        final cutoff = nowUtc.subtract(Duration(minutes: rule.windowMinutes));
        // Find the earliest snapshot inside [cutoff, now - 1m].
        PriceSnapshot? baseline;
        for (final s in recentHistory) {
          if (s.timestampUtc.isBefore(cutoff)) continue;
          if (nowUtc.difference(s.timestampUtc).inSeconds < 60) continue;
          if (baseline == null || s.timestampUtc.isBefore(baseline.timestampUtc)) {
            baseline = s;
          }
        }
        if (baseline == null) return null;

        final basePrice = _pickPriceMetric(baseline, rule.metric);
        final curPrice = _pickPriceMetric(latest, rule.metric);
        if (basePrice <= 0) return null;

        final diff = curPrice - basePrice;
        final delta = rule.isPercent ? (diff / basePrice) * 100.0 : diff;
        final absTarget = rule.threshold.abs();

        final hit = switch (rule.condition) {
          AlertCondition.moveUp => delta >= absTarget,
          AlertCondition.moveDown => delta <= -absTarget,
          AlertCondition.moveAny => delta.abs() >= absTarget,
          AlertCondition.above => delta >= absTarget,
          AlertCondition.below => delta <= -absTarget,
        };
        if (!hit) return null;

        value = delta;
        final label = _metricLabel(rule.metric, isArabic);
        final sign = delta >= 0 ? '+' : '';
        final unit = rule.isPercent ? '%' : ' $lyd';
        final win = _windowLabel(rule.windowMinutes, isArabic);
        title = isArabic
            ? 'تغيّر مفاجئ: $label'
            : 'Market Move: $label';
        body = isArabic
            ? 'تحرك السعر $sign${delta.toStringAsFixed(2)}$unit خلال $win (${basePrice.toStringAsFixed(2)} ← ${curPrice.toStringAsFixed(2)} $lyd)'
            : 'Moved $sign${delta.toStringAsFixed(2)}$unit in $win (${basePrice.toStringAsFixed(2)} → ${curPrice.toStringAsFixed(2)} $lyd)';

      case AlertCategory.spread:
        double? currentOpt;
        if (rule.metric == AlertMetric.checkPremium) {
          final p = libyaRates['check_premium'];
          if (p != null) {
            currentOpt = p;
          } else {
            final c = libyaRates['usd_cash'];
            final k = libyaRates['usd_check'];
            if (c != null && k != null && c > 0 && k > 0) {
              currentOpt = k - c;
            }
          }
        } else if (rule.metric == AlertMetric.p2pVsCashSpread) {
          final c = libyaRates['usd_cash'];
          if (c != null && c > 0 && latest.buyBestPrice > 0) {
            currentOpt = latest.buyBestPrice - c;
          }
        } else {
          currentOpt = rule.isPercent ? latest.spreadPercent : latest.spread;
        }
        if (currentOpt == null) return null;
        final current = currentOpt;
        final hit = rule.condition == AlertCondition.above
            ? current >= rule.threshold
            : current <= rule.threshold;
        if (!hit) return null;

        value = current;
        final isLibyaSpread = rule.metric == AlertMetric.checkPremium ||
            rule.metric == AlertMetric.p2pVsCashSpread;
        final unit = (!isLibyaSpread && rule.isPercent) ? '%' : ' $lyd';
        final op = rule.condition == AlertCondition.above ? '≥' : '≤';
        final label = _metricLabel(rule.metric, isArabic);
        title = isArabic ? 'تنبيه فرق: $label' : 'Spread Alert: $label';
        body = isArabic
            ? 'وصل $label إلى ${current.toStringAsFixed(2)}$unit ($op ${rule.threshold.toStringAsFixed(2)}$unit)'
            : '$label reached ${current.toStringAsFixed(2)}$unit ($op ${rule.threshold.toStringAsFixed(2)}$unit)';

      case AlertCategory.walletPnl:
        final current = switch (rule.metric) {
          AlertMetric.walletTotalLyd => walletSummary.totalNetPnlLyd,
          AlertMetric.walletTotalPercent => walletSummary.totalNetPnlPercent,
          AlertMetric.walletHoldingsLyd => walletSummary.unrealizedPnlLyd,
          AlertMetric.walletHoldingsPercent => walletSummary.unrealizedPnlPercent,
          _ => walletSummary.totalNetPnlLyd,
        };
        final hit = rule.condition == AlertCondition.above
            ? current >= rule.threshold
            : current <= rule.threshold;
        if (!hit) return null;

        value = current;
        final unit = rule.isPercent ? '%' : ' $lyd';
        final sign = current >= 0 ? '+' : '';
        final label = _metricLabel(rule.metric, isArabic);
        final isTp = rule.condition == AlertCondition.above;
        title = isArabic
            ? (isTp ? 'هدف ربح المحفظة' : 'تحذير خسارة المحفظة')
            : (isTp ? 'Wallet Take-Profit' : 'Wallet Stop-Loss');
        body = isArabic
            ? '$label: $sign${current.toStringAsFixed(2)}$unit'
            : '$label: $sign${current.toStringAsFixed(2)}$unit';

      case AlertCategory.pairProximity:
        if (rule.sourceKey.isEmpty ||
            rule.targetKey.isEmpty ||
            rule.sourceKey == rule.targetKey) {
          return null;
        }
        final priceA = resolveAnyPrice(rule.sourceKey, latest, libyaRates);
        final priceB = resolveAnyPrice(rule.targetKey, latest, libyaRates);
        if (priceA == null || priceB == null || priceA <= 0 || priceB <= 0) {
          return null;
        }
        final absDiff = (priceA - priceB).abs();
        final baseMin = priceA < priceB ? priceA : priceB;
        final distance =
            rule.isPercent ? (absDiff / baseMin) * 100.0 : absDiff;
        final hit = rule.condition == AlertCondition.above
            ? distance >= rule.threshold
            : distance <= rule.threshold;
        if (!hit) return null;

        value = distance;
        final labelA = anyPriceLabel(rule.sourceKey, isArabic);
        final labelB = anyPriceLabel(rule.targetKey, isArabic);
        final unit = rule.isPercent ? '%' : ' $lyd';
        final op = rule.condition == AlertCondition.above ? '≥' : '≤';
        final isCloser = rule.condition != AlertCondition.above;
        title = isArabic
            ? (isCloser ? 'اقتراب سعرين: $labelA ↔ $labelB' : 'تباعد سعرين: $labelA ↔ $labelB')
            : (isCloser ? 'Pair Converged: $labelA ↔ $labelB' : 'Pair Diverged: $labelA ↔ $labelB');
        body = isArabic
            ? 'المسافة الحالية: ${distance.toStringAsFixed(2)}$unit ($op ${rule.threshold.toStringAsFixed(2)}$unit)\n$labelA: ${priceA.toStringAsFixed(2)} $lyd | $labelB: ${priceB.toStringAsFixed(2)} $lyd'
            : 'Distance: ${distance.toStringAsFixed(2)}$unit ($op ${rule.threshold.toStringAsFixed(2)}$unit)\n$labelA: ${priceA.toStringAsFixed(2)} $lyd | $labelB: ${priceB.toStringAsFixed(2)} $lyd';
    }

    if (rule.note.trim().isNotEmpty) {
      body = '$body\n${rule.note.trim()}';
    }

    final updatedRule = rule.copyWith(
      lastTriggeredUtc: nowUtc,
      isEnabled: rule.repeatMode == AlertRepeatMode.once ? false : rule.isEnabled,
    );

    final event = AlertEvent(
      ruleId: rule.id,
      timestampUtc: nowUtc,
      timestampLibya: PriceSnapshot.formatLibyaTime(nowUtc),
      title: title,
      body: body,
      triggeredValue: value,
      wasSilenced: silenced,
    );

    return AlertTriggerMatch(
      updatedRule: updatedRule,
      event: event,
      shouldNotify: !silenced,
    );
  }

  static double _pickPriceMetric(PriceSnapshot s, AlertMetric metric) {
    switch (metric) {
      case AlertMetric.buyBest:
        return s.buyBestPrice;
      case AlertMetric.buyAvg:
        return s.buyAvgPrice;
      case AlertMetric.sellBest:
        return s.sellBestPrice;
      case AlertMetric.sellAvg:
        return s.sellAvgPrice;
      case AlertMetric.spreadLyd:
        return s.spread;
      case AlertMetric.spreadPercent:
        return s.spreadPercent;
      default:
        return s.buyBestPrice;
    }
  }

  static String _metricLabel(AlertMetric m, bool isArabic) {
    switch (m) {
      case AlertMetric.buyBest:
        return isArabic ? 'شراء (أفضل سعر)' : 'Buy (Best)';
      case AlertMetric.buyAvg:
        return isArabic ? 'شراء (متوسط 5)' : 'Buy (Top-5 Avg)';
      case AlertMetric.sellBest:
        return isArabic ? 'بيع (أفضل سعر)' : 'Sell (Best)';
      case AlertMetric.sellAvg:
        return isArabic ? 'بيع (متوسط 5)' : 'Sell (Top-5 Avg)';
      case AlertMetric.spreadLyd:
        return isArabic ? 'السبريد (د.ل)' : 'Spread (LYD)';
      case AlertMetric.spreadPercent:
        return isArabic ? 'السبريد (%)' : 'Spread (%)';
      case AlertMetric.walletTotalLyd:
        return isArabic ? 'إجمالي المحفظة (د.ل)' : 'Total Wallet (LYD)';
      case AlertMetric.walletTotalPercent:
        return isArabic ? 'إجمالي المحفظة (%)' : 'Total Wallet (%)';
      case AlertMetric.walletHoldingsLyd:
        return isArabic ? 'الموجود حالياً (د.ل)' : 'Holdings (LYD)';
      case AlertMetric.walletHoldingsPercent:
        return isArabic ? 'الموجود حالياً (%)' : 'Holdings (%)';
      case AlertMetric.usdCash:
        return isArabic ? 'الدولار كاش (الموازي)' : 'USD Cash (Parallel)';
      case AlertMetric.usdCheck:
        return isArabic ? 'الدولار صكوك' : 'USD Check';
      case AlertMetric.checkPremium:
        return isArabic ? 'علاوة الصكوك' : 'Check Premium';
      case AlertMetric.p2pVsCashSpread:
        return isArabic ? 'فارق P2P عن الكاش' : 'P2P vs Cash Spread';
    }
  }

  static double? resolveAnyPrice(
    String key,
    PriceSnapshot latest,
    Map<String, double> libyaRates,
  ) {
    switch (key) {
      case 'p2p_buy':
        return latest.buyBestPrice > 0 ? latest.buyBestPrice : null;
      case 'p2p_sell':
        return latest.sellBestPrice > 0 ? latest.sellBestPrice : null;
      case 'p2p_buy_avg':
        return latest.buyAvgPrice > 0 ? latest.buyAvgPrice : null;
      case 'p2p_sell_avg':
        return latest.sellAvgPrice > 0 ? latest.sellAvgPrice : null;
      case 'p2p_spread':
        return latest.spread > 0 ? latest.spread : null;
      default:
        final v = libyaRates[key];
        return (v != null && v > 0) ? v : null;
    }
  }

  static String anyPriceLabel(String key, bool isArabic) {
    return switch (key) {
      'p2p_buy' => isArabic ? 'شراء P2P' : 'P2P Buy',
      'p2p_sell' => isArabic ? 'بيع P2P' : 'P2P Sell',
      'p2p_buy_avg' => isArabic ? 'شراء P2P (متوسط 5)' : 'P2P Buy Avg',
      'p2p_sell_avg' => isArabic ? 'بيع P2P (متوسط 5)' : 'P2P Sell Avg',
      'p2p_spread' => isArabic ? 'سبريد P2P' : 'P2P Spread',
      'usd_cash' => isArabic ? 'الدولار كاش' : 'USD Cash',
      'usd_check' => isArabic ? 'الدولار صكوك' : 'USD Check',
      'check_premium' => isArabic ? 'علاوة الصكوك' : 'Check Premium',
      'cbl_sell' => isArabic ? 'الرسمي المركزي (بيع)' : 'CBL Official (Sell)',
      'cbl_buy' => isArabic ? 'الرسمي المركزي (شراء)' : 'CBL Official (Buy)',
      'usd_cash_tripoli' => isArabic ? 'كاش طرابلس' : 'Cash Tripoli',
      'usd_cash_benghazi' => isArabic ? 'كاش بنغازي' : 'Cash Benghazi',
      'usd_cash_zliten' => isArabic ? 'كاش زليتن' : 'Cash Zliten',
      'usd_check_bcd' => isArabic ? 'صك التجارة والتنمية' : 'Check BCD',
      'usd_check_jumhouria' => isArabic ? 'صك الجمهورية' : 'Check Jumhouria',
      'usd_check_wahda' => isArabic ? 'صك الوحدة' : 'Check Wahda',
      'usd_turkey' => isArabic ? 'حوالة تركيا' : 'USD Turkey',
      'eur' => isArabic ? 'اليورو' : 'EUR',
      'gbp' => isArabic ? 'الإسترليني' : 'GBP',
      'sar' => isArabic ? 'الريال السعودي' : 'SAR',
      'tnd' => isArabic ? 'الدينار التونسي' : 'TND',
      'egp' => isArabic ? 'الجنيه المصري' : 'EGP',
      'try_lira' => isArabic ? 'الليرة التركية' : 'TRY',
      'gold_18_scrap' => isArabic ? 'ذهب كسر 18' : 'Gold 18K Scrap',
      'gold_21_scrap' => isArabic ? 'ذهب كسر 21' : 'Gold 21K Scrap',
      _ => key,
    };
  }

  static String _windowLabel(int mins, bool isArabic) {
    if (mins < 60) return isArabic ? '$mins دقيقة' : '${mins}m';
    final hours = mins ~/ 60;
    return isArabic ? '$hours ساعة' : '${hours}h';
  }
}
