import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/models/app_settings.dart';
import 'package:usdt_lyd_tracker/models/chart_drawing.dart';
import 'package:usdt_lyd_tracker/models/p2p_order_book.dart';
import 'package:usdt_lyd_tracker/theme/app_theme.dart';
import 'package:usdt_lyd_tracker/widgets/pro_tradingview_html.dart';

void main() {
  group('5 App Themes & Default Price Source', () {
    test('all 5 themes apply distinct palettes to AppColors', () {
      AppTheme.apply('dark');
      final darkBg = AppColors.background;
      expect(AppColors.isLight, isFalse);

      AppTheme.apply('light');
      expect(AppColors.isLight, isTrue);
      expect(AppColors.background, isNot(darkBg));

      AppTheme.apply('gold');
      expect(AppColors.isLight, isFalse);
      expect(AppColors.background, isNot(darkBg));

      AppTheme.apply('silver');
      expect(AppColors.isLight, isTrue);

      AppTheme.apply('gray');
      expect(AppColors.isLight, isFalse);

      // Reset to dark for subsequent tests
      AppTheme.apply('dark');
    });

    test('AppSettings persists themeId and defaultPriceSource in backup JSON', () {
      const s = AppSettings(
        themeId: 'gold',
        defaultPriceSource: 'dollar2day',
      );
      final json = s.toBackupJson();
      expect(json['theme_id'], 'gold');
      expect(json['default_price_source'], 'dollar2day');

      final restored = const AppSettings().mergeFromBackupJson(json);
      expect(restored.themeId, 'gold');
      expect(restored.defaultPriceSource, 'dollar2day');
    });
  });

  group('P2POrderBookAnalyzer', () {
    final t1 = DateTime.utc(2027, 1, 2, 10, 0, 0);
    final t2 = DateTime.utc(2027, 1, 2, 10, 1, 0);

    final prev = P2POrderBookSnapshot(
      timestampUtc: t1,
      timestampLibya: '2027-01-02 12:00:00',
      buyAds: const [
        P2POrderAd(
          advNo: 'A1',
          tradeType: 'BUY',
          price: 11.20,
          tradableQuantity: 5000,
          minSingleTransAmount: 500,
          maxSingleTransAmount: 50000,
          advertiserName: 'WhaleA',
          monthOrderCount: 100,
          payMethods: ['Wahda Bank'],
          isMerchant: true,
        ),
        P2POrderAd(
          advNo: 'A2',
          tradeType: 'BUY',
          price: 11.25,
          tradableQuantity: 8000,
          minSingleTransAmount: 1000,
          maxSingleTransAmount: 80000,
          advertiserName: 'CancelTrader',
          monthOrderCount: 50,
          payMethods: ['Jumhouria'],
        ),
      ],
      sellAds: const [
        P2POrderAd(
          advNo: 'B1',
          tradeType: 'SELL',
          price: 11.12,
          tradableQuantity: 12000,
          minSingleTransAmount: 500,
          maxSingleTransAmount: 100000,
          advertiserName: 'BidWhale',
          monthOrderCount: 300,
          payMethods: ['Wahda Bank'],
          isMerchant: true,
        ),
      ],
    );

    final curr = P2POrderBookSnapshot(
      timestampUtc: t2,
      timestampLibya: '2027-01-02 12:01:00',
      buyAds: const [
        P2POrderAd(
          advNo: 'A1',
          tradeType: 'BUY',
          price: 11.22, // repriced +0.02 AND partially filled 1500 USDT
          tradableQuantity: 3500,
          minSingleTransAmount: 500,
          maxSingleTransAmount: 50000,
          advertiserName: 'WhaleA',
          monthOrderCount: 102,
          payMethods: ['Wahda Bank'],
          isMerchant: true,
        ),
        P2POrderAd(
          advNo: 'A3', // newly added
          tradeType: 'BUY',
          price: 11.26,
          tradableQuantity: 2500,
          minSingleTransAmount: 200,
          maxSingleTransAmount: 25000,
          advertiserName: 'NewMerchant',
          monthOrderCount: 80,
          payMethods: ['Wahda Bank'],
        ),
      ],
      sellAds: const [
        P2POrderAd(
          advNo: 'B1',
          tradeType: 'SELL',
          price: 11.12,
          tradableQuantity: 12000,
          minSingleTransAmount: 500,
          maxSingleTransAmount: 100000,
          advertiserName: 'BidWhale',
          monthOrderCount: 300,
          payMethods: ['Wahda Bank'],
          isMerchant: true,
        ),
      ],
    );

    test('diffs filled, cancelled, added, and repriced events accurately', () {
      final events = P2POrderBookAnalyzer.diffSnapshots(prev, curr);
      final types = events.map((e) => e.eventType).toSet();
      expect(types, contains(P2POrderEventType.filled));
      expect(types, contains(P2POrderEventType.cancelled));
      expect(types, contains(P2POrderEventType.added));
      expect(types, contains(P2POrderEventType.repriced));

      final filled = events.firstWhere((e) => e.eventType == P2POrderEventType.filled);
      expect(filled.deltaUsdt, closeTo(1500.0, 0.01));

      final cancelled = events.firstWhere((e) => e.eventType == P2POrderEventType.cancelled);
      expect(cancelled.advNo, 'A2');
      expect(cancelled.deltaUsdt, closeTo(8000.0, 0.01));
    });

    test('builds depth curves, liquidity wall map & slippage VWAP', () {
      final curves = P2POrderBookAnalyzer.buildDepthCurves(curr.sellAds, curr.buyAds);
      expect(curves.bids.length, 1);
      expect(curves.asks.length, 2);
      expect(curves.asks.last.cumulativeUsdt, closeTo(6000.0, 0.01));

      final liq = P2POrderBookAnalyzer.buildLiquidityMap(curr, bucketStep: 0.02);
      expect(liq.maxWallBelow?.priceLevel, closeTo(11.12, 0.01));
      expect(liq.maxWallAbove?.priceLevel, closeTo(11.22, 0.01));
      expect(liq.maxWallBelowPct, lessThan(0));
      expect(liq.maxWallAbovePct, greaterThan(0));

      final slip = P2POrderBookAnalyzer.estimateSlippage(
        curr.buyAds,
        5000,
        isBuyUsdt: true,
      );
      expect(slip.fullyFilled, isTrue);
      // 3500 @ 11.22 + 1500 @ 11.26 => VWAP = 11.232
      expect(slip.vwapPrice, closeTo(11.232, 0.001));
      expect(slip.ordersConsumed, 2);
    });
  });

  group('Chart Eraser, Drag Move & Precision Controls', () {
    test('DrawingTool includes eraser and HTML engine wires drag/nudge/eraser', () {
      expect(DrawingTool.values, contains(DrawingTool.eraser));
      final html = buildProTradingViewHtml('');
      expect(html, contains('applyChartTheme'));
      expect(html, contains('eraseAtPixel'));
      expect(html, contains('hitTestSelectedHandle'));
      expect(html, contains('nudge-btn'));
    });
  });
}
