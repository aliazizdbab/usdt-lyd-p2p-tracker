import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_strings.dart';
import '../models/price_snapshot.dart';
import '../models/wallet_transaction.dart';
import '../services/binance_receipt_parser.dart';
import '../services/database_service.dart';
import '../services/pdf_report_service.dart';
import '../services/portfolio_curve_calculator.dart';
import '../services/receipt_ocr_bridge.dart';
import '../services/wallet_calculator.dart';
import '../theme/app_theme.dart';
import '../widgets/wallet_portfolio_chart_card.dart';

enum _PnlViewMode { totalInOut, currentHoldings }

class WalletScreen extends StatefulWidget {
  const WalletScreen({
    super.key,
    required this.strings,
    required this.transactions,
    required this.liveSellPrice,
    required this.liveBuyPrice,
    required this.onTransactionsChanged,
    this.pendingImportPaths,
    this.onPendingImportsHandled,
  });

  final AppStrings strings;
  final List<WalletTransaction> transactions;
  final double liveSellPrice;
  final double liveBuyPrice;
  final Future<void> Function() onTransactionsChanged;
  final List<String>? pendingImportPaths;
  final VoidCallback? onPendingImportsHandled;

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  static const String _kHideBalanceKey = 'wallet_hide_balance';

  _PnlViewMode _pnlMode = _PnlViewMode.totalInOut;
  WalletTxType? _filterType;
  bool _generatingPdf = false;
  PortfolioChartMode _chartMode = PortfolioChartMode.lydValue;
  PortfolioTimeframe _chartTimeframe = PortfolioTimeframe.d7;
  bool _hideBalance = false;
  List<PriceSnapshot> _curveSnapshots = [];
  bool _loadingCurve = false;

  @override
  void initState() {
    super.initState();
    _loadHideBalance();
    _loadCurveSnapshots();
    _consumePendingImportsIfAny();
  }

