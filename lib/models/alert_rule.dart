import 'price_snapshot.dart';

enum AlertCategory { priceTarget, volatility, spread, walletPnl, pairProximity }

enum AlertMetric {
  buyBest,
  buyAvg,
  sellBest,
  sellAvg,
  spreadLyd,
  spreadPercent,
  walletTotalLyd,
  walletTotalPercent,
  walletHoldingsLyd,
  walletHoldingsPercent,
  usdCash,
  usdCheck,
  checkPremium,
  p2pVsCashSpread,
}

enum AlertCondition { above, below, moveUp, moveDown, moveAny }

enum AlertRepeatMode { once, repeat }

class AlertRule {
  const AlertRule({
    this.id,
    required this.category,
    required this.metric,
    required this.condition,
    required this.threshold,
    this.windowMinutes = 60,
    this.isPercent = false,
    this.isEnabled = true,
    this.repeatMode = AlertRepeatMode.once,
    this.cooldownMinutes = 30,
    this.lastTriggeredUtc,
    this.note = '',
    this.sourceKey = '',
    this.targetKey = '',
    required this.createdUtc,
  });

  final int? id;
  final AlertCategory category;
  final AlertMetric metric;
  final AlertCondition condition;
  final double threshold;
  final int windowMinutes;
  final bool isPercent;
  final bool isEnabled;
  final AlertRepeatMode repeatMode;
  final int cooldownMinutes;
  final DateTime? lastTriggeredUtc;
  final String note;
  final String sourceKey;
  final String targetKey;
  final DateTime createdUtc;

  AlertRule copyWith({
    int? id,
    AlertCategory? category,
    AlertMetric? metric,
    AlertCondition? condition,
    double? threshold,
    int? windowMinutes,
    bool? isPercent,
    bool? isEnabled,
    AlertRepeatMode? repeatMode,
    int? cooldownMinutes,
    DateTime? lastTriggeredUtc,
    bool clearLastTriggered = false,
    String? note,
    String? sourceKey,
    String? targetKey,
    DateTime? createdUtc,
  }) =>
      AlertRule(
        id: id ?? this.id,
        category: category ?? this.category,
        metric: metric ?? this.metric,
        condition: condition ?? this.condition,
        threshold: threshold ?? this.threshold,
        windowMinutes: windowMinutes ?? this.windowMinutes,
        isPercent: isPercent ?? this.isPercent,
        isEnabled: isEnabled ?? this.isEnabled,
        repeatMode: repeatMode ?? this.repeatMode,
        cooldownMinutes: cooldownMinutes ?? this.cooldownMinutes,
        lastTriggeredUtc: clearLastTriggered
            ? null
            : (lastTriggeredUtc ?? this.lastTriggeredUtc),
        note: note ?? this.note,
        sourceKey: sourceKey ?? this.sourceKey,
        targetKey: targetKey ?? this.targetKey,
        createdUtc: createdUtc ?? this.createdUtc,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'category': category.name,
        'metric': metric.name,
        'condition': condition.name,
        'threshold': threshold,
        'window_minutes': windowMinutes,
        'is_percent': isPercent ? 1 : 0,
        'is_enabled': isEnabled ? 1 : 0,
        'repeat_mode': repeatMode.name,
        'cooldown_minutes': cooldownMinutes,
        'last_triggered_utc': lastTriggeredUtc?.toIso8601String(),
        'note': note,
        'source_key': sourceKey,
        'target_key': targetKey,
        'created_utc': createdUtc.toIso8601String(),
      };

  Map<String, dynamic> toJson() => {
        'category': category.name,
        'metric': metric.name,
        'condition': condition.name,
        'threshold': threshold,
        'window_minutes': windowMinutes,
        'is_percent': isPercent,
        'is_enabled': isEnabled,
        'repeat_mode': repeatMode.name,
        'cooldown_minutes': cooldownMinutes,
        'last_triggered_utc': lastTriggeredUtc?.toIso8601String(),
        'note': note,
        'source_key': sourceKey,
        'target_key': targetKey,
        'created_utc': createdUtc.toIso8601String(),
      };

