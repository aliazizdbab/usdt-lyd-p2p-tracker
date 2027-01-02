import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/p2p_order_book.dart';
import '../services/binance_p2p_service.dart';
import '../services/database_service.dart';
import '../services/timezone_service.dart';
import '../theme/app_theme.dart';

class P2PDepthScreen extends StatefulWidget {
  const P2PDepthScreen({
    super.key,
    required this.strings,
    required this.githubRepo,
  });

  final AppStrings strings;
  final String githubRepo;

  @override
  State<P2PDepthScreen> createState() => _P2PDepthScreenState();
}

class _P2PDepthScreenState extends State<P2PDepthScreen> {
  final BinanceP2PService _p2p = BinanceP2PService();
  final DatabaseService _db = DatabaseService.instance;

  Timer? _liveTimer;
  int _subTab = 0; // 0: Order Book, 1: Depth Chart, 2: Trades/Cancelled, 3: Liq Map
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  P2POrderBookSnapshot? _liveSnap;
  P2POrderBookSnapshot? _refSnap; // null => Live mode
  List<P2POrderBookSnapshot> _savedSnapshots = const [];
  final List<P2POrderEvent> _sessionEvents = [];
  String? _selectedPayment;
  P2POrderEventType? _eventFilter;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final local = await _db.getP2pDepthSnapshots(limit: 250);
    if (mounted) {
      setState(() {
        _savedSnapshots = local;
        if (local.isNotEmpty) {
          _liveSnap = local.first;
          _sessionEvents.addAll(
            local.take(12).expand((s) => s.events).take(250),
          );
          _loading = false;
        }
      });
    }

    unawaited(_syncCloudArchive());
    await _fetchLiveNow();

