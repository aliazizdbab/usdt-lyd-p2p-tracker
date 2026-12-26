import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' as intl;
import 'package:share_plus/share_plus.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/lydollar_models.dart';
import '../models/price_snapshot.dart';
import '../models/wallet_transaction.dart';
import '../services/currency_converter_engine.dart';
import '../services/database_service.dart';
import '../theme/app_theme.dart';

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({
    super.key,
    required this.strings,
    required this.settings,
    required this.latestP2p,
    required this.libyaSummaries,
    required this.onSettingsChanged,
    required this.onWalletUpdated,
  });

  final AppStrings strings;
  final AppSettings settings;
  final PriceSnapshot? latestP2p;
  final List<LydollarAssetSummary> libyaSummaries;
  final ValueChanged<AppSettings> onSettingsChanged;
  final Future<void> Function() onWalletUpdated;

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  final intl.NumberFormat _numFmt = intl.NumberFormat('#,##0.##');

  CalcCategory _selectedCat = CalcCategory.checks;
  String _fromKey = 'usd_check';
  String _toKey = 'lyd';
  String _inputStr = '600';
  double? _customRateOverride;

  late bool _commEnabled;
  late CommissionSide _commSide;
  late CommissionMode _commMode;
  late CommissionCurrency _commCurrency;
  late final TextEditingController _commValCtrl;

  @override
  void initState() {
    super.initState();
    _commEnabled = widget.settings.calcCommEnabled;
    _commSide = widget.settings.calcCommSide == 'sell'
        ? CommissionSide.sell
        : CommissionSide.buy;
    _commMode = widget.settings.calcCommMode == 'fixed'
        ? CommissionMode.fixed
        : CommissionMode.percent;
    _commCurrency = switch (widget.settings.calcCommCurrency) {
      'usd' => CommissionCurrency.usd,
      'usdt' => CommissionCurrency.usdt,
      _ => CommissionCurrency.lyd,
    };
    _commValCtrl = TextEditingController(
      text: widget.settings.calcCommValue == 0
          ? '1'
          : widget.settings.calcCommValue.toString().replaceAll(RegExp(r'\.0$'), ''),
    );
  }

  @override
  void dispose() {
    _commValCtrl.dispose();
    super.dispose();
  }

  void _persistCommission() {
    final v = double.tryParse(_commValCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    widget.onSettingsChanged(
      widget.settings.copyWith(
        calcCommEnabled: _commEnabled,
        calcCommSide: _commSide.name,
        calcCommMode: _commMode.name,
        calcCommCurrency: _commCurrency.name,
        calcCommValue: v,
      ),
    );
  }

  double get _inputValue =>
      double.tryParse(_inputStr.replaceAll(',', '.')) ?? 0.0;

  double get _commValue =>
      double.tryParse(_commValCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;

  void _onKeyTap(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      if (key == 'C') {
        _inputStr = '0';
      } else if (key == 'BK') {
        if (_inputStr.length <= 1) {
          _inputStr = '0';
        } else {
          _inputStr = _inputStr.substring(0, _inputStr.length - 1);
        }
      } else if (key == '.') {
        if (!_inputStr.contains('.')) {
          _inputStr = '$_inputStr.';
        }
      } else {
        if (_inputStr == '0') {
          _inputStr = key;
        } else if (_inputStr.length < 12) {
          _inputStr = '$_inputStr$key';
        }
      }
    });
  }

  void _selectCategory(CalcCategory cat, List<ConverterAsset> catalog) {
    final primary = CurrencyConverterEngine.primaryForCategory(catalog, cat);
    setState(() {
      _selectedCat = cat;
      _customRateOverride = null;
      if (primary != null) {
        _fromKey = primary.key;
        _toKey = 'lyd';
      }
    });
  }

  void _swapAssets() {
    HapticFeedback.lightImpact();
    setState(() {
      final tmp = _fromKey;
      _fromKey = _toKey;
      _toKey = tmp;
      if (_customRateOverride != null && _customRateOverride! > 0) {
        _customRateOverride = 1.0 / _customRateOverride!;
      }
    });
  }

  Future<void> _openAssetPicker({
    required bool isFrom,
    required List<ConverterAsset> catalog,
  }) async {
    final s = widget.strings;
    final picked = await showModalBottomSheet<ConverterAsset>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Directionality(
        textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: _AssetPickerSheet(strings: s, catalog: catalog),
      ),
    );
    if (picked == null) return;
    setState(() {
      _customRateOverride = null;
      if (isFrom) {
        if (picked.key == _toKey) _toKey = _fromKey;
        _fromKey = picked.key;
      } else {
        if (picked.key == _fromKey) _fromKey = _toKey;
        _toKey = picked.key;
      }
    });
  }

  Future<void> _openEditRateDialog(double currentRate) async {
    final s = widget.strings;
    final ctrl = TextEditingController(text: currentRate.toStringAsFixed(4));
    final res = await showDialog<double?>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(
            s.calcEditRateTitle,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              filled: true,
              fillColor: AppColors.surfaceElevated,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, -1.0),
              child: Text(s.calcResetRateBtn),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.binanceGold,
                foregroundColor: AppColors.background,
              ),
              onPressed: () {
                final v = double.tryParse(ctrl.text.trim().replaceAll(',', '.'));
                Navigator.pop(ctx, v);
              },
              child: Text(s.saveAlert),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (res == null) return;
    setState(() {
      if (res < 0) {
        _customRateOverride = null;
      } else if (res > 0) {
        _customRateOverride = res;
      }
    });
  }

  String _formatQuote(
    ConverterAsset from,
    ConverterAsset to,
    ConversionResult r,
  ) {
    final s = widget.strings;
    final buf = StringBuffer()
      ..writeln(
        '${s.calcYouPay}: ${_numFmt.format(r.inputAmount)} ${from.labelFor(isArabic: s.isArabic)}',
      )
      ..writeln(
        '${s.calcYouReceive}: ${_numFmt.format(r.netOutput)} ${to.labelFor(isArabic: s.isArabic)}',
      )
      ..writeln(
        '1 ${from.shortBadge} = ${r.effectiveRate.toStringAsFixed(r.effectiveRate < 1 ? 4 : 2)} ${to.shortBadge}',
      );
    if (_commEnabled && r.commissionLyd > 0) {
      final side = _commSide == CommissionSide.buy ? s.calcCommBuy : s.calcCommSell;
      buf.writeln(
        '${s.calcCommission} ($side): ${_numFmt.format(r.commissionLyd)} ${s.lyd}',
      );
    }
    return buf.toString().trim();
  }

  Future<void> _logToWallet(ConverterAsset from, ConverterAsset to, ConversionResult r) async {
    final s = widget.strings;
    final isFromUsdt = from.key.startsWith('p2p_usdt');
    final isToUsdt = to.key.startsWith('p2p_usdt');
    if (!isFromUsdt && !isToUsdt) return;
    if (r.inputAmount <= 0) return;

    final now = DateTime.now().toUtc();
    final txType = isToUsdt ? WalletTxType.buy : WalletTxType.sell;
    final usdtAmt = isToUsdt ? r.netOutput : r.inputAmount;
    final priceLyd = isToUsdt ? to.lydPerUnit : from.lydPerUnit;
    final feeLyd = _commEnabled ? r.commissionLyd : 0.0;

    await DatabaseService.instance.insertTransaction(
      WalletTransaction(
        timestampUtc: now,
        timestampLibya: PriceSnapshot.formatLibyaTime(now),
        type: txType,
        usdtAmount: usdtAmt,
        priceLyd: priceLyd,
        feeAmount: feeLyd,
        feeCurrency: FeeCurrency.lyd,
        note: 'Calculator',
      ),
    );
    await widget.onWalletUpdated();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s.calcLoggedMsg)));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final catalog = CurrencyConverterEngine.buildCatalog(
      latestP2p: widget.latestP2p,
      libyaSummaries: widget.libyaSummaries,
    );

    final fromAsset = CurrencyConverterEngine.findByKey(catalog, _fromKey) ??
        CurrencyConverterEngine.primaryForCategory(catalog, _selectedCat) ??
        CurrencyConverterEngine.lydAsset;
    final toAsset = CurrencyConverterEngine.findByKey(catalog, _toKey) ??
        CurrencyConverterEngine.lydAsset;

    final res = CurrencyConverterEngine.convert(
      inputAmount: _inputValue,
      from: fromAsset,
      to: toAsset,
      catalog: catalog,
      customRateOverride: _customRateOverride,
      commissionEnabled: _commEnabled,
      commissionSide: _commSide,
      commissionMode: _commMode,
      commissionCurrency: _commCurrency,
      commissionValue: _commValue,
    );

    final canLogWallet = (fromAsset.key.startsWith('p2p_usdt') ||
            toAsset.key.startsWith('p2p_usdt')) &&
        _inputValue > 0;

    final rateText =
        '1 ${fromAsset.shortBadge} = ${res.effectiveRate.toStringAsFixed(res.effectiveRate < 1 ? 4 : 2)} ${toAsset.shortBadge}';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header + Quick Share/Copy/Log buttons
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.calcTitle,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      s.calcSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: s.calcCopyBtn,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy_rounded, size: 19, color: AppColors.textSecondary),
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(text: _formatQuote(fromAsset, toAsset, res)),
                  );
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(s.calcCopiedMsg)));
                },
              ),
              IconButton(
                tooltip: s.calcShareBtn,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.share_rounded, size: 19, color: AppColors.binanceGold),
                onPressed: () => SharePlus.instance.share(
                  ShareParams(text: _formatQuote(fromAsset, toAsset, res)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Category segmented bar (موازي | صكوك | P2P | رسمي | ذهب)
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                for (final pair in [
                  (CalcCategory.parallel, s.calcCatParallel),
                  (CalcCategory.checks, s.calcCatChecks),
                  (CalcCategory.p2p, s.calcCatP2p),
                  (CalcCategory.official, s.calcCatOfficial),
                  (CalcCategory.metals, s.calcCatMetals),
                ])
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _selectCategory(pair.$1, catalog),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _selectedCat == pair.$1
                              ? AppColors.binanceGold
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          pair.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: _selectedCat == pair.$1
                                ? AppColors.background
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Stacked Pay / Receive cards with overlapping Swap button
          Stack(
            alignment: Alignment.center,
            children: [
              Column(
                children: [
                  _AmountBox(
                    tag: s.calcYouPay,
                    asset: fromAsset,
                    isArabic: s.isArabic,
                    displayValue: _inputStr,
                    isActive: true,
                    onPickAsset: () => _openAssetPicker(
                      isFrom: true,
                      catalog: catalog,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _AmountBox(
                    tag: s.calcYouReceive,
                    asset: toAsset,
                    isArabic: s.isArabic,
                    displayValue: _numFmt.format(res.netOutput),
                    isActive: false,
                    subLine: _commEnabled && res.commissionLyd > 0
                        ? '${s.calcBeforeComm}: ${_numFmt.format(res.grossOutput)}  •  ${s.calcCommAmount}: ${_numFmt.format(res.commissionLyd)} ${s.lyd}'
                        : null,
                    onPickAsset: () => _openAssetPicker(
                      isFrom: false,
                      catalog: catalog,
                    ),
                  ),
                ],
              ),
              Material(
                color: AppColors.binanceGold,
                shape: const CircleBorder(),
                elevation: 4,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _swapAssets,
                  child: const SizedBox(
                    width: 42,
                    height: 42,
                    child: Icon(
                      Icons.swap_vert_rounded,
                      color: AppColors.background,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Rate + Live reference comparison row
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _openEditRateDialog(res.effectiveRate),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _customRateOverride != null
                            ? AppColors.binanceGold
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: _customRateOverride != null
                                ? AppColors.binanceGold
                                : AppColors.buyGreen,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            rateText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.edit_rounded, size: 12, color: AppColors.textMuted),
                      ],
                    ),
                  ),
                ),
              ),
              if (res.officialEquivalentLyd != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.binanceGoldSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${s.calcByOfficial}: ${_numFmt.format(res.officialEquivalentLyd!)}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.binanceGold,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (res.cashEquivalentLyd != null || res.p2pEquivalentLyd != null) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (res.cashEquivalentLyd != null)
                  _RefPill(
                    label: '${s.calcByCash}: ${_numFmt.format(res.cashEquivalentLyd!)} ${s.lyd}',
                    color: AppColors.buyGreen,
                  ),
                if (res.p2pEquivalentLyd != null)
                  _RefPill(
                    label: '${s.calcByP2p}: ${_numFmt.format(res.p2pEquivalentLyd!)} ${s.lyd}',
                    color: AppColors.infoBlue,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),

          // Toggleable Commission Panel
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _commEnabled
                    ? AppColors.binanceGold.withValues(alpha: 0.5)
                    : AppColors.border,
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.percent_rounded,
                      size: 16,
                      color: _commEnabled
                          ? AppColors.binanceGold
                          : AppColors.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        s.calcCommission,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Switch(
                      value: _commEnabled,
                      activeThumbColor: AppColors.binanceGold,
                      onChanged: (v) {
                        setState(() => _commEnabled = v);
                        _persistCommission();
                      },
                    ),
                  ],
                ),
                if (_commEnabled) ...[
                  Row(
                    children: [
                      Expanded(
                        child: _TinyToggle(
                          left: s.calcCommBuy,
                          right: s.calcCommSell,
                          isLeft: _commSide == CommissionSide.buy,
                          onTap: (left) {
                            setState(() {
                              _commSide = left
                                  ? CommissionSide.buy
                                  : CommissionSide.sell;
                            });
                            _persistCommission();
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _TinyToggle(
                          left: s.calcCommPercent,
                          right: s.calcCommFixed,
                          isLeft: _commMode == CommissionMode.percent,
                          onTap: (left) {
                            setState(() {
                              _commMode = left
                                  ? CommissionMode.percent
                                  : CommissionMode.fixed;
                            });
                            _persistCommission();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (_commMode == CommissionMode.fixed) ...[
                        for (final c in CommissionCurrency.values)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 4),
                            child: ChoiceChip(
                              label: Text(
                                c == CommissionCurrency.lyd
                                    ? s.lyd
                                    : (c == CommissionCurrency.usd ? '\$' : 'USDT'),
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              selected: _commCurrency == c,
                              selectedColor: AppColors.binanceGoldSoft,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) {
                                setState(() => _commCurrency = c);
                                _persistCommission();
                              },
                            ),
                          ),
                      ],
                      Expanded(
                        child: TextField(
                          controller: _commValCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            suffixText: _commMode == CommissionMode.percent
                                ? '%'
                                : (_commCurrency == CommissionCurrency.lyd
                                    ? s.lyd
                                    : (_commCurrency == CommissionCurrency.usd
                                        ? '\$'
                                        : 'USDT')),
                            filled: true,
                            fillColor: AppColors.surfaceElevated,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onChanged: (_) {
                            setState(() {});
                            _persistCommission();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),

          if (canLogWallet) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.buyGreen,
                side: BorderSide(
                  color: AppColors.buyGreen.withValues(alpha: 0.6),
                ),
                padding: const EdgeInsets.symmetric(vertical: 9),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => _logToWallet(fromAsset, toAsset, res),
              icon: const Icon(Icons.add_task_rounded, size: 17),
              label: Text(
                s.calcLogWalletBtn,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
            ),
          ],
          const SizedBox(height: 10),

          // Quick amount chips
          Row(
            children: [
              for (final amt in ['100', '500', '1000', '5000', 'C']) ...[
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _inputStr = amt == 'C' ? '0' : amt;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: amt == 'C'
                            ? AppColors.sellRedSoft
                            : AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: amt == 'C'
                              ? AppColors.sellRed.withValues(alpha: 0.4)
                              : AppColors.border,
                        ),
                      ),
                      child: Text(
                        amt,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: amt == 'C'
                              ? AppColors.sellRed
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                if (amt != 'C') const SizedBox(width: 5),
              ],
            ],
          ),
          const SizedBox(height: 8),

          // Tactile 4x3 Numeric Keypad
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: [
                for (final row in const [
                  ['1', '2', '3'],
                  ['4', '5', '6'],
                  ['7', '8', '9'],
                  ['.', '0', 'BK'],
                ]) ...[
                  Row(
                    children: [
                      for (final k in row) ...[
                        Expanded(
                          child: _KeypadBtn(
                            label: k,
                            onTap: () => _onKeyTap(k),
                          ),
                        ),
                        if (k != row.last) const SizedBox(width: 8),
                      ],
                    ],
                  ),
                  if (row.first != '.') const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AmountBox extends StatelessWidget {
  const _AmountBox({
    required this.tag,
    required this.asset,
    required this.isArabic,
    required this.displayValue,
    required this.isActive,
    required this.onPickAsset,
    this.subLine,
  });

  final String tag;
  final ConverterAsset asset;
  final bool isArabic;
  final String displayValue;
  final bool isActive;
  final VoidCallback onPickAsset;
  final String? subLine;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isActive ? AppColors.binanceGold : AppColors.border,
          width: isActive ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onPickAsset,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isActive
                              ? AppColors.binanceGoldSoft
                              : AppColors.background,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          asset.shortBadge,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: isActive
                                ? AppColors.binanceGold
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(
                          asset.labelFor(isArabic: isArabic),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              Text(
                tag,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                displayValue,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  color: isActive ? AppColors.textPrimary : AppColors.binanceGold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          if (subLine != null) ...[
            const SizedBox(height: 2),
            Text(
              subLine!,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.textSecondary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _KeypadBtn extends StatelessWidget {
  const _KeypadBtn({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isBack = label == 'BK';
    return Material(
      color: isBack
          ? AppColors.binanceGold.withValues(alpha: 0.14)
          : AppColors.surfaceElevated,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isBack
                  ? AppColors.binanceGold.withValues(alpha: 0.35)
                  : AppColors.border.withValues(alpha: 0.6),
            ),
          ),
          child: isBack
              ? const Icon(
                  Icons.backspace_outlined,
                  color: AppColors.binanceGold,
                  size: 21,
                )
              : Text(
                  label,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
        ),
      ),
    );
  }
}

class _RefPill extends StatelessWidget {
  const _RefPill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _TinyToggle extends StatelessWidget {
  const _TinyToggle({
    required this.left,
    required this.right,
    required this.isLeft,
    required this.onTap,
  });

  final String left;
  final String right;
  final bool isLeft;
  final ValueChanged<bool> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => onTap(true),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isLeft ? AppColors.binanceGoldSoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  left,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: isLeft ? AppColors.binanceGold : AppColors.textMuted,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => onTap(false),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: !isLeft ? AppColors.binanceGoldSoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: !isLeft ? AppColors.binanceGold : AppColors.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AssetPickerSheet extends StatelessWidget {
  const _AssetPickerSheet({required this.strings, required this.catalog});
  final AppStrings strings;
  final List<ConverterAsset> catalog;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.78,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                s.calcPickAsset,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: catalog.length,
                  separatorBuilder: (_, __) => Divider(
                    height: 1,
                    color: AppColors.border.withValues(alpha: 0.4),
                  ),
                  itemBuilder: (_, idx) {
                    final item = catalog[idx];
                    return ListTile(
                      dense: true,
                      leading: Container(
                        width: 42,
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          item.shortBadge,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: AppColors.binanceGold,
                          ),
                        ),
                      ),
                      title: Text(
                        item.labelFor(isArabic: s.isArabic),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      subtitle: item.source.isNotEmpty
                          ? Text(
                              item.source,
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.textMuted,
                              ),
                            )
                          : null,
                      trailing: Text(
                        item.key == 'lyd'
                            ? '1.00 ${s.lyd}'
                            : '${item.lydPerUnit.toStringAsFixed(item.lydPerUnit >= 100 ? 0 : 2)} ${s.lyd}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.buyGreen,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      onTap: () => Navigator.pop(context, item),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
