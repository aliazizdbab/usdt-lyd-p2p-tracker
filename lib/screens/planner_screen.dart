import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/alert_rule.dart';
import '../models/lydollar_models.dart';
import '../models/price_snapshot.dart';
import '../models/saved_plan.dart';
import '../models/wallet_transaction.dart';
import '../services/database_service.dart';
import '../services/notification_service.dart';
import '../services/pdf_report_service.dart';
import '../services/planner_calculator.dart';
import '../services/wallet_calculator.dart';
import '../theme/app_theme.dart';

class PlannerScreen extends StatefulWidget {
  const PlannerScreen({
    super.key,
    required this.strings,
    required this.transactions,
    required this.latestSnapshot,
    required this.onAlertsOrPlansChanged,
    this.libyaSummaries = const [],
  });

  final AppStrings strings;
  final List<WalletTransaction> transactions;
  final PriceSnapshot? latestSnapshot;
  final Future<void> Function() onAlertsOrPlansChanged;
  final List<LydollarAssetSummary> libyaSummaries;

  @override
  State<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends State<PlannerScreen> {
  final DatabaseService _db = DatabaseService.instance;

  PlanSourceMode _sourceMode = PlanSourceMode.autoWallet;
  PlanType _planType = PlanType.dcaBuy;
  DcaWeightMode _dcaWeightMode = DcaWeightMode.pyramid;
  int _dcaStepsCount = 4;
  int _savedPlansCount = 0;
  bool _busyPdf = false;
  bool _showTargetAvg = false;

  // Common controllers
  late final TextEditingController _titleCtrl;
  late final TextEditingController _manualUsdtCtrl;
  late final TextEditingController _manualAvgCtrl;
  late final TextEditingController _manualInCtrl;
  late final TextEditingController _feePctCtrl;

  // DCA controllers
  late final TextEditingController _budgetCtrl;
  late final TextEditingController _dcaStartPriceCtrl;
  late final TextEditingController _dcaDropPctCtrl;
  late final TextEditingController _targetBuyPriceCtrl;
  late final TextEditingController _desiredAvgCtrl;

  // Take-Profit Ladder (4 editable tiers)
  late final List<TextEditingController> _tpPctCtrls;
  late final List<TextEditingController> _tpPriceCtrls;

  // Capital & Risk controllers
  late final TextEditingController _totalCapCtrl;
  double _corePct = 40;
  double _activePct = 35;
  double _dipPct = 25;
  double _stopLossRiskPct = 5;
  late final TextEditingController _desiredProfitCtrl;
  late final TextEditingController _capTargetSellCtrl;

  // Scenario simulator
  double _simPrice = 11.75;
  bool _simPriceInitialized = false;

  // Cash / Check / USDT Arbitrage
  ArbitragePair _arbPair = ArbitragePair.cashVsCheck;
  late final TextEditingController _arbAmountCtrl;
  late final TextEditingController _arbRateACtrl;
  late final TextEditingController _arbRateBCtrl;

  @override
  void initState() {
    super.initState();
    final buy = widget.latestSnapshot?.buyBestPrice ?? 11.80;
    final sell = widget.latestSnapshot?.sellBestPrice ?? 11.72;

    _titleCtrl = TextEditingController();
    _manualUsdtCtrl = TextEditingController(text: '500');
    _manualAvgCtrl = TextEditingController(text: buy.toStringAsFixed(2));
    _manualInCtrl = TextEditingController(
      text: (500 * buy).toStringAsFixed(0),
    );
    _feePctCtrl = TextEditingController(text: '0.0');

    _budgetCtrl = TextEditingController(text: '5000');
    _dcaStartPriceCtrl = TextEditingController(text: buy.toStringAsFixed(2));
    _dcaDropPctCtrl = TextEditingController(text: '2.0');
    _targetBuyPriceCtrl =
        TextEditingController(text: (buy * 0.96).toStringAsFixed(2));
    _desiredAvgCtrl =
        TextEditingController(text: (buy * 0.98).toStringAsFixed(2));

    _tpPctCtrls = [
      TextEditingController(text: '25'),
      TextEditingController(text: '25'),
      TextEditingController(text: '25'),
      TextEditingController(text: '25'),
    ];
    _tpPriceCtrls = [
      TextEditingController(text: (sell * 1.03).toStringAsFixed(2)),
      TextEditingController(text: (sell * 1.06).toStringAsFixed(2)),
      TextEditingController(text: (sell * 1.10).toStringAsFixed(2)),
      TextEditingController(text: (sell * 1.15).toStringAsFixed(2)),
    ];

    _totalCapCtrl = TextEditingController(text: '10000');
    _desiredProfitCtrl = TextEditingController(text: '500');
    _capTargetSellCtrl =
        TextEditingController(text: (buy * 1.05).toStringAsFixed(2));

    if (sell > 0) {
      _simPrice = sell;
      _simPriceInitialized = true;
    }

    _arbAmountCtrl = TextEditingController(text: '1000');
    _arbRateACtrl = TextEditingController(
      text: (_findLibyaRate('usd_cash') ?? sell).toStringAsFixed(2),
    );
    _arbRateBCtrl = TextEditingController(
      text: (_findLibyaRate('usd_check') ?? buy).toStringAsFixed(2),
    );

    _refreshSavedCount();
  }

  double? _findLibyaRate(String key) {
    for (final s in widget.libyaSummaries) {
      if (s.assetKey == key) return s.latestPrice;
    }
    return null;
  }

  void _syncArbAutoRates() {
    final cash = _findLibyaRate('usd_cash');
    final check = _findLibyaRate('usd_check');
    final p2pBuy = widget.latestSnapshot?.buyBestPrice;
    switch (_arbPair) {
      case ArbitragePair.cashVsCheck:
        if (cash != null) _arbRateACtrl.text = cash.toStringAsFixed(2);
        if (check != null) _arbRateBCtrl.text = check.toStringAsFixed(2);
      case ArbitragePair.cashVsUsdt:
        if (cash != null) _arbRateACtrl.text = cash.toStringAsFixed(2);
        if (p2pBuy != null && p2pBuy > 0) {
          _arbRateBCtrl.text = p2pBuy.toStringAsFixed(2);
        }
      case ArbitragePair.checkVsUsdt:
        if (check != null) _arbRateACtrl.text = check.toStringAsFixed(2);
        if (p2pBuy != null && p2pBuy > 0) {
          _arbRateBCtrl.text = p2pBuy.toStringAsFixed(2);
        }
    }
  }

  @override
  void didUpdateWidget(covariant PlannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_simPriceInitialized && (widget.latestSnapshot?.sellBestPrice ?? 0) > 0) {
      _simPrice = widget.latestSnapshot!.sellBestPrice;
      _simPriceInitialized = true;
    }
  }

