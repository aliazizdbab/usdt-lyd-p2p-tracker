import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/alert_rule.dart';
import '../models/app_settings.dart';
import '../models/lydollar_models.dart';
import '../models/price_snapshot.dart';
import '../services/alert_engine.dart';
import '../services/database_service.dart';
import '../services/live_monitor_bridge.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({
    super.key,
    required this.settings,
    required this.latestSnapshot,
    required this.onSettingsChanged,
    required this.onRulesChanged,
  });

  final AppSettings settings;
  final PriceSnapshot? latestSnapshot;
  final Future<void> Function(AppSettings next) onSettingsChanged;
  final Future<void> Function() onRulesChanged;

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  final DatabaseService _db = DatabaseService.instance;
  late AppSettings _settings;
  List<AlertRule> _rules = const [];
  List<AlertEvent> _events = const [];
  Map<String, double> _libyaRates = const {};
  List<LydollarAssetSummary> _libyaSummaries = const [];
  int _subTab = 0; // 0 = rules, 1 = history
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _settings = widget.settings;
    _reload();
  }

  Future<void> _reload() async {
    final results = await Future.wait([
      _db.getAlertRules(),
      _db.getAlertEvents(limit: 100),
      _db.getAllLydollarAssetSummaries(),
    ]);
    if (!mounted) return;
    final summaries = results[2] as List<LydollarAssetSummary>;
    final rateMap = <String, double>{
      for (final item in summaries) item.assetKey: item.latestPrice,
    };
    setState(() {
      _rules = results[0] as List<AlertRule>;
      _events = results[1] as List<AlertEvent>;
      _libyaSummaries = summaries;
      _libyaRates = rateMap;
      _loading = false;
    });
  }

  Future<void> _updateSettings(AppSettings next) async {
    setState(() => _settings = next);
    await widget.onSettingsChanged(next);
  }

  Future<void> _toggleFastMonitor(bool enabled) async {
    if (enabled) {
      await NotificationService.instance.requestPermission();
      await LiveMonitorBridge.start();
    } else {
      await LiveMonitorBridge.stop();
    }
    await _updateSettings(_settings.copyWith(fastMonitorEnabled: enabled));
  }

  Future<void> _pickQuietHour({required bool isStart}) async {
    final initial = isStart ? _settings.quietStartHour : _settings.quietEndHour;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial, minute: 0),
    );
    if (picked == null) return;
    if (isStart) {
      await _updateSettings(_settings.copyWith(quietStartHour: picked.hour));
    } else {
      await _updateSettings(_settings.copyWith(quietEndHour: picked.hour));
    }
  }

  Future<void> _openAddEditRule({AlertRule? existing}) async {
    final s = AppStrings(isArabic: _settings.isArabic);
    await NotificationService.instance.requestPermission();
    if (!mounted) return;

    final saved = await showModalBottomSheet<AlertRule>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Directionality(
        textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: _AddEditAlertSheet(
          strings: s,
          existing: existing,
          latest: widget.latestSnapshot,
          libyaRates: _libyaRates,
          libyaSummaries: _libyaSummaries,
        ),
      ),
    );
    if (saved == null) return;

    if (saved.id != null) {
      await _db.updateAlertRule(saved);
    } else {
      await _db.insertAlertRule(saved);
    }
    await _reload();
    await widget.onRulesChanged();
  }

  Future<void> _toggleRule(AlertRule rule, bool enabled) async {
    await _db.updateAlertRule(
      rule.copyWith(
        isEnabled: enabled,
        clearLastTriggered: enabled,
      ),
    );
    await _reload();
    await widget.onRulesChanged();
  }

  Future<void> _deleteRule(AlertRule rule) async {
    final s = AppStrings(isArabic: _settings.isArabic);
    if (rule.id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          title: Text(s.deleteAlertConfirmTitle),
          content: Text(s.deleteAlertConfirmBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.sellRed),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.delete),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await _db.deleteAlertRule(rule.id!);
      await _reload();
      await widget.onRulesChanged();
    }
  }

  String _describeRule(AlertRule r, AppStrings s) {
    if (r.category == AlertCategory.pairProximity) {
      final labelA = AlertEngine.anyPriceLabel(r.sourceKey, s.isArabic);
      final labelB = AlertEngine.anyPriceLabel(r.targetKey, s.isArabic);
      final cond = r.condition == AlertCondition.above
          ? s.alertCondFurtherThan
          : s.alertCondCloserThan;
      final unit = r.isPercent ? '%' : ' ${s.lyd}';
      return '$labelA ↔ $labelB • $cond ${r.threshold.toStringAsFixed(2)}$unit';
    }
    final metricStr = switch (r.metric) {
      AlertMetric.buyBest => '${s.txBuy} (${s.bestLabel})',
      AlertMetric.buyAvg => '${s.txBuy} (${s.avg5})',
      AlertMetric.sellBest => '${s.txSell} (${s.bestLabel})',
      AlertMetric.sellAvg => '${s.txSell} (${s.avg5})',
      AlertMetric.spreadLyd => '${s.spread} (${s.lyd})',
      AlertMetric.spreadPercent => '${s.spread} (%)',
      AlertMetric.walletTotalLyd => '${s.walletTotalInOut} (${s.lyd})',
      AlertMetric.walletTotalPercent => '${s.walletTotalInOut} (%)',
      AlertMetric.walletHoldingsLyd => '${s.walletCurrentHoldings} (${s.lyd})',
      AlertMetric.walletHoldingsPercent => '${s.walletCurrentHoldings} (%)',
      AlertMetric.usdCash => s.isArabic ? 'الدولار كاش' : 'USD Cash',
      AlertMetric.usdCheck => s.isArabic ? 'الدولار صكوك' : 'USD Check',
      AlertMetric.checkPremium => s.isArabic ? 'علاوة الصكوك' : 'Check Premium',
      AlertMetric.p2pVsCashSpread =>
        s.isArabic ? 'فارق P2P عن الكاش' : 'P2P vs Cash Spread',
    };
    final opStr = switch (r.condition) {
      AlertCondition.above => '≥',
      AlertCondition.below => '≤',
      AlertCondition.moveUp => '↑ +',
      AlertCondition.moveDown => '↓ -',
      AlertCondition.moveAny => '↕ ±',
    };
    final unit = r.isPercent ? '%' : ' ${s.lyd}';
    final base = '$metricStr $opStr${r.threshold.toStringAsFixed(2)}$unit';
    if (r.category == AlertCategory.volatility) {
      final win = r.windowMinutes < 60
          ? '${r.windowMinutes}m'
          : '${r.windowMinutes ~/ 60}h';
      return '$base ($win)';
    }
    return base;
  }

  Color _catColor(AlertCategory c) {
    switch (c) {
      case AlertCategory.priceTarget:
        return AppColors.buyGreen;
      case AlertCategory.volatility:
        return const Color(0xFF38BDF8);
      case AlertCategory.spread:
        return AppColors.binanceGold;
      case AlertCategory.walletPnl:
        return AppColors.sellRed;
      case AlertCategory.pairProximity:
        return const Color(0xFFA855F7);
    }
  }

  IconData _catIcon(AlertCategory c) {
    switch (c) {
      case AlertCategory.priceTarget:
        return Icons.gps_fixed_rounded;
      case AlertCategory.volatility:
        return Icons.bolt_rounded;
      case AlertCategory.spread:
        return Icons.compare_arrows_rounded;
      case AlertCategory.walletPnl:
        return Icons.account_balance_wallet_rounded;
      case AlertCategory.pairProximity:
        return Icons.join_inner_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(isArabic: _settings.isArabic);
    final activeCount = _rules.where((r) => r.isEnabled).length;
    String fmtHour(int h) => '${h.toString().padLeft(2, '0')}:00';

    return Directionality(
      textDirection: _settings.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Row(
            children: [
              const Icon(
                Icons.notifications_active_rounded,
                color: AppColors.binanceGold,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                s.alertsTitle,
                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
        floatingActionButton: _subTab == 0
            ? FloatingActionButton.extended(
                backgroundColor: AppColors.binanceGold,
                foregroundColor: AppColors.background,
                onPressed: () => _openAddEditRule(),
                icon: const Icon(Icons.add_alert_rounded),
                label: Text(
                  s.addAlert,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              )
            : null,
        body: _loading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.binanceGold),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 90),
                children: [
                  // Controls Card: Fast 1-Min Monitor + Quiet Hours + Test Button
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          activeThumbColor: AppColors.binanceGold,
                          title: Text(
                            s.fastMonitorTitle,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            s.fastMonitorSub,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          value: _settings.fastMonitorEnabled,
                          onChanged: _toggleFastMonitor,
                        ),
                        const Divider(height: 16),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          activeThumbColor: AppColors.binanceGold,
                          title: Text(
                            s.quietHoursTitle,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            s.quietHoursSub,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                          value: _settings.quietHoursEnabled,
                          onChanged: (v) => _updateSettings(
                            _settings.copyWith(quietHoursEnabled: v),
                          ),
                        ),
                        if (_settings.quietHoursEnabled) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _pickQuietHour(isStart: true),
                                  icon: const Icon(Icons.bedtime_rounded, size: 15),
                                  label: Text(
                                    '${s.quietFrom}: ${fmtHour(_settings.quietStartHour)}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _pickQuietHour(isStart: false),
                                  icon: const Icon(Icons.wb_sunny_outlined, size: 15),
                                  label: Text(
                                    '${s.quietTo}: ${fmtHour(_settings.quietEndHour)}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.binanceGold,
                            side: BorderSide(
                              color: AppColors.binanceGold.withValues(alpha: 0.7),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () async {
                            await NotificationService.instance
                                .showTestNotification(isArabic: s.isArabic);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(s.testNotificationSent)),
                              );
                            }
                          },
                          icon: const Icon(Icons.notifications_rounded, size: 17),
                          label: Text(
                            s.testNotificationBtn,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Rules vs History Switcher
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _TabBtn(
                            label: '${s.activeAlertsTab} ($activeCount)',
                            selected: _subTab == 0,
                            onTap: () => setState(() => _subTab = 0),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: _TabBtn(
                            label: '${s.alertHistoryTab} (${_events.length})',
                            selected: _subTab == 1,
                            onTap: () => setState(() => _subTab = 1),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (_subTab == 0) ...[
                    if (_rules.isEmpty)
                      _EmptyState(
                        icon: Icons.notifications_none_rounded,
                        title: s.noAlertsYet,
                        subtitle: s.addFirstAlertHint,
                      )
                    else
                      ..._rules.map((r) {
                        final c = _catColor(r.category);
                        final repeatLabel = r.repeatMode == AlertRepeatMode.once
                            ? s.alertRepeatOnce
                            : '${s.alertRepeatRepeat} (${r.cooldownMinutes}m)';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _openAddEditRule(existing: r),
                            child: Container(
                              padding: const EdgeInsets.all(13),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: r.isEnabled
                                      ? c.withValues(alpha: 0.45)
                                      : AppColors.border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: c.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    child: Icon(_catIcon(r.category), color: c, size: 20),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _describeRule(r, s),
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: r.isEnabled
                                                ? AppColors.textPrimary
                                                : AppColors.textMuted,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          repeatLabel,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                        if (r.note.isNotEmpty)
                                          Text(
                                            r.note,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              color: AppColors.textMuted,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Switch(
                                    value: r.isEnabled,
                                    activeThumbColor: AppColors.binanceGold,
                                    onChanged: (v) => _toggleRule(r, v),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () => _deleteRule(r),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                  ] else ...[
                    if (_events.isNotEmpty)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton.icon(
                          onPressed: () async {
                            await _db.clearAlertEvents();
                            await _reload();
                          },
                          icon: const Icon(
                            Icons.delete_sweep_outlined,
                            size: 17,
                            color: AppColors.sellRed,
                          ),
                          label: Text(
                            s.clearAlertHistory,
                            style: const TextStyle(color: AppColors.sellRed),
                          ),
                        ),
                      ),
                    if (_events.isEmpty)
                      _EmptyState(
                        icon: Icons.history_rounded,
                        title: s.noAlertEventsYet,
                        subtitle: '',
                      )
                    else
                      ..._events.map(
                        (ev) => Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      ev.title,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.binanceGold,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    ev.timestampLibya.length >= 16
                                        ? ev.timestampLibya.substring(5, 16)
                                        : ev.timestampLibya,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                ev.body,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              if (ev.wasSilenced) ...[
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceElevated,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    s.silencedBadge,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _TabBtn extends StatelessWidget {
  const _TabBtn({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.binanceGold : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: selected ? AppColors.background : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 40, color: AppColors.textMuted),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _AddEditAlertSheet extends StatefulWidget {
  const _AddEditAlertSheet({
    required this.strings,
    required this.existing,
    required this.latest,
    this.libyaRates = const {},
    this.libyaSummaries = const [],
  });

  final AppStrings strings;
  final AlertRule? existing;
  final PriceSnapshot? latest;
  final Map<String, double> libyaRates;
  final List<LydollarAssetSummary> libyaSummaries;

  @override
  State<_AddEditAlertSheet> createState() => _AddEditAlertSheetState();
}

class _AddEditAlertSheetState extends State<_AddEditAlertSheet> {
  late AlertCategory _category;
  late AlertMetric _metric;
  late AlertCondition _condition;
  late bool _isPercent;
  late int _windowMinutes;
  late AlertRepeatMode _repeatMode;
  late int _cooldownMinutes;
  late String _sourceKey;
  late String _targetKey;
  late final TextEditingController _thresholdCtrl;
  late final TextEditingController _noteCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _category = ex?.category ?? AlertCategory.priceTarget;
    _metric = ex?.metric ?? AlertMetric.buyBest;
    _condition = ex?.condition ?? AlertCondition.below;
    _isPercent = ex?.isPercent ?? false;
    _windowMinutes = ex?.windowMinutes ?? 60;
    _repeatMode = ex?.repeatMode ?? AlertRepeatMode.once;
    _cooldownMinutes = ex?.cooldownMinutes ?? 30;
    _sourceKey =
        (ex?.sourceKey.isNotEmpty ?? false) ? ex!.sourceKey : 'usd_cash';
    _targetKey =
        (ex?.targetKey.isNotEmpty ?? false) ? ex!.targetKey : 'usd_check';
    _thresholdCtrl = TextEditingController(
      text: ex != null
          ? ex.threshold.toString()
          : (widget.latest != null
              ? widget.latest!.buyBestPrice.toStringAsFixed(2)
              : ''),
    );
    _noteCtrl = TextEditingController(text: ex?.note ?? '');
  }

  @override
  void dispose() {
    _thresholdCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _switchCategory(AlertCategory next) {
    setState(() {
      _category = next;
      switch (next) {
        case AlertCategory.priceTarget:
          _metric = AlertMetric.buyBest;
          _condition = AlertCondition.below;
          _isPercent = false;
        case AlertCategory.volatility:
          _metric = AlertMetric.buyBest;
          _condition = AlertCondition.moveAny;
          _isPercent = true;
          _windowMinutes = 60;
        case AlertCategory.spread:
          _metric = AlertMetric.spreadLyd;
          _condition = AlertCondition.above;
          _isPercent = false;
        case AlertCategory.walletPnl:
          _metric = AlertMetric.walletTotalLyd;
          _condition = AlertCondition.above;
          _isPercent = false;
        case AlertCategory.pairProximity:
          _condition = AlertCondition.below;
          _isPercent = false;
          _thresholdCtrl.text = '0.05';
      }
      _error = null;
    });
  }

  void _submit() {
    final s = widget.strings;
    if (_category == AlertCategory.pairProximity && _sourceKey == _targetKey) {
      setState(() => _error = s.alertSamePriceError);
      return;
    }
    final val =
        double.tryParse(_thresholdCtrl.text.trim().replaceAll(',', '.'));
    if (val == null || (_category != AlertCategory.walletPnl && val <= 0)) {
      setState(() => _error = s.invalidThreshold);
      return;
    }

    AlertMetric resolvedMetric = _metric;
    bool resolvedIsPercent = _isPercent;
    if (_category == AlertCategory.spread) {
      if (_metric == AlertMetric.checkPremium ||
          _metric == AlertMetric.p2pVsCashSpread) {
        resolvedMetric = _metric;
        resolvedIsPercent = false;
      } else {
        resolvedMetric =
            _isPercent ? AlertMetric.spreadPercent : AlertMetric.spreadLyd;
      }
    } else if (_category == AlertCategory.walletPnl) {
      final isTotal = _metric == AlertMetric.walletTotalLyd ||
          _metric == AlertMetric.walletTotalPercent;
      resolvedMetric = isTotal
          ? (_isPercent
              ? AlertMetric.walletTotalPercent
              : AlertMetric.walletTotalLyd)
          : (_isPercent
              ? AlertMetric.walletHoldingsPercent
              : AlertMetric.walletHoldingsLyd);
    }

    final rule = AlertRule(
      id: widget.existing?.id,
      category: _category,
      metric: resolvedMetric,
      condition: _condition,
      threshold: val,
      windowMinutes: _windowMinutes,
      isPercent: resolvedIsPercent,
      isEnabled: widget.existing?.isEnabled ?? true,
      repeatMode: _repeatMode,
      cooldownMinutes: _cooldownMinutes,
      lastTriggeredUtc: widget.existing?.lastTriggeredUtc,
      note: _noteCtrl.text.trim(),
      sourceKey: _category == AlertCategory.pairProximity ? _sourceKey : '',
      targetKey: _category == AlertCategory.pairProximity ? _targetKey : '',
      createdUtc: widget.existing?.createdUtc ?? DateTime.now().toUtc(),
    );
    Navigator.pop(context, rule);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final isLibyaSpread = _category == AlertCategory.spread &&
        (_metric == AlertMetric.checkPremium ||
            _metric == AlertMetric.p2pVsCashSpread);
    final showUnitToggle = _category != AlertCategory.priceTarget && !isLibyaSpread;
    final isVol = _category == AlertCategory.volatility;
    final isProximity = _category == AlertCategory.pairProximity;
    final isPriceOrVol =
        _category == AlertCategory.priceTarget || _category == AlertCategory.volatility;
    final pairItems = _buildPairDropdownItems(s);
    if (!pairItems.any((e) => e.value == _sourceKey) && pairItems.isNotEmpty) {
      _sourceKey = pairItems.first.value!;
    }
    if (!pairItems.any((e) => e.value == _targetKey) && pairItems.length > 1) {
      _targetKey = pairItems[1].value!;
    }
    String? liveDistanceHint;
    if (isProximity && widget.latest != null) {
      final a = AlertEngine.resolveAnyPrice(
        _sourceKey,
        widget.latest!,
        widget.libyaRates,
      );
      final b = AlertEngine.resolveAnyPrice(
        _targetKey,
        widget.latest!,
        widget.libyaRates,
      );
      if (a != null && b != null && a > 0 && b > 0) {
        final d = (a - b).abs();
        final pct = (d / (a < b ? a : b)) * 100.0;
        liveDistanceHint = s.isArabic
            ? 'المسافة الحالية: ${d.toStringAsFixed(2)} د.ل (${pct.toStringAsFixed(2)}%)'
            : 'Current distance: ${d.toStringAsFixed(2)} LYD (${pct.toStringAsFixed(2)}%)';
      }
    }
    double? liveHint;
    if (_metric == AlertMetric.usdCash) {
      liveHint = widget.libyaRates['usd_cash'];
    } else if (_metric == AlertMetric.usdCheck) {
      liveHint = widget.libyaRates['usd_check'];
    } else if (_metric == AlertMetric.checkPremium) {
      liveHint = widget.libyaRates['check_premium'];
    } else if (_metric == AlertMetric.p2pVsCashSpread) {
      final c = widget.libyaRates['usd_cash'];
      final p = widget.latest?.buyBestPrice;
      if (c != null && p != null && c > 0 && p > 0) liveHint = p - c;
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 12,
          bottom: 18 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                widget.existing != null ? s.editAlert : s.addAlert,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              // Category chips
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _catChip(AlertCategory.priceTarget, s.alertCatPrice),
                  _catChip(AlertCategory.volatility, s.alertCatVolatility),
                  _catChip(AlertCategory.spread, s.alertCatSpread),
                  _catChip(AlertCategory.walletPnl, s.alertCatWallet),
                  _catChip(AlertCategory.pairProximity, s.alertCatProximity),
                ],
              ),
              const SizedBox(height: 12),

              if (isProximity) ...[
                DropdownButtonFormField<String>(
                  initialValue: _sourceKey,
                  isExpanded: true,
                  dropdownColor: AppColors.surfaceElevated,
                  decoration: InputDecoration(
                    labelText: s.alertFirstPrice,
                    filled: true,
                    fillColor: AppColors.surfaceElevated,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: pairItems,
                  onChanged: (v) {
                    if (v != null) setState(() => _sourceKey = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _targetKey,
                  isExpanded: true,
                  dropdownColor: AppColors.surfaceElevated,
                  decoration: InputDecoration(
                    labelText: s.alertSecondPrice,
                    filled: true,
                    fillColor: AppColors.surfaceElevated,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: pairItems,
                  onChanged: (v) {
                    if (v != null) setState(() => _targetKey = v);
                  },
                ),
                if (liveDistanceHint != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    liveDistanceHint,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.binanceGold,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
              ] else if (isPriceOrVol) ...[
                Text(
                  s.alertMetric,
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _metricChip(AlertMetric.buyBest, '${s.txBuy} (${s.bestLabel})'),
                    _metricChip(AlertMetric.buyAvg, '${s.txBuy} (${s.avg5})'),
                    _metricChip(AlertMetric.sellBest, '${s.txSell} (${s.bestLabel})'),
                    _metricChip(AlertMetric.sellAvg, '${s.txSell} (${s.avg5})'),
                    if (!isVol) ...[
                      _metricChip(
                        AlertMetric.usdCash,
                        s.isArabic ? 'الدولار كاش' : 'USD Cash',
                      ),
                      _metricChip(
                        AlertMetric.usdCheck,
                        s.isArabic ? 'الدولار صكوك' : 'USD Check',
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
              ] else if (_category == AlertCategory.spread) ...[
                Text(
                  s.alertMetric,
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _metricChip(
                      AlertMetric.spreadLyd,
                      s.isArabic ? 'سبريد P2P' : 'P2P Spread',
                    ),
                    _metricChip(
                      AlertMetric.checkPremium,
                      s.isArabic ? 'علاوة الصكوك' : 'Check Premium',
                    ),
                    _metricChip(
                      AlertMetric.p2pVsCashSpread,
                      s.isArabic ? 'فارق P2P عن الكاش' : 'P2P vs Cash',
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ] else if (_category == AlertCategory.walletPnl) ...[
                Text(
                  s.alertMetric,
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    _metricChip(AlertMetric.walletTotalLyd, s.walletTotalInOut),
                    _metricChip(AlertMetric.walletHoldingsLyd, s.walletCurrentHoldings),
                  ],
                ),
                const SizedBox(height: 10),
              ],

              // Condition selector
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: isVol
                    ? [
                        _condChip(AlertCondition.moveAny, s.alertCondMoveAny),
                        _condChip(AlertCondition.moveUp, s.alertCondMoveUp),
                        _condChip(AlertCondition.moveDown, s.alertCondMoveDown),
                      ]
                    : isProximity
                        ? [
                            _condChip(
                              AlertCondition.below,
                              s.alertCondCloserThan,
                            ),
                            _condChip(
                              AlertCondition.above,
                              s.alertCondFurtherThan,
                            ),
                          ]
                        : [
                            _condChip(AlertCondition.below, s.alertCondBelow),
                            _condChip(AlertCondition.above, s.alertCondAbove),
                          ],
              ),
              const SizedBox(height: 12),

              if (isVol) ...[
                Text(
                  s.alertWindow,
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [15, 60, 240, 1440].map((m) {
                    final label = m < 60 ? '${m}m' : '${m ~/ 60}h';
                    final selected = _windowMinutes == m;
                    return ChoiceChip(
                      label: Text(label),
                      selected: selected,
                      selectedColor: AppColors.binanceGold,
                      labelStyle: TextStyle(
                        color: selected ? AppColors.background : AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) => setState(() => _windowMinutes = m),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
              ],

              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _thresholdCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: InputDecoration(
                        labelText: s.alertThreshold,
                        helperText: isProximity
                            ? liveDistanceHint
                            : (liveHint != null
                                ? (s.isArabic
                                    ? 'السعر الحالي: ${liveHint.toStringAsFixed(2)} د.ل'
                                    : 'Current: ${liveHint.toStringAsFixed(2)} LYD')
                                : null),
                        filled: true,
                        fillColor: AppColors.surfaceElevated,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  if (showUnitToggle) ...[
                    const SizedBox(width: 8),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(value: false, label: Text(s.lyd)),
                        const ButtonSegment(value: true, label: Text('%')),
                      ],
                      selected: {_isPercent},
                      onSelectionChanged: (v) =>
                          setState(() => _isPercent = v.first),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: SegmentedButton<AlertRepeatMode>(
                      segments: [
                        ButtonSegment(
                          value: AlertRepeatMode.once,
                          label: Text(s.alertRepeatOnce),
                        ),
                        ButtonSegment(
                          value: AlertRepeatMode.repeat,
                          label: Text(s.alertRepeatRepeat),
                        ),
                      ],
                      selected: {_repeatMode},
                      onSelectionChanged: (v) =>
                          setState(() => _repeatMode = v.first),
                    ),
                  ),
                ],
              ),
              if (_repeatMode == AlertRepeatMode.repeat) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [5, 15, 30, 60, 180].map((m) {
                    final selected = _cooldownMinutes == m;
                    return ChoiceChip(
                      label: Text('${m}m'),
                      selected: selected,
                      selectedColor: AppColors.binanceGold,
                      labelStyle: TextStyle(
                        color: selected ? AppColors.background : AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) => setState(() => _cooldownMinutes = m),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _noteCtrl,
                decoration: InputDecoration(
                  labelText: s.noteOptional,
                  filled: true,
                  fillColor: AppColors.surfaceElevated,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.sellRed, fontSize: 12),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.binanceGold,
                  foregroundColor: AppColors.background,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _submit,
                icon: const Icon(Icons.check_rounded),
                label: Text(
                  s.saveAlert,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<DropdownMenuItem<String>> _buildPairDropdownItems(AppStrings s) {
    final seen = <String>{};
    final items = <DropdownMenuItem<String>>[];
    void addItem(String key, String label, double? liveVal) {
      if (seen.contains(key)) return;
      seen.add(key);
      final valStr = liveVal != null && liveVal > 0
          ? ' (${liveVal.toStringAsFixed(liveVal >= 100 ? 0 : 2)})'
          : '';
      items.add(
        DropdownMenuItem<String>(
          value: key,
          child: Text(
            '$label$valStr',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13),
          ),
        ),
      );
    }

    const p2pKeys = [
      'p2p_buy',
      'p2p_sell',
      'p2p_buy_avg',
      'p2p_sell_avg',
    ];
    for (final k in p2pKeys) {
      final v = widget.latest != null
          ? AlertEngine.resolveAnyPrice(k, widget.latest!, widget.libyaRates)
          : null;
      addItem(k, AlertEngine.anyPriceLabel(k, s.isArabic), v);
    }
    for (final item in widget.libyaSummaries) {
      addItem(
        item.assetKey,
        item.labelFor(isArabic: s.isArabic),
        item.latestPrice,
      );
    }
    // Ensure default keys exist even before first Libya sync
    addItem('usd_cash', AlertEngine.anyPriceLabel('usd_cash', s.isArabic), widget.libyaRates['usd_cash']);
    addItem('usd_check', AlertEngine.anyPriceLabel('usd_check', s.isArabic), widget.libyaRates['usd_check']);
    addItem('cbl_sell', AlertEngine.anyPriceLabel('cbl_sell', s.isArabic), widget.libyaRates['cbl_sell']);
    return items;
  }

  Widget _catChip(AlertCategory c, String label) {
    final selected = _category == c;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.binanceGold,
      labelStyle: TextStyle(
        fontSize: 11.5,
        color: selected ? AppColors.background : AppColors.textPrimary,
        fontWeight: FontWeight.w700,
      ),
      onSelected: (_) => _switchCategory(c),
    );
  }

  Widget _metricChip(AlertMetric m, String label) {
    final isWalletMatch = _category == AlertCategory.walletPnl &&
        ((m == AlertMetric.walletTotalLyd &&
                (_metric == AlertMetric.walletTotalLyd ||
                    _metric == AlertMetric.walletTotalPercent)) ||
            (m == AlertMetric.walletHoldingsLyd &&
                (_metric == AlertMetric.walletHoldingsLyd ||
                    _metric == AlertMetric.walletHoldingsPercent)));
    final selected = _metric == m || isWalletMatch;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.binanceGold.withValues(alpha: 0.25),
      labelStyle: TextStyle(
        fontSize: 11.5,
        color: selected ? AppColors.binanceGold : AppColors.textSecondary,
        fontWeight: FontWeight.w700,
      ),
      onSelected: (_) => setState(() => _metric = m),
    );
  }

  Widget _condChip(AlertCondition c, String label) {
    final selected = _condition == c;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.binanceGold.withValues(alpha: 0.25),
      labelStyle: TextStyle(
        fontSize: 11.5,
        color: selected ? AppColors.binanceGold : AppColors.textSecondary,
        fontWeight: FontWeight.w700,
      ),
      onSelected: (_) => setState(() => _condition = c),
    );
  }
}