    _liveTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && _refSnap == null) {
        unawaited(_fetchLiveNow(silent: true));
      }
    });
  }

  Future<void> _syncCloudArchive() async {
    try {
      final cloud = await _p2p.fetchCloudDepthArchive(widget.githubRepo);
      if (cloud.isNotEmpty) {
        await _db.upsertP2pDepthSnapshots(cloud);
        final updated = await _db.getP2pDepthSnapshots(limit: 300);
        if (mounted) {
          setState(() => _savedSnapshots = updated);
        }
      }
    } catch (_) {}
  }

  Future<void> _fetchLiveNow({bool silent = false}) async {
    if (_refreshing) return;
    if (mounted && !silent) setState(() => _refreshing = true);
    try {
      final prev = _liveSnap;
      final fresh = await _p2p.fetchFullOrderBook(pages: 2, rowsPerPage: 20);
      final events = P2POrderBookAnalyzer.diffSnapshots(prev, fresh);
      var filledSum = 0.0;
      var cancelledSum = 0.0;
      for (final ev in events) {
        if (ev.eventType == P2POrderEventType.filled) {
          filledSum += ev.deltaUsdt;
        } else if (ev.eventType == P2POrderEventType.cancelled) {
          cancelledSum += ev.deltaUsdt;
        }
      }
      final enriched = fresh.copyWith(
        events: events,
        filledUsdt: filledSum,
        cancelledUsdt: cancelledSum,
      );
      await _db.upsertP2pDepthSnapshot(enriched);
      final allSaved = await _db.getP2pDepthSnapshots(limit: 300);
      if (mounted) {
        setState(() {
          _liveSnap = enriched;
          _savedSnapshots = allSaved;
          if (events.isNotEmpty) {
            _sessionEvents.insertAll(0, events);
            if (_sessionEvents.length > 300) {
              _sessionEvents.removeRange(300, _sessionEvents.length);
            }
          }
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && !silent) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    _p2p.dispose();
    super.dispose();
  }

  P2POrderBookSnapshot? get _activeRaw => _refSnap ?? _liveSnap;
  P2POrderBookSnapshot? get _activeSnap =>
      _activeRaw?.filterByPayment(_selectedPayment);

  String _fmtUsdt(double v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(2)}M';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}K';
    return v.toStringAsFixed(v >= 10 ? 1 : 2);
  }

  Future<void> _openRefDatePicker() async {
    final s = widget.strings;
    final picked = await showModalBottomSheet<P2POrderBookSnapshot?>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.88,
        builder: (_, ctrl) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Icon(Icons.history_rounded, color: AppColors.binanceGold),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.pickRefDateTitle,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, null),
                    child: Text(
                      s.liveModeLabel,
                      style: TextStyle(
                        color: AppColors.buyGreen,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _savedSnapshots.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          s.noRefSnapshots,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: ctrl,
                      itemCount: _savedSnapshots.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final snap = _savedSnapshots[idx];
                        final isSel = _refSnap?.timestampUtc == snap.timestampUtc;
                        final localStr = AppTimezone.formatDateTimeMin(snap.timestampUtc);
                        return ListTile(
                          dense: true,
                          selected: isSel,
                          selectedTileColor: AppColors.binanceGoldSoft,
                          leading: Icon(
                            idx == 0
                                ? Icons.radio_button_checked_rounded
                                : Icons.schedule_rounded,
                            size: 18,
                            color: idx == 0
                                ? AppColors.buyGreen
                                : AppColors.binanceGold,
                          ),
                          title: Text(
                            localStr,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            'Mid: ${snap.midPrice.toStringAsFixed(2)}  •  '
                            '${s.isArabic ? "شراء" : "Bid"}: ${_fmtUsdt(snap.totalBidUsdt)}  •  '
                            '${s.isArabic ? "بيع" : "Ask"}: ${_fmtUsdt(snap.totalAskUsdt)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (snap.filledUsdt > 0)
                                Text(
                                  '+${_fmtUsdt(snap.filledUsdt)}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.buyGreen,
                                  ),
                                ),
                              if (snap.cancelledUsdt > 0)
                                Text(
                                  '-${_fmtUsdt(snap.cancelledUsdt)}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.sellRed,
                                  ),
                                ),
                            ],
                          ),
                          onTap: () => Navigator.pop(ctx, snap),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _refSnap = picked);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final snap = _activeSnap;
    final raw = _activeRaw;
    final payments = raw?.allPaymentMethods ?? const <String>[];

    if (_loading && snap == null) {
      return Center(
        child: CircularProgressIndicator(color: AppColors.binanceGold),
      );
    }

    return RefreshIndicator(
      color: AppColors.binanceGold,
      backgroundColor: AppColors.surfaceElevated,
      onRefresh: () async {
        setState(() => _refSnap = null);
        await _fetchLiveNow();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          // Header + Live/RefDate Switcher
          Row(
            children: [
              Icon(Icons.waterfall_chart_rounded,
                  color: AppColors.binanceGold, size: 20),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.p2pDepthTitle,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              _ModeBadgeBtn(
                label: _refSnap == null
                    ? s.liveModeLabel
                    : AppTimezone.formatShort(_refSnap!.timestampUtc),
                isLive: _refSnap == null,
                onTap: _openRefDatePicker,
              ),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => unawaited(_fetchLiveNow()),
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: _refreshing
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.binanceGold,
                          ),
                        )
                      : Icon(Icons.refresh_rounded,
                          size: 16, color: AppColors.binanceGold),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: TextStyle(fontSize: 11, color: AppColors.sellRed),
            ),
          ],

          // Reference date comparison banner vs Live
          if (_refSnap != null && _liveSnap != null) ...[
            const SizedBox(height: 8),
            _RefCompareBanner(
              strings: s,
              refSnap: _refSnap!,
              liveSnap: _liveSnap!,
              onBackToLive: () => setState(() => _refSnap = null),
            ),
          ],

          // Payment method filter chips
          if (payments.isNotEmpty) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _MiniChip(
                    label: s.allPaymentMethods,
                    selected: _selectedPayment == null,
                    onTap: () => setState(() => _selectedPayment = null),
                  ),
                  for (final pm in payments) ...[
                    const SizedBox(width: 6),
                    _MiniChip(
                      label: pm,
                      selected: _selectedPayment == pm,
                      onTap: () => setState(() => _selectedPayment = pm),
                    ),
                  ],
                ],
              ),
            ),
          ],

          // Summary KPIs + Bid/Ask Pressure Bar
          if (snap != null) ...[
            const SizedBox(height: 10),
            _PressureSummaryCard(
              strings: s,
              snap: snap,
              fmtUsdt: _fmtUsdt,
            ),
          ],

          // 4 Sub-Tabs (Binance / Coinglass layout)
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                for (final t in [
                  (0, s.subTabOrderBook),
                  (1, s.subTabDepthChart),
                  (2, s.subTabTradesFlow),
                  (3, s.subTabLiqMap),
                ])
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => setState(() => _subTab = t.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _subTab == t.$1
                              ? AppColors.binanceGold
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          t.$2,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: _subTab == t.$1
                                ? (AppColors.isLight
                                    ? Colors.white
                                    : AppColors.background)
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 10),
          if (snap == null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  s.isArabic ? 'لا توجد بيانات بعد' : 'No data yet',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            )
          else if (_subTab == 0)
            _buildOrderBookView(s, snap)
          else if (_subTab == 1)
            _buildDepthChartView(s, snap)
          else if (_subTab == 2)
            _buildTradesFlowView(s, snap)
          else
            _buildLiquidityMapView(s, snap),
        ],
      ),
    );
  }

  // ==================== SUB-TAB 1: ORDER BOOK ====================
  Widget _buildOrderBookView(AppStrings s, P2POrderBookSnapshot snap) {
    final bids = snap.sellAds; // Buyers of USDT (Green)
    final asks = snap.buyAds; // Sellers of USDT (Red)
    final rows = math.max(bids.length, asks.length).clamp(0, 25);
    final maxBidQ = bids.isEmpty
        ? 1.0
        : bids.map((e) => e.tradableQuantity).reduce(math.max);
    final maxAskQ = asks.isEmpty
        ? 1.0
        : asks.map((e) => e.tradableQuantity).reduce(math.max);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.isArabic ? 'الكمية (USDT)' : 'Bid Qty',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textMuted,
                      ),
                    ),
                    Text(
                      s.isArabic ? 'طلب (بيع P2P)' : 'Bid Price',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.buyGreen,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.isArabic ? 'عرض (شراء P2P)' : 'Ask Price',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.sellRed,
                      ),
                    ),
                    Text(
                      s.isArabic ? 'الكمية (USDT)' : 'Ask Qty',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 12),
          for (var i = 0; i < rows; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: i < bids.length
                        ? _OrderBookCell(
                            ad: bids[i],
                            ratio: (bids[i].tradableQuantity / maxBidQ)
                                .clamp(0.05, 1.0),
                            isBid: true,
                            fmtUsdt: _fmtUsdt,
                          )
                        : const SizedBox(height: 28),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: i < asks.length
                        ? _OrderBookCell(
                            ad: asks[i],
                            ratio: (asks[i].tradableQuantity / maxAskQ)
                                .clamp(0.05, 1.0),
                            isBid: false,
                            fmtUsdt: _fmtUsdt,
                          )
                        : const SizedBox(height: 28),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ==================== SUB-TAB 2: SUPPLY/DEMAND DEPTH CHART ====================
  Widget _buildDepthChartView(AppStrings s, P2POrderBookSnapshot snap) {
    final curves = P2POrderBookAnalyzer.buildDepthCurves(
      snap.sellAds,
      snap.buyAds,
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _LegendDot(
                color: AppColors.buyGreen,
                label: '${s.isArabic ? "الطلب (شراء)" : "Bids"}: ${_fmtUsdt(snap.totalBidUsdt)} USDT',
              ),
              const SizedBox(width: 14),
              _LegendDot(
                color: AppColors.sellRed,
                label: '${s.isArabic ? "العرض (بيع)" : "Asks"}: ${_fmtUsdt(snap.totalAskUsdt)} USDT',
              ),
            ],
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              'Mid: ${snap.midPrice.toStringAsFixed(2)}  •  '
              '${s.spread}: ${snap.spread.toStringAsFixed(2)} (${snap.spreadPct.toStringAsFixed(2)}%)',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.binanceGold,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 260,
            child: CustomPaint(
              painter: _DepthChartPainter(
                bids: curves.bids,
                asks: curves.asks,
                midPrice: snap.midPrice,
                bidColor: AppColors.buyGreen,
                askColor: AppColors.sellRed,
                gridColor: AppColors.border,
                textColor: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== SUB-TAB 3: FILLED & CANCELLED ORDERS TAPE ====================
  Widget _buildTradesFlowView(AppStrings s, P2POrderBookSnapshot snap) {
    final sourceEvents =
        _refSnap != null ? snap.events : _sessionEvents;

    var filledTotal = 0.0;
    var cancelledTotal = 0.0;
    var addedCount = 0;
    var repricedCount = 0;
    for (final ev in sourceEvents) {
      switch (ev.eventType) {
        case P2POrderEventType.filled:
          filledTotal += ev.deltaUsdt;
        case P2POrderEventType.cancelled:
          cancelledTotal += ev.deltaUsdt;
        case P2POrderEventType.added:
          addedCount++;
        case P2POrderEventType.repriced:
          repricedCount++;
      }
    }

    final visible = _eventFilter == null
        ? sourceEvents
        : sourceEvents.where((e) => e.eventType == _eventFilter).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Summary KPIs
        Row(
          children: [
            Expanded(
              child: _FlowKpiCard(
                label: s.filledEstLabel,
                value: '${_fmtUsdt(filledTotal)} USDT',
                color: AppColors.buyGreen,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _FlowKpiCard(
                label: s.cancelledEstLabel,
                value: '${_fmtUsdt(cancelledTotal)} USDT',
                color: AppColors.sellRed,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _FlowKpiCard(
                label: s.addedOrdersLabel,
                value: '$addedCount',
                color: AppColors.infoBlue,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _FlowKpiCard(
                label: s.repricedOrdersLabel,
                value: '$repricedCount',
                color: AppColors.binanceGold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _MiniChip(
                label: s.allSources,
                selected: _eventFilter == null,
                onTap: () => setState(() => _eventFilter = null),
              ),
              const SizedBox(width: 6),
              _MiniChip(
                label: s.filledEstLabel,
                selected: _eventFilter == P2POrderEventType.filled,
                onTap: () => setState(() => _eventFilter = P2POrderEventType.filled),
              ),
              const SizedBox(width: 6),
              _MiniChip(
                label: s.cancelledEstLabel,
                selected: _eventFilter == P2POrderEventType.cancelled,
                onTap: () => setState(() => _eventFilter = P2POrderEventType.cancelled),
              ),
              const SizedBox(width: 6),
              _MiniChip(
                label: s.addedOrdersLabel,
                selected: _eventFilter == P2POrderEventType.added,
                onTap: () => setState(() => _eventFilter = P2POrderEventType.added),
              ),
              const SizedBox(width: 6),
              _MiniChip(
                label: s.repricedOrdersLabel,
                selected: _eventFilter == P2POrderEventType.repriced,
                onTap: () => setState(() => _eventFilter = P2POrderEventType.repriced),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: visible.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    s.isArabic
                        ? 'جاري رصد تغيرات السوق تلقائياً كل 20 ثانية — ستظهر الطلبات المنفذة والملغاة هنا فور رصدها.'
                        : 'Monitoring live P2P book every 20s — filled & cancelled changes appear here automatically.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                )
              : Column(
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 54,
                          child: Text(
                            s.isArabic ? 'الوقت' : 'Time',
                            style: TextStyle(
                                fontSize: 10, color: AppColors.textMuted),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            s.isArabic ? 'الحالة / التاجر' : 'Status / Trader',
                            style: TextStyle(
                                fontSize: 10, color: AppColors.textMuted),
                          ),
                        ),
                        SizedBox(
                          width: 56,
                          child: Text(
                            s.isArabic ? 'السعر' : 'Price',
                            textAlign: TextAlign.end,
                            style: TextStyle(
                                fontSize: 10, color: AppColors.textMuted),
                          ),
                        ),
                        SizedBox(
                          width: 68,
                          child: Text(
                            'USDT',
                            textAlign: TextAlign.end,
                            style: TextStyle(
                                fontSize: 10, color: AppColors.textMuted),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 10),
                    for (final ev in visible.take(60)) _buildEventRow(s, ev),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildEventRow(AppStrings s, P2POrderEvent ev) {
    final (badge, color) = switch (ev.eventType) {
      P2POrderEventType.filled => (
          s.isArabic ? 'منفّذ' : 'Filled',
          AppColors.buyGreen,
        ),
      P2POrderEventType.cancelled => (
          s.isArabic ? 'ملغي' : 'Cancel',
          AppColors.sellRed,
        ),
      P2POrderEventType.added => (
          s.isArabic ? 'جديد' : 'New',
          AppColors.infoBlue,
        ),
      P2POrderEventType.repriced => (
          s.isArabic ? 'تعديل' : 'Reprice',
          AppColors.binanceGold,
        ),
    };
    final tStr = AppTimezone.formatClock(ev.timestampUtc);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 54,
            child: Text(
              tStr,
              style: TextStyle(
                fontSize: 10.5,
                color: AppColors.textMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    ev.advertiserName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 56,
            child: Text(
              ev.price.toStringAsFixed(2),
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: ev.side == 'SELL'
                    ? AppColors.buyGreen
                    : AppColors.sellRed,
              ),
            ),
          ),
          SizedBox(
            width: 68,
            child: Text(
              _fmtUsdt(ev.deltaUsdt),
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== SUB-TAB 4: LIQUIDITY WALL MAP + SLIPPAGE + WHALES ====================
  Widget _buildLiquidityMapView(AppStrings s, P2POrderBookSnapshot snap) {
    final liq = P2POrderBookAnalyzer.buildLiquidityMap(snap, bucketStep: 0.02);
    final sizes = const [1000.0, 5000.0, 10000.0, 25000.0];
    final buySlips = [
      for (final sz in sizes)
        P2POrderBookAnalyzer.estimateSlippage(snap.buyAds, sz, isBuyUsdt: true),
    ];
    final sellSlips = [
      for (final sz in sizes)
        P2POrderBookAnalyzer.estimateSlippage(snap.sellAds, sz, isBuyUsdt: false),
    ];
    final bidWhales = P2POrderBookAnalyzer.computeWhaleStats(snap.sellAds);
    final askWhales = P2POrderBookAnalyzer.computeWhaleStats(snap.buyAds);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Coinglass-style Max Wall Below & Max Wall Above
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: AppColors.buyGreen,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                '${s.maxWallBelow} • ${_fmtUsdt(liq.maxWallBelow?.totalUsdt ?? 0)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Text(
                              liq.maxWallBelow != null
                                  ? liq.maxWallBelow!.priceLevel.toStringAsFixed(2)
                                  : '--',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '${liq.maxWallBelowPct.toStringAsFixed(2)}%',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.buyGreen,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: AppColors.sellRed,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                '${s.maxWallAbove} • ${_fmtUsdt(liq.maxWallAbove?.totalUsdt ?? 0)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Text(
                              liq.maxWallAbove != null
                                  ? liq.maxWallAbove!.priceLevel.toStringAsFixed(2)
                                  : '--',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '+${liq.maxWallAbovePct.abs().toStringAsFixed(2)}%',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.sellRed,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 230,
                child: CustomPaint(
                  painter: _LiquidityWallMapPainter(
                    map: liq,
                    buyColor: AppColors.buyGreen,
                    sellColor: AppColors.sellRed,
                    gridColor: AppColors.border,
                    textColor: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                alignment: WrapAlignment.center,
                children: [
                  _LegendDot(
                    color: const Color(0xFFF97316),
                    label: s.isArabic ? 'حيتان (+10K)' : 'Whale 10K+',
                  ),
                  _LegendDot(
                    color: const Color(0xFFFACC15),
                    label: s.isArabic ? 'كبار (2K-10K)' : 'Large 2K-10K',
                  ),
                  _LegendDot(
                    color: const Color(0xFF3B82F6),
                    label: s.isArabic ? 'متوسط (500-2K)' : 'Mid 500-2K',
                  ),
                  _LegendDot(
                    color: const Color(0xFF06B6D4),
                    label: s.isArabic ? 'صغير (<500)' : 'Small <500',
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),
        // Slippage & Execution Impact Table
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.slippageCalcTitle,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  SizedBox(
                    width: 68,
                    child: Text(
                      s.isArabic ? 'المبلغ' : 'Order',
                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      s.isArabic ? 'متوسط الشراء (انزلاق)' : 'Buy VWAP (Slip)',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.buyGreen),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      s.isArabic ? 'متوسط البيع (انزلاق)' : 'Sell VWAP (Slip)',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.sellRed),
                    ),
                  ),
                ],
              ),
              const Divider(height: 12),
              for (var i = 0; i < sizes.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 68,
                        child: Text(
                          '${_fmtUsdt(sizes[i])} \$',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.binanceGold,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          buySlips[i].vwapPrice > 0
                              ? '${buySlips[i].vwapPrice.toStringAsFixed(2)} (${buySlips[i].slippagePct.toStringAsFixed(2)}%)'
                              : '--',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: buySlips[i].fullyFilled
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          sellSlips[i].vwapPrice > 0
                              ? '${sellSlips[i].vwapPrice.toStringAsFixed(2)} (${sellSlips[i].slippagePct.toStringAsFixed(2)}%)'
                              : '--',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: sellSlips[i].fullyFilled
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 10),
        // Whale Concentration Card
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.whaleConcentrationTitle,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _WhaleCol(
                      title: s.isArabic ? 'جانب الطلب (شراء)' : 'Bids Side',
                      stats: bidWhales,
                      color: AppColors.buyGreen,
                      isArabic: s.isArabic,
                      fmtUsdt: _fmtUsdt,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _WhaleCol(
                      title: s.isArabic ? 'جانب العرض (بيع)' : 'Asks Side',
                      stats: askWhales,
                      color: AppColors.sellRed,
                      isArabic: s.isArabic,
                      fmtUsdt: _fmtUsdt,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ModeBadgeBtn extends StatelessWidget {
  const _ModeBadgeBtn({
    required this.label,
    required this.isLive,
    required this.onTap,
  });

  final String label;
  final bool isLive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isLive ? AppColors.buyGreenSoft : AppColors.binanceGoldSoft,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isLive ? AppColors.buyGreen : AppColors.binanceGold,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isLive ? Icons.sensors_rounded : Icons.history_rounded,
              size: 13,
              color: isLive ? AppColors.buyGreen : AppColors.binanceGold,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: isLive ? AppColors.buyGreen : AppColors.binanceGold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RefCompareBanner extends StatelessWidget {
  const _RefCompareBanner({
    required this.strings,
    required this.refSnap,
    required this.liveSnap,
    required this.onBackToLive,
  });

  final AppStrings strings;
  final P2POrderBookSnapshot refSnap;
  final P2POrderBookSnapshot liveSnap;
  final VoidCallback onBackToLive;

  @override
  Widget build(BuildContext context) {
    final diff = liveSnap.midPrice - refSnap.midPrice;
    final pct = refSnap.midPrice > 0 ? (diff / refSnap.midPrice) * 100 : 0.0;
    final sign = diff >= 0 ? '+' : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.binanceGoldSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.binanceGold),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              strings.isArabic
                  ? 'مقارنة بالتاريخ المرجعي: السعر الحالي ${liveSnap.midPrice.toStringAsFixed(2)} ($sign${diff.toStringAsFixed(2)} / $sign${pct.toStringAsFixed(2)}%)'
                  : 'vs Live: ${liveSnap.midPrice.toStringAsFixed(2)} ($sign${diff.toStringAsFixed(2)} / $sign${pct.toStringAsFixed(2)}%)',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          TextButton(
            onPressed: onBackToLive,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(
              strings.liveModeLabel,
              style: TextStyle(
                color: AppColors.binanceGold,
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PressureSummaryCard extends StatelessWidget {
  const _PressureSummaryCard({
    required this.strings,
    required this.snap,
    required this.fmtUsdt,
  });

  final AppStrings strings;
  final P2POrderBookSnapshot snap;
  final String Function(double) fmtUsdt;

  @override
  Widget build(BuildContext context) {
    final bidPct = snap.bidPressurePct.clamp(2.0, 98.0);
    final askPct = 100.0 - bidPct;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.buyLiquidityLabel,
                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                    ),
                    Text(
                      '${fmtUsdt(snap.totalBidUsdt)} USDT',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: AppColors.buyGreen,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                children: [
                  Text(
                    'Mid / ${strings.spread}',
                    style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                  ),
                  Text(
                    '${snap.midPrice.toStringAsFixed(2)} (${snap.spreadPct.toStringAsFixed(2)}%)',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.binanceGold,
                    ),
                  ),
                ],
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      strings.sellLiquidityLabel,
                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                    ),
                    Text(
                      '${fmtUsdt(snap.totalAskUsdt)} USDT',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: AppColors.sellRed,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                '${bidPct.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.buyGreen,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 7,
                    child: Row(
                      children: [
                        Expanded(
                          flex: bidPct.round(),
                          child: Container(color: AppColors.buyGreen),
                        ),
                        Expanded(
                          flex: askPct.round(),
                          child: Container(color: AppColors.sellRed),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${askPct.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.sellRed,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OrderBookCell extends StatelessWidget {
  const _OrderBookCell({
    required this.ad,
    required this.ratio,
    required this.isBid,
    required this.fmtUsdt,
  });

  final P2POrderAd ad;
  final double ratio;
  final bool isBid;
  final String Function(double) fmtUsdt;

  @override
  Widget build(BuildContext context) {
    final accent = isBid ? AppColors.buyGreen : AppColors.sellRed;
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: Stack(
        children: [
          Positioned.fill(
            child: Align(
              alignment: isBid ? Alignment.centerRight : Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: ratio,
                child: Container(color: accent.withValues(alpha: 0.16)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: isBid
                  ? [
                      Text(
                        fmtUsdt(ad.tradableQuantity),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        ad.price.toStringAsFixed(2),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ]
                  : [
                      Text(
                        ad.price.toStringAsFixed(2),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        fmtUsdt(ad.tradableQuantity),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FlowKpiCard extends StatelessWidget {
  const _FlowKpiCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _WhaleCol extends StatelessWidget {
  const _WhaleCol({
    required this.title,
    required this.stats,
    required this.color,
    required this.isArabic,
    required this.fmtUsdt,
  });

  final String title;
  final P2PWhaleStats stats;
  final Color color;
  final bool isArabic;
  final String Function(double) fmtUsdt;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${isArabic ? "حصة أكبر 3 تجار" : "Top 3 Share"}: ${stats.top3SharePct.toStringAsFixed(1)}%',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          Text(
            '${isArabic ? "حيتان (+5K)" : "Whales 5K+"}: ${stats.whaleCount}',
            style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
          ),
          Text(
            '${isArabic ? "متوسط الإعلان" : "Avg Ad"}: ${fmtUsdt(stats.avgAdSizeUsdt)} \$',
            style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({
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
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.binanceGold : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.binanceGold : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected
                ? (AppColors.isLight ? Colors.white : AppColors.background)
                : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _DepthChartPainter extends CustomPainter {
  _DepthChartPainter({
    required this.bids,
    required this.asks,
    required this.midPrice,
    required this.bidColor,
    required this.askColor,
    required this.gridColor,
    required this.textColor,
  });

  final List<P2PDepthPoint> bids;
  final List<P2PDepthPoint> asks;
  final double midPrice;
  final Color bidColor;
  final Color askColor;
  final Color gridColor;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (bids.isEmpty && asks.isEmpty) return;
    const padL = 8.0, padR = 46.0, padT = 10.0, padB = 24.0;
    final w = size.width - padL - padR;
    final h = size.height - padT - padB;
    if (w <= 10 || h <= 10) return;

    final minP = bids.isNotEmpty
        ? bids.first.price
        : (asks.isNotEmpty ? asks.first.price * 0.98 : 0.0);
    final maxP = asks.isNotEmpty
        ? asks.last.price
        : (bids.isNotEmpty ? bids.last.price * 1.02 : 1.0);
    final pSpan = math.max(0.02, maxP - minP);

    final maxCum = math.max(
      bids.isNotEmpty ? bids.first.cumulativeUsdt : 1.0,
      asks.isNotEmpty ? asks.last.cumulativeUsdt : 1.0,
    );

    double xOf(double p) => padL + ((p - minP) / pSpan) * w;
    double yOf(double c) => padT + h - (c / maxCum) * h;

    // Horizontal grid lines + right Y labels
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.45)
      ..strokeWidth = 0.8;
    for (var i = 0; i <= 4; i++) {
      final y = padT + (h * i / 4);
      canvas.drawLine(Offset(padL, y), Offset(padL + w, y), gridPaint);
      final val = maxCum * (1 - i / 4);
      final lbl = val >= 1000
          ? '${(val / 1000).toStringAsFixed(1)}K'
          : val.toStringAsFixed(0);
      _drawText(canvas, lbl, Offset(padL + w + 4, y - 6), textColor, 9);
    }

    // Bid stepped curve (Green)
    if (bids.isNotEmpty) {
      final line = Path();
      final fill = Path();
      fill.moveTo(xOf(bids.first.price), padT + h);
      for (var i = 0; i < bids.length; i++) {
        final x = xOf(bids[i].price);
        final y = yOf(bids[i].cumulativeUsdt);
        if (i == 0) {
          line.moveTo(x, y);
          fill.lineTo(x, y);
        } else {
          line.lineTo(x, yOf(bids[i - 1].cumulativeUsdt));
          line.lineTo(x, y);
          fill.lineTo(x, yOf(bids[i - 1].cumulativeUsdt));
          fill.lineTo(x, y);
        }
      }
      fill.lineTo(xOf(bids.last.price), padT + h);
      fill.close();
      canvas.drawPath(
        fill,
        Paint()..color = bidColor.withValues(alpha: 0.22),
      );
      canvas.drawPath(
        line,
        Paint()
          ..color = bidColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    // Ask stepped curve (Red)
    if (asks.isNotEmpty) {
      final line = Path();
      final fill = Path();
      fill.moveTo(xOf(asks.first.price), padT + h);
      for (var i = 0; i < asks.length; i++) {
        final x = xOf(asks[i].price);
        final y = yOf(asks[i].cumulativeUsdt);
        if (i == 0) {
          line.moveTo(x, y);
          fill.lineTo(x, y);
        } else {
          line.lineTo(x, yOf(asks[i - 1].cumulativeUsdt));
          line.lineTo(x, y);
          fill.lineTo(x, yOf(asks[i - 1].cumulativeUsdt));
          fill.lineTo(x, y);
        }
      }
      fill.lineTo(xOf(asks.last.price), padT + h);
      fill.close();
      canvas.drawPath(
        fill,
        Paint()..color = askColor.withValues(alpha: 0.22),
      );
      canvas.drawPath(
        line,
        Paint()
          ..color = askColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    // Mid-price dashed vertical line
    if (midPrice >= minP && midPrice <= maxP) {
      final mx = xOf(midPrice);
      canvas.drawLine(
        Offset(mx, padT),
        Offset(mx, padT + h),
        Paint()
          ..color = textColor.withValues(alpha: 0.5)
          ..strokeWidth = 1.0,
      );
      _drawText(
        canvas,
        midPrice.toStringAsFixed(2),
        Offset(mx - 16, padT + h + 6),
        textColor,
        9.5,
      );
    }
    _drawText(canvas, minP.toStringAsFixed(2), Offset(padL, padT + h + 6),
        textColor, 9);
    _drawText(canvas, maxP.toStringAsFixed(2),
        Offset(padL + w - 28, padT + h + 6), textColor, 9);
  }

  void _drawText(Canvas c, String t, Offset o, Color col, double sz) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(color: col, fontSize: sz, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, o);
  }

  @override
  bool shouldRepaint(covariant _DepthChartPainter oldDelegate) => true;
}

class _LiquidityWallMapPainter extends CustomPainter {
  _LiquidityWallMapPainter({
    required this.map,
    required this.buyColor,
    required this.sellColor,
    required this.gridColor,
    required this.textColor,
  });

  final P2PLiquidityMapResult map;
  final Color buyColor;
  final Color sellColor;
  final Color gridColor;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    final buckets = map.buckets;
    if (buckets.isEmpty) return;
    const padL = 8.0, padR = 46.0, padT = 16.0, padB = 22.0;
    final w = size.width - padL - padR;
    final h = size.height - padT - padB;
    if (w <= 10 || h <= 10) return;

    final maxBar = buckets.map((b) => b.totalUsdt).reduce(math.max);
    final maxCum = math.max(map.totalBelowUsdt, map.totalAboveUsdt);
    final barW = math.max(3.0, (w / buckets.length) * 0.72);

    // Grid
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.4)
      ..strokeWidth = 0.8;
    for (var i = 0; i <= 3; i++) {
      final y = padT + h * i / 3;
      canvas.drawLine(Offset(padL, y), Offset(padL + w, y), gridPaint);
      final v = maxCum * (1 - i / 3);
      final lbl = v >= 1000 ? '${(v / 1000).toStringAsFixed(0)}K' : v.toStringAsFixed(0);
      _drawText(canvas, lbl, Offset(padL + w + 4, y - 5), textColor, 8.5);
    }

    final belowPath = Path();
    final abovePath = Path();
    var startedBelow = false;
    var startedAbove = false;
    double? midX;

    for (var i = 0; i < buckets.length; i++) {
      final b = buckets[i];
      final cx = padL + ((i + 0.5) / buckets.length) * w;
      if (midX == null && b.side == 'BUY') {
        midX = cx - (w / buckets.length) * 0.5;
      }

      // Draw stacked tier bar (Small -> Mid -> Large -> Whale)
      var baseY = padT + h;
      final tiers = [
        (b.smallUsdt, const Color(0xFF06B6D4)),
        (b.midUsdt, const Color(0xFF3B82F6)),
        (b.largeUsdt, const Color(0xFFFACC15)),
        (b.whaleUsdt, const Color(0xFFF97316)),
      ];
      for (final t in tiers) {
        if (t.$1 <= 0) continue;
        final bh = (t.$1 / math.max(1.0, maxBar)) * (h * 0.86);
        canvas.drawRect(
          Rect.fromLTWH(cx - barW / 2, baseY - bh, barW, bh),
          Paint()..color = t.$2,
        );
        baseY -= bh;
      }

      // Cumulative curve
      final cy = padT + h - (b.cumulativeUsdt / math.max(1.0, maxCum)) * h;
      if (b.side == 'SELL') {
        if (!startedBelow) {
          belowPath.moveTo(cx, cy);
          startedBelow = true;
        } else {
          belowPath.lineTo(cx, cy);
        }
      } else {
        if (!startedAbove) {
          abovePath.moveTo(cx, cy);
          startedAbove = true;
        } else {
          abovePath.lineTo(cx, cy);
        }
      }
    }

    if (startedBelow) {
      canvas.drawPath(
        belowPath,
        Paint()
          ..color = buyColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }
    if (startedAbove) {
      canvas.drawPath(
        abovePath,
        Paint()
          ..color = sellColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }

    // Center Mid-price tag
    final mx = midX ?? (padL + w * 0.5);
    canvas.drawLine(
      Offset(mx, padT),
      Offset(mx, padT + h),
      Paint()
        ..color = textColor.withValues(alpha: 0.7)
        ..strokeWidth = 1.0,
    );
    _drawText(
      canvas,
      map.midPrice.toStringAsFixed(2),
      Offset(mx - 16, 2),
      textColor,
      9.5,
    );
    _drawText(
      canvas,
      buckets.first.priceLevel.toStringAsFixed(2),
      Offset(padL, padT + h + 5),
      textColor,
      8.5,
    );
    _drawText(
      canvas,
      buckets.last.priceLevel.toStringAsFixed(2),
      Offset(padL + w - 28, padT + h + 5),
      textColor,
      8.5,
    );
  }

  void _drawText(Canvas c, String t, Offset o, Color col, double sz) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(color: col, fontSize: sz, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, o);
  }

  @override
  bool shouldRepaint(covariant _LiquidityWallMapPainter oldDelegate) => true;
}