  @override
  void dispose() {
    for (final c in [
      _titleCtrl,
      _manualUsdtCtrl,
      _manualAvgCtrl,
      _manualInCtrl,
      _feePctCtrl,
      _budgetCtrl,
      _dcaStartPriceCtrl,
      _dcaDropPctCtrl,
      _targetBuyPriceCtrl,
      _desiredAvgCtrl,
      _totalCapCtrl,
      _desiredProfitCtrl,
      _capTargetSellCtrl,
      _arbAmountCtrl,
      _arbRateACtrl,
      _arbRateBCtrl,
      ..._tpPctCtrls,
      ..._tpPriceCtrls,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _refreshSavedCount() async {
    final list = await _db.getSavedPlans();
    if (mounted) {
      setState(() => _savedPlansCount = list.length);
    }
  }

  double _num(TextEditingController c, [double fallback = 0]) {
    final v = double.tryParse(c.text.trim().replaceAll(',', '.'));
    return v ?? fallback;
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  ({double usdt, double avg, double totalIn, double totalOut, double holdCost})
      _effectivePosition(WalletSummary wallet) {
    if (_sourceMode == PlanSourceMode.autoWallet) {
      return (
        usdt: wallet.currentUsdt,
        avg: wallet.avgCostLyd,
        totalIn: wallet.totalInLyd,
        totalOut: wallet.totalOutLyd,
        holdCost: wallet.holdingCostLyd,
      );
    }
    final usdt = math.max(0.0, _num(_manualUsdtCtrl));
    final avg = math.max(0.0, _num(_manualAvgCtrl));
    final cost = usdt * avg;
    final totalIn = math.max(cost, _num(_manualInCtrl, cost));
    return (
      usdt: usdt,
      avg: avg,
      totalIn: totalIn,
      totalOut: 0.0,
      holdCost: cost,
    );
  }

  void _applyTpPreset(String preset, double basePrice) {
    final safeBase = basePrice > 0 ? basePrice : 11.75;
    setState(() {
      if (preset == 'conservative') {
        _setTpRow(0, 40, safeBase * 1.02);
        _setTpRow(1, 30, safeBase * 1.04);
        _setTpRow(2, 20, safeBase * 1.07);
        _setTpRow(3, 10, safeBase * 1.10);
      } else if (preset == 'balanced') {
        _setTpRow(0, 25, safeBase * 1.03);
        _setTpRow(1, 25, safeBase * 1.06);
        _setTpRow(2, 25, safeBase * 1.10);
        _setTpRow(3, 25, safeBase * 1.15);
      } else {
        _setTpRow(0, 15, safeBase * 1.05);
        _setTpRow(1, 20, safeBase * 1.10);
        _setTpRow(2, 25, safeBase * 1.18);
        _setTpRow(3, 40, safeBase * 1.25);
      }
    });
  }

  void _setTpRow(int i, double pct, double price) {
    _tpPctCtrls[i].text = pct.toStringAsFixed(0);
    _tpPriceCtrls[i].text = price.toStringAsFixed(2);
  }

  Map<String, dynamic> _serializeConfig() => {
        'feePct': _feePctCtrl.text,
        'manualUsdt': _manualUsdtCtrl.text,
        'manualAvg': _manualAvgCtrl.text,
        'manualIn': _manualInCtrl.text,
        'budget': _budgetCtrl.text,
        'dcaStart': _dcaStartPriceCtrl.text,
        'dcaDrop': _dcaDropPctCtrl.text,
        'dcaSteps': _dcaStepsCount,
        'dcaWeight': _dcaWeightMode.name,
        'tpPct': _tpPctCtrls.map((c) => c.text).toList(),
        'tpPrice': _tpPriceCtrls.map((c) => c.text).toList(),
        'totalCap': _totalCapCtrl.text,
        'corePct': _corePct,
        'activePct': _activePct,
        'dipPct': _dipPct,
        'stopLossRiskPct': _stopLossRiskPct,
        'desiredProfit': _desiredProfitCtrl.text,
        'capTargetSell': _capTargetSellCtrl.text,
        'simPrice': _simPrice,
      };

  void _loadPlan(SavedPlan plan) {
    try {
      final cfg = jsonDecode(plan.configJson) as Map<String, dynamic>;
      setState(() {
        _titleCtrl.text = plan.title;
        _planType = plan.planType;
        _sourceMode = plan.sourceMode;
        if (cfg['feePct'] != null) _feePctCtrl.text = '${cfg['feePct']}';
        if (cfg['manualUsdt'] != null) _manualUsdtCtrl.text = '${cfg['manualUsdt']}';
        if (cfg['manualAvg'] != null) _manualAvgCtrl.text = '${cfg['manualAvg']}';
        if (cfg['manualIn'] != null) _manualInCtrl.text = '${cfg['manualIn']}';
        if (cfg['budget'] != null) _budgetCtrl.text = '${cfg['budget']}';
        if (cfg['dcaStart'] != null) _dcaStartPriceCtrl.text = '${cfg['dcaStart']}';
        if (cfg['dcaDrop'] != null) _dcaDropPctCtrl.text = '${cfg['dcaDrop']}';
        if (cfg['dcaSteps'] is num) _dcaStepsCount = (cfg['dcaSteps'] as num).toInt().clamp(2, 8);
        if (cfg['dcaWeight'] is String) {
          _dcaWeightMode = cfg['dcaWeight'] == 'equal'
              ? DcaWeightMode.equal
              : DcaWeightMode.pyramid;
        }
        if (cfg['tpPct'] is List) {
          final l = cfg['tpPct'] as List;
          for (var i = 0; i < _tpPctCtrls.length && i < l.length; i++) {
            _tpPctCtrls[i].text = '${l[i]}';
          }
        }
        if (cfg['tpPrice'] is List) {
          final l = cfg['tpPrice'] as List;
          for (var i = 0; i < _tpPriceCtrls.length && i < l.length; i++) {
            _tpPriceCtrls[i].text = '${l[i]}';
          }
        }
        if (cfg['totalCap'] != null) _totalCapCtrl.text = '${cfg['totalCap']}';
        if (cfg['corePct'] is num) _corePct = (cfg['corePct'] as num).toDouble();
        if (cfg['activePct'] is num) _activePct = (cfg['activePct'] as num).toDouble();
        if (cfg['dipPct'] is num) _dipPct = (cfg['dipPct'] as num).toDouble();
        if (cfg['stopLossRiskPct'] is num) {
          _stopLossRiskPct = (cfg['stopLossRiskPct'] as num).toDouble();
        }
        if (cfg['desiredProfit'] != null) {
          _desiredProfitCtrl.text = '${cfg['desiredProfit']}';
        }
        if (cfg['capTargetSell'] != null) {
          _capTargetSellCtrl.text = '${cfg['capTargetSell']}';
        }
        if (cfg['simPrice'] is num) {
          _simPrice = (cfg['simPrice'] as num).toDouble();
        }
      });
      _snack(widget.strings.planLoadedMsg);
    } catch (e) {
      _snack('$e');
    }
  }

  Future<void> _saveCurrentPlan(String summaryText) async {
    final s = widget.strings;
    final now = DateTime.now().toUtc();
    final defaultTitle = _strategyLabel(_planType, s);
    final title = _titleCtrl.text.trim().isNotEmpty
        ? _titleCtrl.text.trim()
        : '$defaultTitle (${PriceSnapshot.formatLibyaTime(now).substring(5, 16)})';

    await _db.insertSavedPlan(
      SavedPlan(
        title: title,
        planType: _planType,
        sourceMode: _sourceMode,
        configJson: jsonEncode(_serializeConfig()),
        summaryText: summaryText,
        createdUtc: now,
        updatedUtc: now,
      ),
    );
    await _refreshSavedCount();
    await widget.onAlertsOrPlansChanged();
    _snack(s.planSavedMsg);
  }

  Future<void> _openSavedPlansSheet() async {
    final s = widget.strings;
    final plans = await _db.getSavedPlans();
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                const SizedBox(height: 14),
                Text(
                  '${s.savedPlansBtn} (${plans.length})',
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                if (plans.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        s.noSavedPlans,
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: plans.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final p = plans[idx];
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            Navigator.pop(ctx);
                            _loadPlan(p);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.bookmark_rounded,
                                  color: AppColors.binanceGold,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      Text(
                                        '${_strategyLabel(p.planType, s)} • ${p.sourceMode == PlanSourceMode.autoWallet ? s.sourceAutoWallet : s.sourceManualExternal}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                      if (p.summaryText.isNotEmpty)
                                        Text(
                                          p.summaryText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            color: AppColors.binanceGold,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    color: AppColors.sellRed,
                                    size: 19,
                                  ),
                                  onPressed: () async {
                                    if (p.id != null) {
                                      await _db.deleteSavedPlan(p.id!);
                                    }
                                    await _refreshSavedCount();
                                    await widget.onAlertsOrPlansChanged();
                                    if (ctx.mounted) Navigator.pop(ctx);
                                  },
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _convertDcaToAlerts(DcaPlanResult res) async {
    final s = widget.strings;
    if (res.steps.isEmpty) return;
    await NotificationService.instance.requestPermission();
    final now = DateTime.now().toUtc();
    final planName = _titleCtrl.text.trim().isNotEmpty
        ? _titleCtrl.text.trim()
        : s.toolDca;

    for (final step in res.steps) {
      await _db.insertAlertRule(
        AlertRule(
          category: AlertCategory.priceTarget,
          metric: AlertMetric.buyBest,
          condition: AlertCondition.below,
          threshold: double.parse(step.priceLyd.toStringAsFixed(2)),
          repeatMode: AlertRepeatMode.once,
          note: '$planName #${step.stepIndex} (${step.lydToSpend.toStringAsFixed(0)} ${s.lyd})',
          createdUtc: now,
        ),
      );
    }
    await widget.onAlertsOrPlansChanged();
    _snack(s.alertsCreatedMsg(res.steps.length));
  }

  Future<void> _convertTpToAlerts(TakeProfitPlanResult res) async {
    final s = widget.strings;
    final activeRows = res.rows.where((r) => r.usdtToSell > 0 && r.targetSellPriceLyd > 0).toList();
    if (activeRows.isEmpty) return;
    await NotificationService.instance.requestPermission();
    final now = DateTime.now().toUtc();
    final planName = _titleCtrl.text.trim().isNotEmpty
        ? _titleCtrl.text.trim()
        : s.toolTakeProfit;

    for (final row in activeRows) {
      await _db.insertAlertRule(
        AlertRule(
          category: AlertCategory.priceTarget,
          metric: AlertMetric.sellBest,
          condition: AlertCondition.above,
          threshold: double.parse(row.targetSellPriceLyd.toStringAsFixed(2)),
          repeatMode: AlertRepeatMode.once,
          note: '$planName #${row.tierIndex} (${row.usdtToSell.toStringAsFixed(2)} USDT)',
          createdUtc: now,
        ),
      );
    }
    await widget.onAlertsOrPlansChanged();
    _snack(s.alertsCreatedMsg(activeRows.length));
  }

  Future<void> _exportPdf(PlanPdfData data, {required bool share}) async {
    if (_busyPdf) return;
    setState(() => _busyPdf = true);
    try {
      if (share) {
        await PdfReportService.sharePlanPdf(
          isArabic: widget.strings.isArabic,
          data: data,
        );
      } else {
        await PdfReportService.printPlanPdf(
          isArabic: widget.strings.isArabic,
          data: data,
        );
      }
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busyPdf = false);
    }
  }

  String _strategyLabel(PlanType t, AppStrings s) => switch (t) {
        PlanType.dcaBuy => s.toolDca,
        PlanType.takeProfitLadder => s.toolTakeProfit,
        PlanType.capitalRisk => s.toolCapital,
        PlanType.scenarioSim => s.toolSimulator,
        PlanType.arbitrage => s.toolArbitrage,
      };

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final liveBuy = widget.latestSnapshot?.buyBestPrice ?? 0.0;
    final liveSell = widget.latestSnapshot?.sellBestPrice ?? 0.0;
    final liveSpread = widget.latestSnapshot?.spread ?? 0.0;
    final wallet = WalletCalculator.calculate(widget.transactions, liveSell);
    final pos = _effectivePosition(wallet);
    final feePct = _num(_feePctCtrl);

    final sourceLabel = _sourceMode == PlanSourceMode.autoWallet
        ? s.sourceAutoWallet
        : s.sourceManualExternal;
    final titleText = _titleCtrl.text.trim().isNotEmpty
        ? _titleCtrl.text.trim()
        : '${_strategyLabel(_planType, s)} • USDT/LYD';

    // Compute active plan result + PDF payload
    DcaPlanResult? dcaRes;
    TakeProfitPlanResult? tpRes;
    CapitalRiskResult? capRes;
    ScenarioSimResult? simRes;
    ArbitrageResult? arbRes;
    late PlanPdfData pdfData;
    late String summaryText;
    VoidCallback? convertAlertsAction;

    switch (_planType) {
      case PlanType.dcaBuy:
        dcaRes = PlannerCalculator.calculateDca(
          existingUsdt: pos.usdt,
          existingAvgCostLyd: pos.avg,
          budgetLyd: _num(_budgetCtrl),
          startPriceLyd: _num(_dcaStartPriceCtrl, liveBuy),
          stepDropPercent: _num(_dcaDropPctCtrl),
          stepsCount: _dcaStepsCount,
          weightMode: _dcaWeightMode,
          feePercent: feePct,
          liveSpreadLyd: liveSpread,
        );
        summaryText =
            '${s.newAvgCostLabel}: ${dcaRes.finalAvgCostLyd.toStringAsFixed(2)} ${s.lyd} • ${dcaRes.finalTotalUsdt.toStringAsFixed(1)} USDT';
        convertAlertsAction =
            dcaRes.steps.isNotEmpty ? () => _convertDcaToAlerts(dcaRes!) : null;
        pdfData = PlanPdfData(
          title: titleText,
          strategyLabel: s.toolDca,
          sourceModeLabel: sourceLabel,
          kpis: [
            PlanKpiItem(
              label: s.budgetLydLabel,
              value: '${dcaRes.totalBudgetLyd.toStringAsFixed(2)} ${s.lyd}',
            ),
            PlanKpiItem(
              label: s.finalUsdtLabel,
              value: '${dcaRes.finalTotalUsdt.toStringAsFixed(2)} USDT',
            ),
            PlanKpiItem(
              label: s.newAvgCostLabel,
              value: '${dcaRes.finalAvgCostLyd.toStringAsFixed(2)} ${s.lyd}',
              sub:
                  '${s.costImprovementLabel}: ${dcaRes.avgCostImprovementPercent.toStringAsFixed(2)}%',
              isPositive: dcaRes.avgCostImprovementPercent >= 0,
            ),
            PlanKpiItem(
              label: s.breakEvenPriceLabel,
              value: '${dcaRes.breakEvenSellPriceLyd.toStringAsFixed(2)} ${s.lyd}',
            ),
          ],
          tableTitle: s.dcaStepsTableTitle,
          headers: [
            '#',
            s.isArabic ? 'السعر' : 'Price',
            '%',
            s.isArabic ? 'المبلغ (د.ل)' : 'LYD',
            'USDT',
            s.isArabic ? 'المتوسط الجديد' : 'New Avg',
          ],
          rows: dcaRes.steps
              .map(
                (r) => [
                  '${r.stepIndex}',
                  r.priceLyd.toStringAsFixed(2),
                  '${r.weightPercent.toStringAsFixed(1)}%',
                  r.lydToSpend.toStringAsFixed(1),
                  r.usdtBought.toStringAsFixed(2),
                  r.newAvgCostLyd.toStringAsFixed(2),
                ],
              )
              .toList(),
        );

      case PlanType.takeProfitLadder:
        final tiers = List.generate(
          4,
          (i) => TakeProfitTierInput(
            percentToSell: _num(_tpPctCtrls[i]),
            targetSellPriceLyd: _num(_tpPriceCtrls[i]),
          ),
        );
        tpRes = PlannerCalculator.calculateTakeProfitLadder(
          holdingUsdt: pos.usdt,
          avgCostLyd: pos.avg,
          tiers: tiers,
          feePercent: feePct,
        );
        summaryText =
            '${s.expectedProfitLabel}: ${tpRes.totalProfitLyd >= 0 ? '+' : ''}${tpRes.totalProfitLyd.toStringAsFixed(1)} ${s.lyd}';
        convertAlertsAction = tpRes.rows.any((r) => r.usdtToSell > 0)
            ? () => _convertTpToAlerts(tpRes!)
            : null;
        pdfData = PlanPdfData(
          title: titleText,
          strategyLabel: s.toolTakeProfit,
          sourceModeLabel: sourceLabel,
          kpis: [
            PlanKpiItem(
              label: s.currentBalance,
              value: '${pos.usdt.toStringAsFixed(2)} USDT',
            ),
            PlanKpiItem(
              label: s.expectedProfitLabel,
              value:
                  '${tpRes.totalProfitLyd >= 0 ? '+' : ''}${tpRes.totalProfitLyd.toStringAsFixed(2)} ${s.lyd}',
              sub: '${tpRes.totalProfitPercent.toStringAsFixed(2)}%',
              isPositive: tpRes.totalProfitLyd >= 0,
            ),
            PlanKpiItem(
              label: s.houseMoneyLabel,
              value: '${tpRes.houseMoneyUsdt.toStringAsFixed(2)} USDT',
            ),
          ],
          tableTitle: s.tpTableTitle,
          headers: [
            '#',
            '%',
            s.isArabic ? 'السعر المستهدف' : 'Target',
            'USDT',
            s.isArabic ? 'صافي د.ل' : 'Net LYD',
            s.isArabic ? 'الربح' : 'Profit',
            s.isArabic ? 'المتبقي' : 'Left',
          ],
          rows: tpRes.rows
              .map(
                (r) => [
                  '${r.tierIndex}${r.capitalRecoveredHere ? ' ★' : ''}',
                  '${r.percentToSell.toStringAsFixed(0)}%',
                  r.targetSellPriceLyd.toStringAsFixed(2),
                  r.usdtToSell.toStringAsFixed(2),
                  r.netLyd.toStringAsFixed(1),
                  '${r.profitLyd >= 0 ? '+' : ''}${r.profitLyd.toStringAsFixed(1)}',
                  r.remainingUsdt.toStringAsFixed(2),
                ],
              )
              .toList(),
        );

      case PlanType.capitalRisk:
        final capLyd = _num(_totalCapCtrl);
        capRes = PlannerCalculator.calculateCapitalRisk(
          totalCapitalLyd: capLyd,
          buyPriceLyd: liveBuy > 0 ? liveBuy : _num(_dcaStartPriceCtrl, 11.8),
          sellPriceLyd: liveSell > 0 ? liveSell : _num(_dcaStartPriceCtrl, 11.7),
          feePercent: feePct,
          corePct: _corePct,
          activePct: _activePct,
          dipReservePct: _dipPct,
          stopLossRiskPct: _stopLossRiskPct,
          desiredProfitLyd: _num(_desiredProfitCtrl),
          targetSellPriceLyd: _num(_capTargetSellCtrl),
        );
        summaryText =
            '${s.breakEvenPriceLabel}: ${capRes.trueBreakEvenSellLyd.toStringAsFixed(2)} ${s.lyd}';
        pdfData = PlanPdfData(
          title: titleText,
          strategyLabel: s.toolCapital,
          sourceModeLabel: sourceLabel,
          kpis: [
            PlanKpiItem(
              label: s.totalCapitalLabel,
              value: '${capLyd.toStringAsFixed(0)} ${s.lyd}',
            ),
            PlanKpiItem(
              label: s.breakEvenPriceLabel,
              value: '${capRes.trueBreakEvenSellLyd.toStringAsFixed(2)} ${s.lyd}',
            ),
            PlanKpiItem(
              label: s.maxRiskAmountLabel,
              value: '${capRes.maxRiskLyd.toStringAsFixed(1)} ${s.lyd}',
              isPositive: false,
            ),
          ],
          tableTitle: s.toolCapital,
          headers: [
            s.isArabic ? 'المحفظة / البند' : 'Bucket',
            '%',
            s.isArabic ? 'المبلغ (د.ل)' : 'LYD',
            'USDT',
          ],
          rows: [
            [
              s.bucketCore,
              '${_corePct.toStringAsFixed(0)}%',
              capRes.coreLyd.toStringAsFixed(1),
              capRes.coreUsdt.toStringAsFixed(2),
            ],
            [
              s.bucketActive,
              '${_activePct.toStringAsFixed(0)}%',
              capRes.activeLyd.toStringAsFixed(1),
              capRes.activeUsdt.toStringAsFixed(2),
            ],
            [
              s.bucketDip,
              '${_dipPct.toStringAsFixed(0)}%',
              capRes.dipReserveLyd.toStringAsFixed(1),
              capRes.dipReserveUsdt.toStringAsFixed(2),
            ],
          ],
        );

      case PlanType.scenarioSim:
        final refPrice = liveSell > 0 ? liveSell : (pos.avg > 0 ? pos.avg : 11.75);
        simRes = PlannerCalculator.calculateScenario(
          currentUsdt: pos.usdt,
          holdingCostLyd: pos.holdCost,
          totalInLyd: pos.totalIn,
          totalOutLyd: pos.totalOut,
          referencePriceLyd: refPrice,
          simulatedPriceLyd: _simPrice,
        );
        summaryText =
            '@ ${_simPrice.toStringAsFixed(2)}: ${simRes.selected.holdingsPnlLyd >= 0 ? '+' : ''}${simRes.selected.holdingsPnlLyd.toStringAsFixed(1)} ${s.lyd}';
        pdfData = PlanPdfData(
          title: titleText,
          strategyLabel: s.toolSimulator,
          sourceModeLabel: sourceLabel,
          kpis: [
            PlanKpiItem(
              label: s.simulatedPriceLabel,
              value: '${_simPrice.toStringAsFixed(2)} ${s.lyd}',
            ),
            PlanKpiItem(
              label: s.marketValue,
              value: '${simRes.selected.holdingsValueLyd.toStringAsFixed(2)} ${s.lyd}',
            ),
            PlanKpiItem(
              label: s.unrealizedPnl,
              value:
                  '${simRes.selected.holdingsPnlLyd >= 0 ? '+' : ''}${simRes.selected.holdingsPnlLyd.toStringAsFixed(2)} ${s.lyd}',
              sub: '${simRes.selected.holdingsPnlPercent.toStringAsFixed(2)}%',
              isPositive: simRes.selected.holdingsPnlLyd >= 0,
            ),
          ],
          tableTitle: s.scenarioTableTitle,
          headers: [
            '%',
            s.isArabic ? 'السعر (د.ل)' : 'Price',
            s.isArabic ? 'القيمة (د.ل)' : 'Value',
            s.isArabic ? 'ربح الموجود' : 'Hold P&L',
            s.isArabic ? 'إجمالي الربح' : 'Total P&L',
          ],
          rows: simRes.table
              .map(
                (p) => [
                  '${p.changePercent >= 0 ? '+' : ''}${p.changePercent.toStringAsFixed(0)}%',
                  p.priceLyd.toStringAsFixed(2),
                  p.holdingsValueLyd.toStringAsFixed(1),
                  '${p.holdingsPnlLyd >= 0 ? '+' : ''}${p.holdingsPnlLyd.toStringAsFixed(1)}',
                  '${p.totalNetPnlLyd >= 0 ? '+' : ''}${p.totalNetPnlLyd.toStringAsFixed(1)}',
                ],
              )
              .toList(),
        );

      case PlanType.arbitrage:
        final liveCash = _findLibyaRate('usd_cash') ?? liveSell;
        final liveCheck = _findLibyaRate('usd_check') ?? liveBuy;
        final liveP2p = liveBuy > 0 ? liveBuy : liveCash;
        final double autoA;
        final double autoB;
        switch (_arbPair) {
          case ArbitragePair.cashVsCheck:
            autoA = liveCash;
            autoB = liveCheck;
          case ArbitragePair.cashVsUsdt:
            autoA = liveCash;
            autoB = liveP2p;
          case ArbitragePair.checkVsUsdt:
            autoA = liveCheck;
            autoB = liveP2p;
        }
        final useAuto = _sourceMode == PlanSourceMode.autoWallet;
        final rateA = useAuto ? autoA : _num(_arbRateACtrl, autoA);
        final rateB = useAuto ? autoB : _num(_arbRateBCtrl, autoB);
        final amt = _num(_arbAmountCtrl, 1000);
        arbRes = PlannerCalculator.calculateArbitrage(
          pair: _arbPair,
          amountUsd: amt,
          rateA: rateA,
          rateB: rateB,
          feePercent: feePct,
        );
        final legA = s.isArabic ? arbRes.legALabelAr : arbRes.legALabelEn;
        final legB = s.isArabic ? arbRes.legBLabelAr : arbRes.legBLabelEn;
        summaryText =
            '$legA / $legB: ${arbRes.netDiffLyd >= 0 ? '+' : ''}${arbRes.netDiffLyd.toStringAsFixed(1)} ${s.lyd}';
        pdfData = PlanPdfData(
          title: titleText,
          strategyLabel: s.toolArbitrage,
          sourceModeLabel: sourceLabel,
          kpis: [
            PlanKpiItem(
              label: s.arbGrossDiffLabel,
              value: '${arbRes.grossDiffLyd.toStringAsFixed(2)} ${s.lyd}',
              sub: '${arbRes.grossDiffPercent.toStringAsFixed(2)}%',
              isPositive: true,
            ),
            PlanKpiItem(
              label: s.arbNetDiffLabel,
              value:
                  '${arbRes.netDiffLyd >= 0 ? '+' : ''}${arbRes.netDiffLyd.toStringAsFixed(2)} ${s.lyd}',
              sub: '${arbRes.netDiffPercent.toStringAsFixed(2)}%',
              isPositive: arbRes.netDiffLyd >= 0,
            ),
            PlanKpiItem(
              label: s.arbBreakEvenLabel,
              value: '${arbRes.breakEvenRateB.toStringAsFixed(2)} ${s.lyd}',
            ),
          ],
          tableTitle: '$legA ⇄ $legB',
          headers: [
            s.isArabic ? 'الطرف' : 'Leg',
            s.isArabic ? 'السعر' : 'Rate',
            s.isArabic ? 'المبلغ' : 'Amount',
            s.isArabic ? 'الإجمالي (د.ل)' : 'Total (LYD)',
          ],
          rows: [
            [
              legA,
              arbRes.rateA.toStringAsFixed(2),
              arbRes.amountUsd.toStringAsFixed(0),
              arbRes.totalALyd.toStringAsFixed(2),
            ],
            [
              legB,
              arbRes.rateB.toStringAsFixed(2),
              arbRes.amountUsd.toStringAsFixed(0),
              arbRes.totalBLyd.toStringAsFixed(2),
            ],
          ],
        );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
      children: [
        // Top Header + Saved Plans button
        Row(
          children: [
            Expanded(
              child: Text(
                s.plannerTitle,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _openSavedPlansSheet,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.binanceGold,
                side: const BorderSide(color: AppColors.binanceGold),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.bookmarks_outlined, size: 16),
              label: Text(
                '${s.savedPlansBtn} ($_savedPlansCount)',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Plan Title Input
        TextField(
          controller: _titleCtrl,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: s.planTitleHint,
            prefixIcon: const Icon(Icons.edit_note_rounded, size: 20),
            isDense: true,
            filled: true,
            fillColor: AppColors.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Auto vs Manual External Wallet Switch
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
                child: _SwitchBtn(
                  label: s.sourceAutoWallet,
                  icon: Icons.account_balance_wallet_rounded,
                  selected: _sourceMode == PlanSourceMode.autoWallet,
                  onTap: () => setState(() => _sourceMode = PlanSourceMode.autoWallet),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _SwitchBtn(
                  label: s.sourceManualExternal,
                  icon: Icons.tune_rounded,
                  selected: _sourceMode == PlanSourceMode.manualExternal,
                  onTap: () =>
                      setState(() => _sourceMode = PlanSourceMode.manualExternal),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Auto Snapshot OR Manual External Inputs
        if (_sourceMode == PlanSourceMode.autoWallet)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.binanceGoldSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.binanceGold.withValues(alpha: 0.45),
              ),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  '${s.currentBalance}: ${pos.usdt.toStringAsFixed(2)} USDT',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  '${s.avgCost}: ${pos.avg.toStringAsFixed(2)} ${s.lyd}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.binanceGold,
                  ),
                ),
                Text(
                  '${s.txBuy}: ${liveBuy.toStringAsFixed(2)} | ${s.txSell}: ${liveSell.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          )
        else
          _Card(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _NumField(
                        ctrl: _manualUsdtCtrl,
                        label: s.existingUsdtLabel,
                        onChanged: () => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumField(
                        ctrl: _manualAvgCtrl,
                        label: s.existingAvgLabel,
                        onChanged: () => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _NumField(
                        ctrl: _manualInCtrl,
                        label: s.existingInLabel,
                        onChanged: () => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumField(
                        ctrl: _feePctCtrl,
                        label: s.feePctLabel,
                        onChanged: () => setState(() {}),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),

        // 4 Tool Selector Pills
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _ToolPill(
                label: s.toolDca,
                icon: Icons.layers_rounded,
                selected: _planType == PlanType.dcaBuy,
                onTap: () => setState(() => _planType = PlanType.dcaBuy),
              ),
              const SizedBox(width: 6),
              _ToolPill(
                label: s.toolTakeProfit,
                icon: Icons.trending_up_rounded,
                selected: _planType == PlanType.takeProfitLadder,
                onTap: () => setState(() => _planType = PlanType.takeProfitLadder),
              ),
              const SizedBox(width: 6),
              _ToolPill(
                label: s.toolCapital,
                icon: Icons.pie_chart_rounded,
                selected: _planType == PlanType.capitalRisk,
                onTap: () => setState(() => _planType = PlanType.capitalRisk),
              ),
              const SizedBox(width: 6),
              _ToolPill(
                label: s.toolSimulator,
                icon: Icons.tune_rounded,
                selected: _planType == PlanType.scenarioSim,
                onTap: () => setState(() => _planType = PlanType.scenarioSim),
              ),
              const SizedBox(width: 6),
              _ToolPill(
                label: s.toolArbitrage,
                icon: Icons.compare_arrows_rounded,
                selected: _planType == PlanType.arbitrage,
                onTap: () {
                  setState(() {
                    _planType = PlanType.arbitrage;
                    if (_sourceMode == PlanSourceMode.autoWallet) {
                      _syncArbAutoRates();
                    }
                  });
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Active Tool View
        if (_planType == PlanType.dcaBuy) _buildDcaView(s, dcaRes!, pos, liveBuy),
        if (_planType == PlanType.takeProfitLadder)
          _buildTpView(s, tpRes!, liveSell),
        if (_planType == PlanType.capitalRisk) _buildCapitalView(s, capRes!),
        if (_planType == PlanType.scenarioSim)
          _buildScenarioView(s, simRes!, liveSell > 0 ? liveSell : 11.75),
        if (_planType == PlanType.arbitrage)
          _buildArbitrageView(s, arbRes!),

        const SizedBox(height: 14),

        // Action Bar: Print PDF, Share, Save, Convert to Alerts
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.binanceGold,
                        foregroundColor: AppColors.background,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _busyPdf
                          ? null
                          : () => _exportPdf(pdfData, share: false),
                      icon: const Icon(Icons.print_rounded, size: 17),
                      label: Text(
                        s.printPlanBtn,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _busyPdf
                          ? null
                          : () => _exportPdf(pdfData, share: true),
                      icon: const Icon(Icons.share_rounded, size: 17),
                      label: Text(s.sharePlanBtn, style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.buyGreen,
                        side: BorderSide(
                          color: AppColors.buyGreen.withValues(alpha: 0.6),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => _saveCurrentPlan(summaryText),
                      icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                      label: Text(
                        s.savePlanBtn,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (convertAlertsAction != null) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF38BDF8),
                          side: BorderSide(
                            color: const Color(0xFF38BDF8).withValues(alpha: 0.6),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: convertAlertsAction,
                        icon: const Icon(Icons.notifications_active_outlined, size: 17),
                        label: Text(
                          s.convertToAlertsBtn,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDcaView(
    AppStrings s,
    DcaPlanResult res,
    ({double usdt, double avg, double totalIn, double totalOut, double holdCost}) pos,
    double liveBuy,
  ) {
    final targetAvgRes = PlannerCalculator.calculateTargetAverage(
      existingUsdt: pos.usdt,
      existingAvgCostLyd: pos.avg,
      buyPriceLyd: _num(_targetBuyPriceCtrl),
      desiredAvgCostLyd: _num(_desiredAvgCtrl),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _NumField(
                      ctrl: _budgetCtrl,
                      label: s.budgetLydLabel,
                      onChanged: () => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _NumField(
                      ctrl: _dcaStartPriceCtrl,
                      label: s.startPriceLydLabel,
                      onChanged: () => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _NumField(
                      ctrl: _dcaDropPctCtrl,
                      label: s.stepDropPctLabel,
                      onChanged: () => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _NumField(
                      ctrl: _feePctCtrl,
                      label: s.feePctLabel,
                      onChanged: () => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '${s.stepsCountLabel}: $_dcaStepsCount',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              Wrap(
                spacing: 6,
                children: [2, 3, 4, 5, 6].map((n) {
                  final sel = _dcaStepsCount == n;
                  return ChoiceChip(
                    label: Text('$n'),
                    selected: sel,
                    selectedColor: AppColors.binanceGold,
                    labelStyle: TextStyle(
                      color: sel ? AppColors.background : AppColors.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                    onSelected: (_) => setState(() => _dcaStepsCount = n),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              SegmentedButton<DcaWeightMode>(
                segments: [
                  ButtonSegment(
                    value: DcaWeightMode.equal,
                    label: Text(s.weightEqual),
                  ),
                  ButtonSegment(
                    value: DcaWeightMode.pyramid,
                    label: Text(s.weightPyramid),
                  ),
                ],
                selected: {_dcaWeightMode},
                onSelectionChanged: (v) => setState(() => _dcaWeightMode = v.first),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _KpiMini(
              label: s.finalUsdtLabel,
              value: res.finalTotalUsdt.toStringAsFixed(2),
              accent: AppColors.buyGreen,
            ),
            const SizedBox(width: 8),
            _KpiMini(
              label: s.newAvgCostLabel,
              value: '${res.finalAvgCostLyd.toStringAsFixed(2)} ${s.lyd}',
              accent: AppColors.binanceGold,
            ),
            const SizedBox(width: 8),
            _KpiMini(
              label: s.breakEvenPriceLabel,
              value: '${res.breakEvenSellPriceLyd.toStringAsFixed(2)} ${s.lyd}',
            ),
          ],
        ),
        const SizedBox(height: 10),
        _Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 34,
              dataRowMinHeight: 34,
              dataRowMaxHeight: 38,
              columnSpacing: 16,
              horizontalMargin: 4,
              columns: [
                const DataColumn(label: Text('#')),
                DataColumn(label: Text(s.isArabic ? 'السعر' : 'Price')),
                const DataColumn(label: Text('%')),
                DataColumn(label: Text(s.lyd)),
                const DataColumn(label: Text('USDT')),
                DataColumn(label: Text(s.newAvgCostLabel)),
              ],
              rows: res.steps
                  .map(
                    (r) => DataRow(
                      cells: [
                        DataCell(Text('${r.stepIndex}')),
                        DataCell(
                          Text(
                            r.priceLyd.toStringAsFixed(2),
                            style: const TextStyle(
                              color: AppColors.buyGreen,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        DataCell(Text('${r.weightPercent.toStringAsFixed(0)}%')),
                        DataCell(Text(r.lydToSpend.toStringAsFixed(0))),
                        DataCell(Text(r.usdtBought.toStringAsFixed(2))),
                        DataCell(
                          Text(
                            r.newAvgCostLyd.toStringAsFixed(2),
                            style: const TextStyle(color: AppColors.binanceGold),
                          ),
                        ),
                      ],
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _Card(
          child: Column(
            children: [
              InkWell(
                onTap: () => setState(() => _showTargetAvg = !_showTargetAvg),
                child: Row(
                  children: [
                    const Icon(Icons.calculate_outlined, color: AppColors.binanceGold, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.targetAvgTitle,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                    ),
                    Icon(
                      _showTargetAvg
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                    ),
                  ],
                ),
              ),
              if (_showTargetAvg) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _NumField(
                        ctrl: _targetBuyPriceCtrl,
                        label: s.buyPriceLabel,
                        onChanged: () => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumField(
                        ctrl: _desiredAvgCtrl,
                        label: s.desiredAvgLabel,
                        onChanged: () => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (targetAvgRes.isValid)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.buyGreenSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${s.neededToBuyLabel}: ${targetAvgRes.neededUsdt.toStringAsFixed(2)} USDT (${targetAvgRes.neededLyd.toStringAsFixed(1)} ${s.lyd})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.buyGreen,
                        fontSize: 12.5,
                      ),
                    ),
                  )
                else
                  Text(
                    s.isArabic
                        ? 'أدخل متوسطاً مطلوباً أقل من المتوسط الحالي وأعلى من سعر الشراء الجديد.'
                        : 'Enter a desired average lower than current average and above the new buy price.',
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTpView(
    AppStrings s,
    TakeProfitPlanResult res,
    double liveSell,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                children: [
                  ActionChip(
                    label: Text(s.presetConservative),
                    onPressed: () => _applyTpPreset('conservative', liveSell),
                  ),
                  ActionChip(
                    label: Text(s.presetBalanced),
                    onPressed: () => _applyTpPreset('balanced', liveSell),
                  ),
                  ActionChip(
                    label: Text(s.presetAggressive),
                    onPressed: () => _applyTpPreset('aggressive', liveSell),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < 4; i++) ...[
                Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(
                        '#${i + 1}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.binanceGold,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _NumField(
                        ctrl: _tpPctCtrls[i],
                        label: '%',
                        onChanged: () => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumField(
                        ctrl: _tpPriceCtrls[i],
                        label: s.targetSellPriceLabel,
                        onChanged: () => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _KpiMini(
              label: s.expectedProfitLabel,
              value:
                  '${res.totalProfitLyd >= 0 ? '+' : ''}${res.totalProfitLyd.toStringAsFixed(1)} ${s.lyd}',
              accent: res.totalProfitLyd >= 0
                  ? AppColors.buyGreen
                  : AppColors.sellRed,
            ),
            const SizedBox(width: 8),
            _KpiMini(
              label: s.houseMoneyLabel,
              value: '${res.houseMoneyUsdt.toStringAsFixed(1)} USDT',
              accent: AppColors.binanceGold,
            ),
          ],
        ),
        const SizedBox(height: 10),
        _Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 34,
              dataRowMinHeight: 36,
              dataRowMaxHeight: 40,
              columnSpacing: 14,
              horizontalMargin: 4,
              columns: [
                const DataColumn(label: Text('#')),
                DataColumn(label: Text(s.isArabic ? 'السعر' : 'Price')),
                const DataColumn(label: Text('USDT')),
                DataColumn(label: Text(s.isArabic ? 'صافي د.ل' : 'Net')),
                DataColumn(label: Text(s.expectedProfitLabel)),
              ],
              rows: res.rows
                  .map(
                    (r) => DataRow(
                      cells: [
                        DataCell(
                          Text(
                            '${r.tierIndex}${r.capitalRecoveredHere ? ' ★' : ''}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: r.capitalRecoveredHere
                                  ? AppColors.buyGreen
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                        DataCell(Text(r.targetSellPriceLyd.toStringAsFixed(2))),
                        DataCell(Text(r.usdtToSell.toStringAsFixed(2))),
                        DataCell(Text(r.netLyd.toStringAsFixed(1))),
                        DataCell(
                          Text(
                            '${r.profitLyd >= 0 ? '+' : ''}${r.profitLyd.toStringAsFixed(1)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: r.profitLyd >= 0
                                  ? AppColors.buyGreen
                                  : AppColors.sellRed,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        if (res.capitalRecoveredTierIndex != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.buyGreenSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '★ ${s.capitalRecoveredBadge} — #${res.capitalRecoveredTierIndex} (${s.remainingUsdtLabel}: ${res.houseMoneyUsdt.toStringAsFixed(2)})',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.buyGreen,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCapitalView(AppStrings s, CapitalRiskResult res) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _NumField(
                      ctrl: _totalCapCtrl,
                      label: s.totalCapitalLabel,
                      onChanged: () => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _NumField(
                      ctrl: _feePctCtrl,
                      label: s.feePctLabel,
                      onChanged: () => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text('${s.bucketCore}: ${_corePct.toStringAsFixed(0)}%  (${res.coreLyd.toStringAsFixed(0)} ${s.lyd})'),
              Slider(
                value: _corePct,
                min: 0,
                max: 100,
                divisions: 20,
                activeColor: AppColors.buyGreen,
                onChanged: (v) => setState(() => _corePct = v),
              ),
              Text('${s.bucketActive}: ${_activePct.toStringAsFixed(0)}%  (${res.activeLyd.toStringAsFixed(0)} ${s.lyd})'),
              Slider(
                value: _activePct,
                min: 0,
                max: 100,
                divisions: 20,
                activeColor: AppColors.binanceGold,
                onChanged: (v) => setState(() => _activePct = v),
              ),
              Text('${s.bucketDip}: ${_dipPct.toStringAsFixed(0)}%  (${res.dipReserveLyd.toStringAsFixed(0)} ${s.lyd})'),
              Slider(
                value: _dipPct,
                min: 0,
                max: 100,
                divisions: 20,
                activeColor: const Color(0xFF38BDF8),
                onChanged: (v) => setState(() => _dipPct = v),
              ),
              Text('${s.stopLossRiskLabel}: ${_stopLossRiskPct.toStringAsFixed(1)}%  (${res.maxRiskLyd.toStringAsFixed(0)} ${s.lyd})'),
              Slider(
                value: _stopLossRiskPct,
                min: 1,
                max: 25,
                divisions: 24,
                activeColor: AppColors.sellRed,
                onChanged: (v) => setState(() => _stopLossRiskPct = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _KpiMini(
              label: s.breakEvenPriceLabel,
              value: '${res.trueBreakEvenSellLyd.toStringAsFixed(2)} ${s.lyd}',
              accent: AppColors.binanceGold,
            ),
            const SizedBox(width: 8),
            _KpiMini(
              label: s.spreadCost100Label,
              value: '${res.spreadCostPer100Usdt.toStringAsFixed(1)} ${s.lyd}',
            ),
          ],
        ),
        const SizedBox(height: 10),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.targetProfitCardTitle,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _NumField(
                      ctrl: _desiredProfitCtrl,
                      label: s.desiredProfitLydLabel,
                      onChanged: () => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _NumField(
                      ctrl: _capTargetSellCtrl,
                      label: s.targetSellPriceLabel,
                      onChanged: () => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (res.requiredUsdtForTargetProfit > 0)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.buyGreenSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${s.neededToBuyLabel}: ${res.requiredUsdtForTargetProfit.toStringAsFixed(2)} USDT (${res.requiredCapitalLydForTargetProfit.toStringAsFixed(0)} ${s.lyd})',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.buyGreen,
                      fontSize: 12.5,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildScenarioView(
    AppStrings s,
    ScenarioSimResult res,
    double refPrice,
  ) {
    final minP = math.max(0.5, refPrice * 0.70);
    final maxP = refPrice * 1.40;
    final clampedSim = _simPrice.clamp(minP, maxP);
    final isPos = res.selected.holdingsPnlLyd >= 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    s.simulatedPriceLabel,
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                  Text(
                    '${clampedSim.toStringAsFixed(2)} ${s.lyd} (${res.selected.changePercent >= 0 ? '+' : ''}${res.selected.changePercent.toStringAsFixed(1)}%)',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.binanceGold,
                    ),
                  ),
                ],
              ),
              Slider(
                value: clampedSim,
                min: minP,
                max: maxP,
                activeColor: AppColors.binanceGold,
                onChanged: (v) => setState(() => _simPrice = v),
              ),
              Row(
                children: [
                  _KpiMini(
                    label: s.marketValue,
                    value: '${res.selected.holdingsValueLyd.toStringAsFixed(1)} ${s.lyd}',
                  ),
                  const SizedBox(width: 8),
                  _KpiMini(
                    label: s.unrealizedPnl,
                    value:
                        '${isPos ? '+' : ''}${res.selected.holdingsPnlLyd.toStringAsFixed(1)} ${s.lyd}',
                    accent: isPos ? AppColors.buyGreen : AppColors.sellRed,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 34,
              dataRowMinHeight: 34,
              dataRowMaxHeight: 38,
              columnSpacing: 16,
              horizontalMargin: 4,
              columns: [
                const DataColumn(label: Text('%')),
                DataColumn(label: Text(s.isArabic ? 'السعر' : 'Price')),
                DataColumn(label: Text(s.marketValue)),
                DataColumn(label: Text(s.walletCurrentHoldings)),
                DataColumn(label: Text(s.walletTotalInOut)),
              ],
              rows: res.table.map((p) {
                final c = p.holdingsPnlLyd >= 0
                    ? AppColors.buyGreen
                    : AppColors.sellRed;
                return DataRow(
                  cells: [
                    DataCell(
                      Text(
                        '${p.changePercent >= 0 ? '+' : ''}${p.changePercent.toStringAsFixed(0)}%',
                        style: TextStyle(color: c, fontWeight: FontWeight.w700),
                      ),
                    ),
                    DataCell(Text(p.priceLyd.toStringAsFixed(2))),
                    DataCell(Text(p.holdingsValueLyd.toStringAsFixed(0))),
                    DataCell(
                      Text(
                        '${p.holdingsPnlLyd >= 0 ? '+' : ''}${p.holdingsPnlLyd.toStringAsFixed(0)}',
                        style: TextStyle(color: c, fontWeight: FontWeight.w700),
                      ),
                    ),
                    DataCell(
                      Text(
                        '${p.totalNetPnlLyd >= 0 ? '+' : ''}${p.totalNetPnlLyd.toStringAsFixed(0)}',
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildArbitrageView(AppStrings s, ArbitrageResult res) {
    final isAuto = _sourceMode == PlanSourceMode.autoWallet;
    final legA = s.isArabic ? res.legALabelAr : res.legALabelEn;
    final legB = s.isArabic ? res.legBLabelAr : res.legBLabelEn;
    final netPos = res.netDiffLyd >= 0;
    final cheaperLabel = res.cheaperToBuyIsA ? legA : legB;
    final higherLabel = res.cheaperToBuyIsA ? legB : legA;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _ToolPill(
                    label: s.arbPairCashCheck,
                    icon: Icons.receipt_long_rounded,
                    selected: _arbPair == ArbitragePair.cashVsCheck,
                    onTap: () => setState(() {
                      _arbPair = ArbitragePair.cashVsCheck;
                      if (isAuto) _syncArbAutoRates();
                    }),
                  ),
                  _ToolPill(
                    label: s.arbPairCashUsdt,
                    icon: Icons.currency_exchange_rounded,
                    selected: _arbPair == ArbitragePair.cashVsUsdt,
                    onTap: () => setState(() {
                      _arbPair = ArbitragePair.cashVsUsdt;
                      if (isAuto) _syncArbAutoRates();
                    }),
                  ),
                  _ToolPill(
                    label: s.arbPairCheckUsdt,
                    icon: Icons.swap_horiz_rounded,
                    selected: _arbPair == ArbitragePair.checkVsUsdt,
                    onTap: () => setState(() {
                      _arbPair = ArbitragePair.checkVsUsdt;
                      if (isAuto) _syncArbAutoRates();
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _NumField(
                ctrl: _arbAmountCtrl,
                label: s.arbAmountLabel,
                onChanged: () => setState(() {}),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [100, 500, 1000, 5000].map((v) {
                  return ActionChip(
                    label: Text('$v'),
                    onPressed: () => setState(() {
                      _arbAmountCtrl.text = '$v';
                    }),
                  );
                }).toList(),
              ),
              if (!isAuto) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _NumField(
                        ctrl: _arbRateACtrl,
                        label: '$legA (${s.lyd})',
                        onChanged: () => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumField(
                        ctrl: _arbRateBCtrl,
                        label: '$legB (${s.lyd})',
                        onChanged: () => setState(() {}),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              _NumField(
                ctrl: _feePctCtrl,
                label: s.feePctLabel,
                onChanged: () => setState(() {}),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _KpiMini(
                    label: '$legA (${res.rateA.toStringAsFixed(2)})',
                    value: '${res.totalALyd.toStringAsFixed(1)} ${s.lyd}',
                    accent: AppColors.buyGreen,
                  ),
                  const SizedBox(width: 8),
                  _KpiMini(
                    label: '$legB (${res.rateB.toStringAsFixed(2)})',
                    value: '${res.totalBLyd.toStringAsFixed(1)} ${s.lyd}',
                    accent: AppColors.infoBlue,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _KpiMini(
                    label: s.arbGrossDiffLabel,
                    value:
                        '${res.grossDiffLyd.toStringAsFixed(1)} ${s.lyd} (${res.grossDiffPercent.toStringAsFixed(2)}%)',
                  ),
                  const SizedBox(width: 8),
                  _KpiMini(
                    label: s.arbNetDiffLabel,
                    value:
                        '${netPos ? '+' : ''}${res.netDiffLyd.toStringAsFixed(1)} ${s.lyd} (${res.netDiffPercent.toStringAsFixed(2)}%)',
                    accent: netPos ? AppColors.buyGreen : AppColors.sellRed,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _KpiMini(
                    label: s.arbFeeCostLabel,
                    value: '${res.feeCostLyd.toStringAsFixed(1)} ${s.lyd}',
                  ),
                  const SizedBox(width: 8),
                  _KpiMini(
                    label: s.arbBreakEvenLabel,
                    value: '${res.breakEvenRateB.toStringAsFixed(2)} ${s.lyd}',
                    accent: AppColors.binanceGold,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (netPos ? AppColors.buyGreen : AppColors.sellRed)
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  s.isArabic
                      ? 'الأرخص للشراء: $cheaperLabel • الأعلى للبيع/التحويل: $higherLabel'
                      : 'Cheaper to buy: $cheaperLabel • Higher value: $higherLabel',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: netPos ? AppColors.buyGreen : AppColors.sellRed,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

class _NumField extends StatelessWidget {
  const _NumField({
    required this.ctrl,
    required this.label,
    required this.onChanged,
  });

  final TextEditingController ctrl;
  final String label;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => onChanged(),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: AppColors.surfaceElevated,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}

class _SwitchBtn extends StatelessWidget {
  const _SwitchBtn({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.binanceGold : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? AppColors.background : AppColors.textSecondary,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? AppColors.background : AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolPill extends StatelessWidget {
  const _ToolPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.binanceGold.withValues(alpha: 0.2)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.binanceGold : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? AppColors.binanceGold : AppColors.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? AppColors.binanceGold : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KpiMini extends StatelessWidget {
  const _KpiMini({
    required this.label,
    required this.value,
    this.accent,
  });

  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: accent ?? AppColors.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
