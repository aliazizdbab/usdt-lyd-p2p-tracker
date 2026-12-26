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

  static String _windowLabel(int mins, bool isArabic) {
    if (mins < 60) return isArabic ? '$mins دقيقة' : '${mins}m';
    final hours = mins ~/ 60;
    return isArabic ? '$hours ساعة' : '${hours}h';
  }
}