  @override
  void didUpdateWidget(covariant WalletScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transactions != widget.transactions ||
        oldWidget.transactions.length != widget.transactions.length) {
      _loadCurveSnapshots();
    }
    if (widget.pendingImportPaths != null &&
        widget.pendingImportPaths!.isNotEmpty &&
        widget.pendingImportPaths != oldWidget.pendingImportPaths) {
      _consumePendingImportsIfAny();
    }
  }

  void _consumePendingImportsIfAny() {
    final pending = widget.pendingImportPaths;
    if (pending == null || pending.isEmpty) return;
    final paths = List<String>.from(pending);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onPendingImportsHandled?.call();
      if (mounted) {
        _processImagePaths(paths);
      }
    });
  }

  Future<void> _loadHideBalance() async {
    final prefs = await SharedPreferences.getInstance();
    final hidden = prefs.getBool(_kHideBalanceKey) ?? false;
    if (mounted && hidden != _hideBalance) {
      setState(() => _hideBalance = hidden);
    }
  }

  Future<void> _toggleHideBalance() async {
    final next = !_hideBalance;
    setState(() => _hideBalance = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHideBalanceKey, next);
  }

  Future<void> _loadCurveSnapshots() async {
    if (!mounted) return;
    setState(() => _loadingCurve = true);
    try {
      final cutoff = DateTime.now().toUtc().subtract(_chartTimeframe.duration);
      final snaps = await DatabaseService.instance.getSnapshotsSince(
        cutoff,
        maxPoints: 240,
      );
      if (mounted) {
        setState(() => _curveSnapshots = snaps);
      }
    } catch (_) {
      // Keep existing snapshots if query fails transiently.
    } finally {
      if (mounted) {
        setState(() => _loadingCurve = false);
      }
    }
  }

  String _typeLabel(WalletTxType t, AppStrings s) {
    switch (t) {
      case WalletTxType.buy:
        return s.txBuy;
      case WalletTxType.sell:
        return s.txSell;
      case WalletTxType.deposit:
        return s.txDeposit;
      case WalletTxType.withdraw:
        return s.txWithdraw;
    }
  }

  Color _typeColor(WalletTxType t) {
    switch (t) {
      case WalletTxType.buy:
        return AppColors.buyGreen;
      case WalletTxType.sell:
        return AppColors.sellRed;
      case WalletTxType.deposit:
        return const Color(0xFF38BDF8);
      case WalletTxType.withdraw:
        return AppColors.binanceGold;
    }
  }

  IconData _typeIcon(WalletTxType t) {
    switch (t) {
      case WalletTxType.buy:
        return Icons.arrow_downward_rounded;
      case WalletTxType.sell:
        return Icons.arrow_upward_rounded;
      case WalletTxType.deposit:
        return Icons.login_rounded;
      case WalletTxType.withdraw:
        return Icons.logout_rounded;
    }
  }

  Future<void> _openTxSheet({
    WalletTransaction? existing,
    ParsedBinanceReceipt? receiptDraft,
    bool isDuplicateWarning = false,
  }) async {
    final s = widget.strings;
    final saved = await showModalBottomSheet<WalletTransaction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Directionality(
        textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: _AddEditTxSheet(
          strings: s,
          existing: existing,
          receiptDraft: receiptDraft,
          isDuplicateWarning: isDuplicateWarning,
          liveBuyPrice: widget.liveBuyPrice,
          liveSellPrice: widget.liveSellPrice,
        ),
      ),
    );
    if (saved == null) return;

    if (saved.id != null) {
      await DatabaseService.instance.updateTransaction(saved);
    } else {
      await DatabaseService.instance.insertTransaction(saved);
    }
    await widget.onTransactionsChanged();
  }

  Future<void> _showAddMethodMenu() async {
    final s = widget.strings;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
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
                  s.addTxChooseMethod,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 14),
                _AddMethodOptionTile(
                  icon: Icons.edit_note_rounded,
                  iconColor: AppColors.binanceGold,
                  title: s.addTxClassicTitle,
                  subtitle: s.addTxClassicDesc,
                  onTap: () => Navigator.pop(ctx, 'classic'),
                ),
                const SizedBox(height: 10),
                _AddMethodOptionTile(
                  icon: Icons.document_scanner_rounded,
                  iconColor: AppColors.buyGreen,
                  title: s.addTxFromImageTitle,
                  subtitle: s.addTxFromImageDesc,
                  onTap: () => Navigator.pop(ctx, 'image'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'classic') {
      await _openTxSheet();
    } else if (choice == 'image') {
      await _pickAndImportReceipts();
    }
  }

  Future<void> _pickAndImportReceipts() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.image,
      );
      if (files.isEmpty) return;

      final paths = <String>[];
      Directory? tmpDir;
      for (var i = 0; i < files.length; i++) {
        final f = files[i];
        final p = f.path;
        if (p != null && p.isNotEmpty && File(p).existsSync()) {
          paths.add(p);
        } else {
          tmpDir ??= await getTemporaryDirectory();
          final bytes = await f.readAsBytes();
          final target = File(
            '${tmpDir.path}/picked_receipt_${DateTime.now().millisecondsSinceEpoch}_$i.jpg',
          );
          await target.writeAsBytes(bytes, flush: true);
          paths.add(target.path);
        }
      }
      if (paths.isNotEmpty && mounted) {
        await _processImagePaths(paths);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    }
  }

  Future<void> _processImagePaths(List<String> paths) async {
    final s = widget.strings;
    if (paths.isEmpty || !mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Directionality(
        textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          content: Row(
            children: [
              const CircularProgressIndicator(color: AppColors.binanceGold),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  '${s.scanningReceipts} (${paths.length})',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final parsedItems =
        <({ParsedBinanceReceipt receipt, bool isDuplicate, String? error})>[];
    try {
      for (final path in paths) {
        try {
          final scan = await ReceiptOcrBridge.scanImage(path);
          final parsed = BinanceReceiptParser.parse(scan);
          debugPrint(
            '[ReceiptOCR] path=$path lines=${scan.lines.length} '
            'kind=${parsed.screenKind.name} valid=${parsed.isValid} '
            'type=${parsed.type.name} lyd=${parsed.totalLyd} '
            'price=${parsed.priceLyd} gross=${parsed.grossUsdt} '
            'net=${parsed.netUsdt} fee=${parsed.feeUsdt} '
            'warn=${parsed.warningCode}',
          );
          final dup = parsed.isValid
              ? BinanceReceiptParser.findDuplicate(parsed, widget.transactions)
              : null;
          parsedItems.add(
            (receipt: parsed, isDuplicate: dup != null, error: null),
          );
        } catch (e, st) {
          debugPrint('[ReceiptOCR] scan error for $path: $e\n$st');
          parsedItems.add((
            receipt: ParsedBinanceReceipt(
              imagePath: path,
              type: WalletTxType.buy,
              totalLyd: 0,
              priceLyd: 0,
              grossUsdt: 0,
              netUsdt: 0,
              feeUsdt: 0,
              timestampUtc: DateTime.now().toUtc(),
              timestampFromReceipt: false,
              suggestedNote: 'Binance P2P',
              screenKind: ReceiptScreenKind.unknown,
              mathVerified: false,
              directionCertain: false,
              warningCode: 'incomplete',
            ),
            isDuplicate: false,
            error: '$e',
          ));
        }
      }
    } finally {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }

    if (!mounted || parsedItems.isEmpty) return;

    if (parsedItems.length == 1) {
      final item = parsedItems.first;
      if (!item.receipt.isValid) {
        final msg = item.error != null
            ? '${s.receiptParseFailed}\n(${item.error})'
            : s.receiptParseFailed;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            content: Text(msg),
            action: SnackBarAction(
              label: s.addTxClassicTitle,
              textColor: AppColors.binanceGold,
              onPressed: () => _openTxSheet(),
            ),
          ),
        );
        return;
      }
      await _openTxSheet(
        receiptDraft: item.receipt,
        isDuplicateWarning: item.isDuplicate,
      );
      return;
    }

    // Batch review sheet for multiple images
    final savedTxs = await showModalBottomSheet<List<WalletTransaction>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Directionality(
        textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: _BatchReceiptReviewSheet(
          strings: s,
          items: [
            for (final it in parsedItems)
              (receipt: it.receipt, isDuplicate: it.isDuplicate),
          ],
          liveBuyPrice: widget.liveBuyPrice,
          liveSellPrice: widget.liveSellPrice,
        ),
      ),
    );
    if (savedTxs == null || savedTxs.isEmpty) return;

    for (final tx in savedTxs) {
      await DatabaseService.instance.insertTransaction(tx);
    }
    await widget.onTransactionsChanged();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${s.importedSuccessMsg} (${savedTxs.length})')),
      );
    }
  }

  Future<void> _confirmDelete(WalletTransaction tx) async {
    final s = widget.strings;
    if (tx.id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: Text(s.deleteTxConfirmTitle),
        content: Text(s.deleteTxConfirmBody),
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
    );
    if (ok == true) {
      await DatabaseService.instance.deleteTransaction(tx.id!);
      await widget.onTransactionsChanged();
    }
  }

  Future<void> _printWalletPdf(WalletSummary summary) async {
    if (_generatingPdf) return;
    setState(() => _generatingPdf = true);
    try {
      final market = await DatabaseService.instance.getAllSnapshotsRaw();
      await PdfReportService.printReport(
        isArabic: widget.strings.isArabic,
        periodLabel: widget.strings.txAll,
        summary: summary,
        marketSnapshots: market,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _generatingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final summary = WalletCalculator.calculate(
      widget.transactions,
      widget.liveSellPrice,
    );
    final curveData = PortfolioCurveCalculator.buildCurve(
      transactions: widget.transactions,
      snapshots: _curveSnapshots,
      liveSellPriceLyd: widget.liveSellPrice,
      timeframe: _chartTimeframe,
      mode: _chartMode,
    );
    final todayPnl = PortfolioCurveCalculator.computeTodayPnl(
      transactions: widget.transactions,
      snapshots: _curveSnapshots,
      liveSellPriceLyd: widget.liveSellPrice,
    );
    final mask = _hideBalance;

    final isTotalMode = _pnlMode == _PnlViewMode.totalInOut;
    final activePnl = isTotalMode
        ? summary.totalNetPnlLyd
        : summary.unrealizedPnlLyd;
    final activePct = isTotalMode
        ? summary.totalNetPnlPercent
        : summary.unrealizedPnlPercent;
    final isProfit = activePnl >= 0;
    final pnlColor = isProfit ? AppColors.buyGreen : AppColors.sellRed;
    final sign = isProfit ? '+' : '';

    final filteredList = _filterType == null
        ? summary.evaluatedTransactions
        : summary.evaluatedTransactions
            .where((ev) => ev.transaction.type == _filterType)
            .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.binanceGold,
        foregroundColor: AppColors.background,
        onPressed: _showAddMethodMenu,
        icon: const Icon(Icons.add_rounded),
        label: Text(
          s.addTransaction,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
        children: [
          // Header Row with quick Print PDF action
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.walletTitle,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${s.valuedAtSell}: ${widget.liveSellPrice > 0 ? widget.liveSellPrice.toStringAsFixed(2) : '--'} ${s.lyd}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: _generatingPdf ? null : () => _printWalletPdf(summary),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.binanceGold,
                  side: const BorderSide(color: AppColors.binanceGold),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: _generatingPdf
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.binanceGold,
                        ),
                      )
                    : const Icon(Icons.print_rounded, size: 16),
                label: Text(
                  s.printWalletPdf,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Binance-style Portfolio Hero + Expandable Sparkline Curve
          WalletPortfolioChartCard(
            strings: s,
            summary: summary,
            curveData: curveData,
            todayPnl: todayPnl,
            mode: _chartMode,
            timeframe: _chartTimeframe,
            hideBalance: mask,
            isLoadingCurve: _loadingCurve,
            onModeChanged: (next) => setState(() => _chartMode = next),
            onTimeframeChanged: (next) {
              setState(() => _chartTimeframe = next);
              _loadCurveSnapshots();
            },
            onToggleHideBalance: _toggleHideBalance,
          ),
          const SizedBox(height: 12),

          // P&L Mode Toggle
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
                  child: _ModeBtn(
                    label: s.walletTotalInOut,
                    selected: isTotalMode,
                    onTap: () => setState(() => _pnlMode = _PnlViewMode.totalInOut),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _ModeBtn(
                    label: s.walletCurrentHoldings,
                    selected: !isTotalMode,
                    onTap: () =>
                        setState(() => _pnlMode = _PnlViewMode.currentHoldings),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Hero P&L Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.surface,
                  pnlColor.withValues(alpha: 0.08),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: pnlColor.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      isTotalMode ? s.netProfitLoss : s.unrealizedPnl,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: pnlColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        mask ? '••••' : '$sign${activePct.toStringAsFixed(2)}%',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: pnlColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      mask ? '••••••' : '$sign${activePnl.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 31,
                        fontWeight: FontWeight.w900,
                        color: pnlColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      s.lyd,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 22),
                Row(
                  children: [
                    _MiniMetric(
                      label: s.currentBalance,
                      value: mask
                          ? '••••'
                          : '${summary.currentUsdt.toStringAsFixed(2)} USDT',
                    ),
                    const SizedBox(width: 8),
                    _MiniMetric(
                      label: s.marketValue,
                      value: mask
                          ? '••••'
                          : '${summary.currentMarketValueLyd.toStringAsFixed(2)} ${s.lyd}',
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _MiniMetric(
                      label: isTotalMode ? s.totalIn : s.avgCost,
                      value: mask
                          ? '••••'
                          : (isTotalMode
                              ? '${summary.totalInLyd.toStringAsFixed(2)} ${s.lyd}'
                              : '${summary.avgCostLyd.toStringAsFixed(2)} ${s.lyd}'),
                    ),
                    const SizedBox(width: 8),
                    _MiniMetric(
                      label: isTotalMode ? s.totalOut : s.holdingCost,
                      value: mask
                          ? '••••'
                          : (isTotalMode
                              ? '${summary.totalOutLyd.toStringAsFixed(2)} ${s.lyd}'
                              : '${summary.holdingCostLyd.toStringAsFixed(2)} ${s.lyd}'),
                    ),
                  ],
                ),
                if (isTotalMode) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _MiniMetric(
                        label: s.realizedPnl,
                        value: mask
                            ? '••••'
                            : '${summary.realizedPnlLyd >= 0 ? '+' : ''}${summary.realizedPnlLyd.toStringAsFixed(2)} ${s.lyd}',
                        valueColor: summary.realizedPnlLyd >= 0
                            ? AppColors.buyGreen
                            : AppColors.sellRed,
                      ),
                      const SizedBox(width: 8),
                      _MiniMetric(
                        label: s.avgCost,
                        value: mask
                            ? '••••'
                            : '${summary.avgCostLyd.toStringAsFixed(2)} ${s.lyd}',
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChip(
                  label: s.txAll,
                  selected: _filterType == null,
                  onTap: () => setState(() => _filterType = null),
                ),
                for (final t in WalletTxType.values) ...[
                  const SizedBox(width: 6),
                  _FilterChip(
                    label: _typeLabel(t, s),
                    selected: _filterType == t,
                    color: _typeColor(t),
                    onTap: () => setState(() => _filterType = t),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Transactions List
          if (filteredList.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 42,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.noTransactionsYet,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.addFirstTxHint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            )
          else
            ...filteredList.map((ev) {
              final tx = ev.transaction;
              final color = _typeColor(tx.type);
              final shortDate = tx.timestampLibya.length >= 16
                  ? tx.timestampLibya.substring(0, 16)
                  : tx.timestampLibya;
              final hasPnl = ev.realizedPnlLyd != null;
              final txPnl = ev.realizedPnlLyd ?? 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _openTxSheet(existing: tx),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(_typeIcon(tx.type), color: color, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    mask
                                        ? '${_typeLabel(tx.type, s)} • •••• USDT'
                                        : '${_typeLabel(tx.type, s)} • ${tx.usdtAmount.toStringAsFixed(2)} USDT',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '$shortDate  •  ${tx.priceLyd > 0 ? '${tx.priceLyd.toStringAsFixed(2)} ${s.lyd}' : '--'}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              if (tx.note.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  tx.note,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              mask
                                  ? '••••'
                                  : '${tx.totalLyd.toStringAsFixed(2)} ${s.lyd}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            if (hasPnl)
                              Text(
                                mask
                                    ? '••••'
                                    : '${txPnl >= 0 ? '+' : ''}${txPnl.toStringAsFixed(2)} ${s.lyd}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: txPnl >= 0
                                      ? AppColors.buyGreen
                                      : AppColors.sellRed,
                                ),
                              ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => _confirmDelete(tx),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 17,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _ModeBtn extends StatelessWidget {
  const _ModeBtn({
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
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.binanceGold : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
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

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.background.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: valueColor ?? AppColors.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color = AppColors.binanceGold,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.18) : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? color : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? color : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _AddMethodOptionTile extends StatelessWidget {
  const _AddMethodOptionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textMuted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _BatchReceiptReviewSheet extends StatefulWidget {
  const _BatchReceiptReviewSheet({
    required this.strings,
    required this.items,
    required this.liveBuyPrice,
    required this.liveSellPrice,
  });

  final AppStrings strings;
  final List<({ParsedBinanceReceipt receipt, bool isDuplicate})> items;
  final double liveBuyPrice;
  final double liveSellPrice;

  @override
  State<_BatchReceiptReviewSheet> createState() =>
      _BatchReceiptReviewSheetState();
}

class _BatchReceiptReviewSheetState extends State<_BatchReceiptReviewSheet> {
  late final List<ParsedBinanceReceipt> _receipts;
  late final List<bool> _duplicates;
  late final List<bool> _selected;
  late final List<WalletTransaction?> _editedTxs;

  @override
  void initState() {
    super.initState();
    _receipts = widget.items.map((e) => e.receipt).toList();
    _duplicates = widget.items.map((e) => e.isDuplicate).toList();
    _selected = widget.items
        .map((e) => e.receipt.isValid && !e.isDuplicate)
        .toList();
    _editedTxs = List<WalletTransaction?>.filled(_receipts.length, null);
  }

  Future<void> _editItem(int idx) async {
    final s = widget.strings;
    final currentDraft = _receipts[idx];
    final edited = await showModalBottomSheet<WalletTransaction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Directionality(
        textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: _AddEditTxSheet(
          strings: s,
          existing: _editedTxs[idx],
          receiptDraft: _editedTxs[idx] == null ? currentDraft : null,
          isDuplicateWarning: _duplicates[idx],
          liveBuyPrice: widget.liveBuyPrice,
          liveSellPrice: widget.liveSellPrice,
        ),
      ),
    );
    if (edited == null || !mounted) return;
    setState(() {
      _editedTxs[idx] = edited;
      _selected[idx] = true;
    });
  }

  void _flipDirection(int idx) {
    final r = _receipts[idx];
    final nextType =
        r.type == WalletTxType.buy ? WalletTxType.sell : WalletTxType.buy;
    setState(() {
      _editedTxs[idx] = null;
      _receipts[idx] = r.copyWith(type: nextType, directionCertain: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final selectedCount = _selected.where((v) => v).length;
    final maxH = MediaQuery.of(context).size.height * 0.82;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${s.batchReviewTitle} (${_receipts.length})',
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _receipts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final r = _receipts[idx];
                    final edited = _editedTxs[idx];
                    final displayType = edited?.type ?? r.type;
                    final isBuy = displayType == WalletTxType.buy;
                    final typeColor =
                        isBuy ? AppColors.buyGreen : AppColors.sellRed;
                    final isDup = _duplicates[idx];
                    final valid = edited != null || r.isValid;
                    final totalLyd = edited?.totalLyd ?? r.totalLyd;
                    final priceLyd = edited?.priceLyd ?? r.priceLyd;
                    final feeUsdt = edited?.feeAmount ?? r.feeUsdt;
                    final netUsdt = edited != null
                        ? WalletCalculator.resolveInput(
                            type: edited.type,
                            mode: TxEntryMode.byGrossUsdt,
                            inputValue: edited.usdtAmount,
                            priceLyd: edited.priceLyd,
                            feeAmount: edited.feeAmount,
                            feeCurrency: edited.feeCurrency,
                          ).netWalletUsdtDelta.abs()
                        : r.netUsdt;
                    final ts = edited?.timestampLibya ??
                        PriceSnapshot.formatLibyaTime(r.timestampUtc);
                    final shortTs = ts.length >= 16 ? ts.substring(0, 16) : ts;

                    final Color badgeColor;
                    final String badgeText;
                    if (!valid) {
                      badgeColor = AppColors.sellRed;
                      badgeText = s.receiptParseFailed;
                    } else if (isDup) {
                      badgeColor = Colors.orangeAccent;
                      badgeText = s.receiptDuplicateBadge;
                    } else if (r.mathVerified || edited != null) {
                      badgeColor = AppColors.buyGreen;
                      badgeText = s.receiptVerifiedBadge;
                    } else {
                      badgeColor = AppColors.binanceGold;
                      badgeText = s.receiptCheckBadge;
                    }

                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _selected[idx]
                              ? AppColors.binanceGold.withValues(alpha: 0.6)
                              : AppColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Checkbox(
                            value: _selected[idx],
                            activeColor: AppColors.binanceGold,
                            onChanged: valid
                                ? (v) =>
                                    setState(() => _selected[idx] = v ?? false)
                                : null,
                          ),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              width: 44,
                              height: 62,
                              child: File(r.imagePath).existsSync()
                                  ? Image.file(
                                      File(r.imagePath),
                                      fit: BoxFit.cover,
                                    )
                                  : const ColoredBox(
                                      color: AppColors.surface,
                                      child: Icon(
                                        Icons.image_outlined,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    InkWell(
                                      borderRadius: BorderRadius.circular(6),
                                      onTap: valid
                                          ? () => _flipDirection(idx)
                                          : null,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color:
                                              typeColor.withValues(alpha: 0.16),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                            color: typeColor.withValues(
                                              alpha: 0.5,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          isBuy ? s.txBuy : s.txSell,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: typeColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            badgeColor.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        badgeText,
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          color: badgeColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                if (valid) ...[
                                  Text(
                                    '${totalLyd.toStringAsFixed(2)} ${s.lyd}  •  ${netUsdt.toStringAsFixed(2)} USDT',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textPrimary,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${priceLyd.toStringAsFixed(2)} ${s.lyd}  •  Fee: ${feeUsdt.toStringAsFixed(2)}  •  $shortTs',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.textSecondary,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => _editItem(idx),
                            icon: const Icon(
                              Icons.edit_outlined,
                              size: 19,
                              color: AppColors.binanceGold,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.binanceGold,
                  foregroundColor: AppColors.background,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: selectedCount == 0
                    ? null
                    : () {
                        final out = <WalletTransaction>[];
                        for (var i = 0; i < _receipts.length; i++) {
                          if (!_selected[i]) continue;
                          out.add(
                            _editedTxs[i] ?? _receipts[i].toWalletTransaction(),
                          );
                        }
                        Navigator.pop(context, out);
                      },
                icon: const Icon(Icons.save_rounded),
                label: Text(
                  '${s.saveSelectedBtn} ($selectedCount)',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddEditTxSheet extends StatefulWidget {
  const _AddEditTxSheet({
    required this.strings,
    required this.liveBuyPrice,
    required this.liveSellPrice,
    this.existing,
    this.receiptDraft,
    this.isDuplicateWarning = false,
  });

  final AppStrings strings;
  final double liveBuyPrice;
  final double liveSellPrice;
  final WalletTransaction? existing;
  final ParsedBinanceReceipt? receiptDraft;
  final bool isDuplicateWarning;

  @override
  State<_AddEditTxSheet> createState() => _AddEditTxSheetState();
}

class _AddEditTxSheetState extends State<_AddEditTxSheet> {
  late WalletTxType _type;
  late TxEntryMode _entryMode;
  late FeeCurrency _feeCurrency;
  late DateTime _selectedUtc;
  late final TextEditingController _usdtCtrl;
  late final TextEditingController _lydTotalCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _feeCtrl;
  late final TextEditingController _noteCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    final draft = widget.receiptDraft;
    if (draft != null && ex == null) {
      _type = draft.type;
      _feeCurrency = FeeCurrency.usdt;
      _selectedUtc = draft.timestampUtc;
      _entryMode = TxEntryMode.byLydTotal;
      _usdtCtrl = TextEditingController(
        text: draft.grossUsdt > 0 ? draft.grossUsdt.toStringAsFixed(4) : '',
      );
      _lydTotalCtrl = TextEditingController(
        text: draft.totalLyd > 0 ? draft.totalLyd.toStringAsFixed(2) : '',
      );
      _priceCtrl = TextEditingController(
        text: draft.priceLyd > 0 ? draft.priceLyd.toStringAsFixed(2) : '',
      );
      _feeCtrl = TextEditingController(
        text: draft.feeUsdt > 0 ? draft.feeUsdt.toStringAsFixed(2) : '',
      );
      _noteCtrl = TextEditingController(text: draft.suggestedNote);
    } else {
      _type = ex?.type ?? WalletTxType.buy;
      _feeCurrency = ex?.feeCurrency ?? FeeCurrency.usdt;
      _selectedUtc = ex?.timestampUtc ?? DateTime.now().toUtc();
      _entryMode = ex == null &&
              (_type == WalletTxType.buy || _type == WalletTxType.sell)
          ? TxEntryMode.byLydTotal
          : TxEntryMode.byGrossUsdt;

      final defaultPrice = _suggestedPriceFor(_type);
      _usdtCtrl = TextEditingController(
        text: ex != null ? ex.usdtAmount.toString() : '',
      );
      _lydTotalCtrl = TextEditingController(
        text: ex != null && ex.totalLyd > 0 ? ex.totalLyd.toStringAsFixed(2) : '',
      );
      _priceCtrl = TextEditingController(
        text: ex != null
            ? ex.priceLyd.toString()
            : (defaultPrice > 0 ? defaultPrice.toStringAsFixed(2) : ''),
      );
      _feeCtrl = TextEditingController(
        text: ex != null && ex.feeAmount > 0 ? ex.feeAmount.toString() : '',
      );
      _noteCtrl = TextEditingController(text: ex?.note ?? '');
    }

    _usdtCtrl.addListener(_refreshPreview);
    _lydTotalCtrl.addListener(_refreshPreview);
    _priceCtrl.addListener(_refreshPreview);
    _feeCtrl.addListener(_refreshPreview);
  }

  void _refreshPreview() {
    if (mounted) setState(() {});
  }

  ResolvedTxInput _resolveCurrent() {
    final price = double.tryParse(_priceCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    final fee = double.tryParse(_feeCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    final inputVal = _entryMode == TxEntryMode.byLydTotal
        ? (double.tryParse(_lydTotalCtrl.text.trim().replaceAll(',', '.')) ?? 0)
        : (double.tryParse(_usdtCtrl.text.trim().replaceAll(',', '.')) ?? 0);
    return WalletCalculator.resolveInput(
      type: _type,
      mode: _entryMode,
      inputValue: inputVal,
      priceLyd: price < 0 ? 0 : price,
      feeAmount: fee < 0 ? 0 : fee,
      feeCurrency: _feeCurrency,
    );
  }

  void _switchEntryMode(TxEntryMode next) {
    if (next == _entryMode) return;
    final current = _resolveCurrent();
    setState(() {
      _entryMode = next;
      if (next == TxEntryMode.byLydTotal && current.totalLyd > 0) {
        _lydTotalCtrl.text = current.totalLyd.toStringAsFixed(2);
      } else if (next == TxEntryMode.byGrossUsdt && current.grossUsdt > 0) {
        _usdtCtrl.text = current.grossUsdt.toStringAsFixed(4);
      } else if (next == TxEntryMode.byNetUsdt && current.netWalletUsdtDelta.abs() > 0) {
        _usdtCtrl.text = current.netWalletUsdtDelta.abs().toStringAsFixed(4);
      }
      _error = null;
    });
  }

  double _suggestedPriceFor(WalletTxType t) {
    if (t == WalletTxType.sell || t == WalletTxType.withdraw) {
      return widget.liveSellPrice > 0 ? widget.liveSellPrice : widget.liveBuyPrice;
    }
    return widget.liveBuyPrice > 0 ? widget.liveBuyPrice : widget.liveSellPrice;
  }

  @override
  void dispose() {
    _usdtCtrl.dispose();
    _lydTotalCtrl.dispose();
    _priceCtrl.dispose();
    _feeCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final lyNow = PriceSnapshot.toLibyaDateTime(_selectedUtc);
    final date = await showDatePicker(
      context: context,
      initialDate: lyNow,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: lyNow.hour, minute: lyNow.minute),
    );
    if (time == null || !mounted) return;
    final newLy = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      _selectedUtc = newLy.subtract(const Duration(hours: 2)).toUtc();
    });
  }

  void _submit() {
    final s = widget.strings;
    final price = double.tryParse(_priceCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    final priceRequired = _type == WalletTxType.buy ||
        _type == WalletTxType.sell ||
        _entryMode == TxEntryMode.byLydTotal;
    if (priceRequired && price <= 0) {
      setState(() => _error = s.invalidPrice);
      return;
    }

    final resolved = _resolveCurrent();
    if (resolved.grossUsdt <= 0) {
      setState(() => _error = s.invalidAmount);
      return;
    }

    final tx = WalletTransaction(
      id: widget.existing?.id,
      timestampUtc: _selectedUtc,
      timestampLibya: PriceSnapshot.formatLibyaTime(_selectedUtc),
      type: _type,
      usdtAmount: resolved.grossUsdt,
      priceLyd: resolved.priceLyd,
      feeAmount: resolved.feeAmount,
      feeCurrency: resolved.feeCurrency,
      note: _noteCtrl.text.trim(),
    );
    Navigator.pop(context, tx);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final resolved = _resolveCurrent();
    final isInflow = _type == WalletTxType.buy || _type == WalletTxType.deposit;
    final showEntryModes = _type == WalletTxType.buy || _type == WalletTxType.sell;
    final suggested = _suggestedPriceFor(_type);
    final lyStr = PriceSnapshot.formatLibyaTime(_selectedUtc);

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
              const SizedBox(height: 14),
              Text(
                widget.existing != null ? s.editTransaction : s.addTransaction,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              if (widget.receiptDraft != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: widget.receiptDraft!.mathVerified
                          ? AppColors.buyGreen.withValues(alpha: 0.45)
                          : AppColors.binanceGold.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: SizedBox(
                          width: 38,
                          height: 52,
                          child: File(widget.receiptDraft!.imagePath).existsSync()
                              ? Image.file(
                                  File(widget.receiptDraft!.imagePath),
                                  fit: BoxFit.cover,
                                )
                              : const ColoredBox(
                                  color: AppColors.surface,
                                  child: Icon(
                                    Icons.receipt_long_rounded,
                                    color: AppColors.binanceGold,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  widget.receiptDraft!.mathVerified
                                      ? Icons.verified_rounded
                                      : Icons.warning_amber_rounded,
                                  size: 16,
                                  color: widget.receiptDraft!.mathVerified
                                      ? AppColors.buyGreen
                                      : AppColors.binanceGold,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    widget.receiptDraft!.mathVerified
                                        ? s.receiptVerifiedBadge
                                        : s.receiptCheckBadge,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: widget.receiptDraft!.mathVerified
                                          ? AppColors.buyGreen
                                          : AppColors.binanceGold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (widget.isDuplicateWarning) ...[
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      Colors.orangeAccent.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  s.receiptDuplicateBadge,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.orangeAccent,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: WalletTxType.values.map((t) {
                  final selected = _type == t;
                  final label = switch (t) {
                    WalletTxType.buy => s.txBuy,
                    WalletTxType.sell => s.txSell,
                    WalletTxType.deposit => s.txDeposit,
                    WalletTxType.withdraw => s.txWithdraw,
                  };
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          setState(() {
                            _type = t;
                            if (t == WalletTxType.deposit || t == WalletTxType.withdraw) {
                              _entryMode = TxEntryMode.byGrossUsdt;
                            }
                            if (widget.existing == null) {
                              final p = _suggestedPriceFor(t);
                              if (p > 0) _priceCtrl.text = p.toStringAsFixed(2);
                            }
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.binanceGold
                                : AppColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? AppColors.binanceGold
                                  : AppColors.border,
                            ),
                          ),
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: selected
                                  ? AppColors.background
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (showEntryModes) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final pair in [
                      (TxEntryMode.byLydTotal, s.txModeByLyd),
                      (TxEntryMode.byNetUsdt, s.txModeNetUsdt),
                      (TxEntryMode.byGrossUsdt, s.txModeGrossUsdt),
                    ])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _switchEntryMode(pair.$1),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                vertical: 6,
                                horizontal: 4,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _entryMode == pair.$1
                                    ? AppColors.binanceGoldSoft
                                    : AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _entryMode == pair.$1
                                      ? AppColors.binanceGold
                                      : AppColors.border,
                                ),
                              ),
                              child: Text(
                                pair.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: _entryMode == pair.$1
                                      ? AppColors.binanceGold
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              if (_entryMode == TxEntryMode.byLydTotal)
                TextField(
                  controller: _lydTotalCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: s.txLydTotalLabel,
                    prefixIcon: const Icon(Icons.payments_outlined),
                    suffixText: s.lyd,
                    filled: true,
                    fillColor: AppColors.surfaceElevated,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                )
              else
                TextField(
                  controller: _usdtCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: _entryMode == TxEntryMode.byNetUsdt
                        ? s.txModeNetUsdt
                        : s.txModeGrossUsdt,
                    prefixIcon: const Icon(Icons.monetization_on_outlined),
                    suffixText: 'USDT',
                    filled: true,
                    fillColor: AppColors.surfaceElevated,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _priceCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: s.unitPriceLyd,
                  prefixIcon: const Icon(Icons.price_change_outlined),
                  suffixIcon: suggested > 0
                      ? TextButton(
                          onPressed: () {
                            _priceCtrl.text = suggested.toStringAsFixed(2);
                          },
                          child: Text(
                            suggested.toStringAsFixed(2),
                            style: const TextStyle(
                              color: AppColors.binanceGold,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        )
                      : null,
                  filled: true,
                  fillColor: AppColors.surfaceElevated,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _feeCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: s.optionalFee,
                        filled: true,
                        fillColor: AppColors.surfaceElevated,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SegmentedButton<FeeCurrency>(
                    segments: const [
                      ButtonSegment(value: FeeCurrency.usdt, label: Text('USDT')),
                      ButtonSegment(value: FeeCurrency.lyd, label: Text('LYD')),
                    ],
                    selected: {_feeCurrency},
                    onSelectionChanged: (v) =>
                        setState(() => _feeCurrency = v.first),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _pickDateTime,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 18,
                        color: AppColors.binanceGold,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${s.dateAndTime}: ',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          lyStr.substring(0, 16),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _noteCtrl,
                decoration: InputDecoration(
                  labelText: s.noteOptional,
                  prefixIcon: const Icon(Icons.note_alt_outlined),
                  filled: true,
                  fillColor: AppColors.surfaceElevated,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.binanceGoldSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.binanceGold.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.txActualTotalLydLabel,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${resolved.totalLyd.toStringAsFixed(2)} ${s.lyd}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w900,
                            color: AppColors.binanceGold,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.txGrossBeforeFeeLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          '${resolved.grossUsdt.toStringAsFixed(4)} USDT',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          isInflow ? s.txNetAddedLabel : s.txNetDeductedLabel,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          '${resolved.netWalletUsdtDelta >= 0 ? '+' : ''}${resolved.netWalletUsdtDelta.toStringAsFixed(4)} USDT',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: isInflow
                                ? AppColors.buyGreen
                                : AppColors.sellRed,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.sellRed,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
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
                  s.saveTransaction,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