  factory AlertRule.fromMap(Map<String, Object?> map) {
    final rawCat = (map['category'] as String?) ?? 'priceTarget';
    final rawMetric = (map['metric'] as String?) ?? 'buyBest';
    final rawCond = (map['condition'] as String?) ?? 'below';
    final rawRepeat = (map['repeat_mode'] as String?) ?? 'once';
    final rawIsPct = map['is_percent'];
    final rawEnabled = map['is_enabled'];
    final rawLast = map['last_triggered_utc'] as String?;
    final rawCreated = (map['created_utc'] as String?) ??
        DateTime.now().toUtc().toIso8601String();

    return AlertRule(
      id: map['id'] as int?,
      category: AlertCategory.values.firstWhere(
        (e) => e.name == rawCat,
        orElse: () => AlertCategory.priceTarget,
      ),
      metric: AlertMetric.values.firstWhere(
        (e) => e.name == rawMetric,
        orElse: () => AlertMetric.buyBest,
      ),
      condition: AlertCondition.values.firstWhere(
        (e) => e.name == rawCond,
        orElse: () => AlertCondition.below,
      ),
      threshold: (map['threshold'] as num?)?.toDouble() ?? 0.0,
      windowMinutes: (map['window_minutes'] as num?)?.toInt() ?? 60,
      isPercent: rawIsPct is bool ? rawIsPct : ((rawIsPct as num?)?.toInt() ?? 0) == 1,
      isEnabled: rawEnabled is bool
          ? rawEnabled
          : ((rawEnabled as num?)?.toInt() ?? 1) == 1,
      repeatMode: AlertRepeatMode.values.firstWhere(
        (e) => e.name == rawRepeat,
        orElse: () => AlertRepeatMode.once,
      ),
      cooldownMinutes: (map['cooldown_minutes'] as num?)?.toInt() ?? 30,
      lastTriggeredUtc:
          rawLast != null ? DateTime.tryParse(rawLast)?.toUtc() : null,
      note: (map['note'] as String?) ?? '',
      sourceKey: (map['source_key'] as String?) ?? '',
      targetKey: (map['target_key'] as String?) ?? '',
      createdUtc:
          DateTime.tryParse(rawCreated)?.toUtc() ?? DateTime.now().toUtc(),
    );
  }
}

class AlertEvent {
  const AlertEvent({
    this.id,
    this.ruleId,
    required this.timestampUtc,
    required this.timestampLibya,
    required this.title,
    required this.body,
    required this.triggeredValue,
    this.wasSilenced = false,
  });

  final int? id;
  final int? ruleId;
  final DateTime timestampUtc;
  final String timestampLibya;
  final String title;
  final String body;
  final double triggeredValue;
  final bool wasSilenced;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'rule_id': ruleId,
        'timestamp_utc': timestampUtc.toIso8601String(),
        'timestamp_libya': timestampLibya,
        'title': title,
        'body': body,
        'triggered_value': triggeredValue,
        'was_silenced': wasSilenced ? 1 : 0,
      };

  factory AlertEvent.fromMap(Map<String, Object?> map) {
    final rawUtc = (map['timestamp_utc'] as String?) ??
        DateTime.now().toUtc().toIso8601String();
    final parsedUtc =
        DateTime.tryParse(rawUtc)?.toUtc() ?? DateTime.now().toUtc();
    final rawSilenced = map['was_silenced'];

    return AlertEvent(
      id: map['id'] as int?,
      ruleId: map['rule_id'] as int?,
      timestampUtc: parsedUtc,
      timestampLibya: (map['timestamp_libya'] as String?) ??
          PriceSnapshot.formatLibyaTime(parsedUtc),
      title: (map['title'] as String?) ?? '',
      body: (map['body'] as String?) ?? '',
      triggeredValue: (map['triggered_value'] as num?)?.toDouble() ?? 0.0,
      wasSilenced: rawSilenced is bool
          ? rawSilenced
          : ((rawSilenced as num?)?.toInt() ?? 0) == 1,
    );
  }
}
