import 'package:flutter_test/flutter_test.dart';
import 'package:usdt_lyd_tracker/models/price_snapshot.dart';
import 'package:usdt_lyd_tracker/models/wallet_transaction.dart';
import 'package:usdt_lyd_tracker/services/binance_receipt_parser.dart';

OcrLine _line(
  String text, {
  required double top,
  double left = 0.05,
  double right = 0.95,
  String colorHint = 'neutral',
}) =>
    OcrLine(
      text: text,
      left: left,
      top: top,
      right: right,
      bottom: top + 0.03,
      colorHint: colorHint,
    );

void main() {
  final fallbackNow = DateTime.utc(2026, 12, 27, 16, 0, 0);

  group('BinanceReceiptParser', () {
    test('parses Arabic BUY order preview (Image 1 exact values)', () {
      final scan = OcrScanResult(
        imagePath: '/tmp/buy_preview.jpg',
        width: 1080,
        height: 2400,
        fullText: 'USDT\nLYD 11.67\n500\n10 - 11928 LYD\nUSDT 42.78\nLYD 500\nLYD 11.67\nUSDT 42.78\nUSDT 42.84\nUSDT 0.06-',
        lines: [
          _line('USDT', top: 0.06),
          _line('LYD 11.67', top: 0.09),
          _line('500', top: 0.22),
          _line('10 - 11928 LYD', top: 0.29),
          _line('USDT 42.78', top: 0.35),
          // Bottom sheet Order Details
          _line('LYD 500', top: 0.72),
          _line('LYD 11.67', top: 0.76),
          _line('USDT 42.78', top: 0.80),
          _line('USDT 42.84', top: 0.84),
          _line('USDT 0.06-', top: 0.88),
        ],
      );

      final parsed = BinanceReceiptParser.parse(scan, fallbackNowUtc: fallbackNow);
      expect(parsed.screenKind, ReceiptScreenKind.orderPreview);
      expect(parsed.isValid, isTrue);
      expect(parsed.type, WalletTxType.buy);
      expect(parsed.totalLyd, closeTo(500.0, 1e-6));
      expect(parsed.priceLyd, closeTo(11.67, 1e-6));
      expect(parsed.grossUsdt, closeTo(42.84, 1e-6));
      expect(parsed.netUsdt, closeTo(42.78, 1e-6));
      expect(parsed.feeUsdt, closeTo(0.06, 1e-6));
      expect(parsed.mathVerified, isTrue);
      expect(parsed.directionCertain, isTrue);

      final tx = parsed.toWalletTransaction();
      expect(tx.totalLyd, closeTo(500.0, 1e-2));
      expect(tx.usdtAmount - tx.feeAmount, closeTo(42.78, 1e-2));
    });

    test('parses Arabic SELL order preview (Image 2 exact values + counterparty)', () {
      final scan = OcrScanResult(
        imagePath: '/tmp/sell_preview.jpg',
        width: 1080,
        height: 2400,
        fullText: 'USDT\nLYD 11.64\n300\nUSDT 44.56621371\nLYD 3491.3\nSAEDASARFEEL\nLYD 3491.3\nLYD 11.64\nUSDT 300\nUSDT 299.94\nUSDT 0.06',
        lines: [
          _line('USDT', top: 0.06),
          _line('LYD 11.64', top: 0.09),
          _line('300', top: 0.22),
          _line('USDT 44.56621371', top: 0.30),
          _line('LYD 3491.3', top: 0.36),
          _line('SAEDASARFEEL', top: 0.56),
          // Bottom sheet Order Details
          _line('LYD 3491.3', top: 0.72),
          _line('LYD 11.64', top: 0.76),
          _line('USDT 300', top: 0.80),
          _line('USDT 299.94', top: 0.84),
          _line('USDT 0.06', top: 0.88),
        ],
      );

      final parsed = BinanceReceiptParser.parse(scan, fallbackNowUtc: fallbackNow);
      expect(parsed.screenKind, ReceiptScreenKind.orderPreview);
      expect(parsed.isValid, isTrue);
      expect(parsed.type, WalletTxType.sell);
      expect(parsed.totalLyd, closeTo(3491.3, 1e-6));
      expect(parsed.priceLyd, closeTo(11.64, 1e-6));
      expect(parsed.grossUsdt, closeTo(299.94, 1e-6));
      expect(parsed.netUsdt, closeTo(300.0, 1e-6));
      expect(parsed.feeUsdt, closeTo(0.06, 1e-6));
      expect(parsed.counterparty, 'SAEDASARFEEL');
      expect(parsed.mathVerified, isTrue);
    });

    test('parses Arabic completed BUY receipt with orderNo, counterparty, and Libya timestamp', () {
      final scan = OcrScanResult(
        imagePath: '/tmp/completed_buy.jpg',
        width: 1080,
        height: 2400,
        fullText: 'USDT 12.06+\nUSDT\nLYD 142\nLYD 11.71\nUSDT 12.06\nUSDT 12.12\nUSDT 0.06-\n22970470440126742528\n13:49:47 27-12-2026\nABRAHEEMHASAN',
        lines: [
          _line('USDT 12.06+', top: 0.11),
          _line('USDT', top: 0.24, colorHint: 'green'),
          _line('LYD 142', top: 0.29),
          _line('LYD 11.71', top: 0.34),
          _line('USDT 12.06', top: 0.39),
          _line('USDT 12.12', top: 0.43),
          _line('USDT 0.06-', top: 0.47),
          _line('22970470440126742528', top: 0.56),
          _line('13:49:47 27-12-2026', top: 0.61),
          _line('ABRAHEEMHASAN', top: 0.66),
        ],
      );

      final parsed = BinanceReceiptParser.parse(scan, fallbackNowUtc: fallbackNow);
      expect(parsed.screenKind, ReceiptScreenKind.completedOrder);
      expect(parsed.isValid, isTrue);
      expect(parsed.type, WalletTxType.buy);
      expect(parsed.totalLyd, closeTo(142.0, 1e-6));
      expect(parsed.priceLyd, closeTo(11.71, 1e-6));
      expect(parsed.grossUsdt, closeTo(12.12, 1e-6));
      expect(parsed.netUsdt, closeTo(12.06, 1e-6));
      expect(parsed.feeUsdt, closeTo(0.06, 1e-6));
      expect(parsed.orderNo, '22970470440126742528');
      expect(parsed.counterparty, 'ABRAHEEMHASAN');
      expect(parsed.timestampFromReceipt, isTrue);
      // 13:49:47 Libya (UTC+2) -> 11:49:47 UTC
      expect(parsed.timestampUtc, DateTime.utc(2026, 12, 27, 11, 49, 47));
      expect(parsed.mathVerified, isTrue);
      expect(parsed.suggestedNote, 'Binance P2P #22970470440126742528 • ABRAHEEMHASAN');
    });

    test('parses English BUY preview and English completed SELL receipt with commas', () {
      final enBuy = OcrScanResult(
        imagePath: '/tmp/en_buy.jpg',
        width: 1080,
        height: 2400,
        fullText: 'Buy USDT\nYou Pay\n500.00 LYD\nPrice\n11.67 LYD\nYou Receive\n42.78 USDT\nVia Crypto\n42.84 USDT\nFee\n0.06 USDT',
        lines: [
          _line('Buy USDT', top: 0.06, colorHint: 'green'),
          _line('Order Details', top: 0.66),
          _line('You Pay', top: 0.72),
          _line('500.00 LYD', top: 0.72),
          _line('Price', top: 0.76),
          _line('11.67 LYD', top: 0.76),
          _line('You Receive', top: 0.80),
          _line('42.78 USDT', top: 0.80),
          _line('Via Crypto', top: 0.84),
          _line('42.84 USDT', top: 0.84),
          _line('Fee', top: 0.88),
          _line('0.06 USDT', top: 0.88),
        ],
      );
      final resBuy = BinanceReceiptParser.parse(enBuy, fallbackNowUtc: fallbackNow);
      expect(resBuy.type, WalletTxType.buy);
      expect(resBuy.totalLyd, closeTo(500.0, 1e-6));
      expect(resBuy.priceLyd, closeTo(11.67, 1e-6));
      expect(resBuy.feeUsdt, closeTo(0.06, 1e-6));
      expect(resBuy.mathVerified, isTrue);

      final enSell = OcrScanResult(
        imagePath: '/tmp/en_sell.jpg',
        width: 1080,
        height: 2400,
        fullText: 'Completed\n-300.00 USDT\nSell USDT\nYou Receive 3,491.30 LYD\nPrice 11.64 LYD\n299.94 USDT\n0.06 USDT\nOrder No. 22970470440126999999\nCreated Time 2026-12-27 14:15:00',
        lines: [
          _line('Completed', top: 0.08),
          _line('-300.00 USDT', top: 0.12),
          _line('Sell USDT', top: 0.24, colorHint: 'red'),
          _line('3,491.30 LYD', top: 0.29),
          _line('11.64 LYD', top: 0.34),
          _line('300.00 USDT', top: 0.39),
          _line('299.94 USDT', top: 0.43),
          _line('0.06 USDT', top: 0.47),
          _line('Order No. 22970470440126999999', top: 0.56),
          _line('Created Time 2026-12-27 14:15:00', top: 0.61),
        ],
      );
      final resSell = BinanceReceiptParser.parse(enSell, fallbackNowUtc: fallbackNow);
      expect(resSell.type, WalletTxType.sell);
      expect(resSell.totalLyd, closeTo(3491.3, 1e-6));
      expect(resSell.priceLyd, closeTo(11.64, 1e-6));
      expect(resSell.netUsdt, closeTo(300.0, 1e-6));
      expect(resSell.feeUsdt, closeTo(0.06, 1e-6));
      expect(resSell.timestampUtc, DateTime.utc(2026, 12, 27, 12, 15, 0));
      expect(resSell.mathVerified, isTrue);
    });

    test('detects direction on zero-fee Arabic preview via dimmed background receive row', () {
      final zeroFeeBuy = OcrScanResult(
        imagePath: '/tmp/zf_buy.jpg',
        width: 1080,
        height: 2400,
        fullText: 'USDT 10.00\nLYD 116.70\nLYD 11.67\nUSDT 10.00',
        lines: [
          _line('USDT 10.00', top: 0.35),
          _line('LYD 116.70', top: 0.72),
          _line('LYD 11.67', top: 0.76),
          _line('USDT 10.00', top: 0.80),
          _line('USDT 10.00', top: 0.84),
        ],
      );
      final rBuy = BinanceReceiptParser.parse(zeroFeeBuy, fallbackNowUtc: fallbackNow);
      expect(rBuy.type, WalletTxType.buy);
      expect(rBuy.directionCertain, isTrue);

      final zeroFeeSell = OcrScanResult(
        imagePath: '/tmp/zf_sell.jpg',
        width: 1080,
        height: 2400,
        fullText: 'LYD 116.40\nLYD 116.40\nLYD 11.64\nUSDT 10.00',
        lines: [
          _line('LYD 116.40', top: 0.35),
          _line('LYD 116.40', top: 0.72),
          _line('LYD 11.64', top: 0.76),
          _line('USDT 10.00', top: 0.80),
          _line('USDT 10.00', top: 0.84),
        ],
      );
      final rSell = BinanceReceiptParser.parse(zeroFeeSell, fallbackNowUtc: fallbackNow);
      expect(rSell.type, WalletTxType.sell);
      expect(rSell.directionCertain, isTrue);
    });

    test('findDuplicate detects matching orderNo and matching amount/price/time', () {
      final ts = DateTime.utc(2026, 12, 27, 11, 49, 47);
      final existing = [
        WalletTransaction(
          id: 1,
          timestampUtc: ts,
          timestampLibya: PriceSnapshot.formatLibyaTime(ts),
          type: WalletTxType.buy,
          usdtAmount: 12.12,
          priceLyd: 11.71,
          feeAmount: 0.06,
          note: 'Binance P2P #22970470440126742528 • ABRAHEEMHASAN',
        ),
      ];

      final byOrder = ParsedBinanceReceipt(
        imagePath: '/tmp/a.jpg',
        type: WalletTxType.buy,
        totalLyd: 142.0,
        priceLyd: 11.71,
        grossUsdt: 12.12,
        netUsdt: 12.06,
        feeUsdt: 0.06,
        timestampUtc: ts.add(const Duration(hours: 2)),
        timestampFromReceipt: true,
        orderNo: '22970470440126742528',
        suggestedNote: 'Binance P2P #22970470440126742528',
        screenKind: ReceiptScreenKind.completedOrder,
        mathVerified: true,
        directionCertain: true,
      );
      expect(BinanceReceiptParser.findDuplicate(byOrder, existing), isNotNull);

      final byTuple = byOrder.copyWith(
        orderNo: null,
        timestampUtc: ts.add(const Duration(minutes: 4)),
      );
      final tupleNoOrder = ParsedBinanceReceipt(
        imagePath: '/tmp/b.jpg',
        type: WalletTxType.buy,
        totalLyd: 141.93,
        priceLyd: 11.71,
        grossUsdt: 12.12,
        netUsdt: 12.06,
        feeUsdt: 0.06,
        timestampUtc: tupleNoOrderTs(ts),
        timestampFromReceipt: false,
        orderNo: null,
        suggestedNote: 'Binance P2P',
        screenKind: ReceiptScreenKind.orderPreview,
        mathVerified: true,
        directionCertain: true,
      );
      expect(byTuple.orderNo, isNotNull); // copyWith keeps non-null
      expect(BinanceReceiptParser.findDuplicate(tupleNoOrder, existing), isNotNull);
    });

    test('handles blank or unrelated image safely with isValid false', () {
      final blank = OcrScanResult(
        imagePath: '/tmp/blank.jpg',
        width: 1080,
        height: 1920,
        fullText: 'Hello world random screenshot',
        lines: [_line('Hello world random screenshot', top: 0.3)],
      );
      final parsed = BinanceReceiptParser.parse(blank, fallbackNowUtc: fallbackNow);
      expect(parsed.isValid, isFalse);
      expect(parsed.mathVerified, isFalse);
      expect(parsed.warningCode, 'incomplete');
    });
  });

  group('Real ML Kit emulator OCR outputs', () {
    test('parses real ML Kit output for test_1_buy.jpg (Arabic BUY preview)', () {
      final scan = OcrScanResult(
        imagePath: '/tmp/test_1_buy.jpg',
        width: 478,
        height: 1024,
        fullText: '',
        lines: [
          _line('(100', top: 0.016, left: 0.040),
          _line('asl s LYDX', top: 0.215, left: 0.077),
          _line('USDT 42.78', top: 0.307, left: 0.073),
          _line('LYD 500', top: 0.726, left: 0.040),
          _line('LYD 11.67', top: 0.767, left: 0.040),
          _line('USDT 42.78', top: 0.803, left: 0.040),
          _line('USDT Alys o', top: 0.045, left: 0.364),
          _line('LYD 11.67 ya', top: 0.080, left: 0.425),
          _line('USDT 42.84', top: 0.837, left: 0.040),
          _line('USDT 0.06-', top: 0.866, left: 0.038),
          _line('VD 5:57', top: 0.013, left: 0.766),
          _line('USDT Jly LYD Jsla', top: 0.149, left: 0.571),
          _line('500', top: 0.203, left: 0.768),
          _line('10-11928 LYD', top: 0.272, left: 0.682),
          _line('USDT ss', top: 0.762, left: 0.816),
        ],
      );
      final parsed = BinanceReceiptParser.parse(scan, fallbackNowUtc: fallbackNow);
      expect(parsed.screenKind, ReceiptScreenKind.orderPreview);
      expect(parsed.isValid, isTrue);
      expect(parsed.type, WalletTxType.buy);
      expect(parsed.totalLyd, closeTo(500.0, 1e-6));
      expect(parsed.priceLyd, closeTo(11.67, 1e-6));
      expect(parsed.grossUsdt, closeTo(42.84, 1e-6));
      expect(parsed.netUsdt, closeTo(42.78, 1e-6));
      expect(parsed.feeUsdt, closeTo(0.06, 1e-6));
      expect(parsed.mathVerified, isTrue);
      expect(parsed.warningCode, isNull);
    });

    test('parses real ML Kit output for test_2_sell.jpg (Arabic SELL preview)', () {
      final scan = OcrScanResult(
        imagePath: '/tmp/test_2_sell.jpg',
        width: 486,
        height: 1024,
        fullText: '',
        lines: [
          _line('(100,', top: 0.015, left: 0.039),
          _line('JS1 USDTX', top: 0.216, left: 0.074),
          _line('LYD 3491.3', top: 0.349, left: 0.076),
          _line('0018***0350', top: 0.437, left: 0.144),
          _line('LYD 3491.3', top: 0.738, left: 0.039),
          _line('LYD 11.64', top: 0.780, left: 0.039),
          _line('USDT 300', top: 0.813, left: 0.037),
          _line('USDT 299.94', top: 0.852, left: 0.039),
          _line('USDT 0.06', top: 0.886, left: 0.039),
          _line('USDT', top: 0.047, left: 0.407),
          _line('SLYD 11.64 yaul', top: 0.083, left: 0.377),
          _line('300', top: 0.206, left: 0.765),
          _line('usDT 44.,56621371 el', top: 0.308, left: 0.607),
          _line('SAEDASARFEEL', top: 0.593, left: 0.716),
          _line('USDT s', top: 0.776, left: 0.819),
        ],
      );
      final parsed = BinanceReceiptParser.parse(scan, fallbackNowUtc: fallbackNow);
      expect(parsed.screenKind, ReceiptScreenKind.orderPreview);
      expect(parsed.isValid, isTrue);
      expect(parsed.type, WalletTxType.sell);
      expect(parsed.totalLyd, closeTo(3491.3, 1e-6));
      expect(parsed.priceLyd, closeTo(11.64, 1e-6));
      expect(parsed.grossUsdt, closeTo(299.94, 1e-6));
      expect(parsed.netUsdt, closeTo(300.0, 1e-6));
      expect(parsed.feeUsdt, closeTo(0.06, 1e-6));
      expect(parsed.counterparty, 'SAEDASARFEEL');
      expect(parsed.mathVerified, isTrue);
      expect(parsed.warningCode, isNull);
    });

    test('parses real ML Kit output for test_3_completed.jpg (Arabic completed BUY)', () {
      final scan = OcrScanResult(
        imagePath: '/tmp/test_3_completed.jpg',
        width: 478,
        height: 1024,
        fullText: '',
        lines: [
          _line('45', top: 0.015, left: 0.046),
          _line('LYD 142', top: 0.290, left: 0.075),
          _line('LYD 11.71', top: 0.323, left: 0.075),
          _line('USDT 12.06', top: 0.364, left: 0.075),
          _line('USDT 12.12', top: 0.395, left: 0.075),
          _line('USDT 0.06-', top: 0.424, left: 0.075),
          _line('USDT 12.06+', top: 0.125, left: 0.301),
          _line('LYD a Jg', top: 0.465, left: 0.086),
          _line('22970470440126742528', top: 0.523, left: 0.128),
          _line('ABRAHEEMHASAN', top: 0.604, left: 0.075),
          _line('USDT Ass', top: 0.240, left: 0.745, colorHint: 'neutral'),
        ],
      );
      final parsed = BinanceReceiptParser.parse(scan, fallbackNowUtc: fallbackNow);
      expect(parsed.screenKind, ReceiptScreenKind.completedOrder);
      expect(parsed.isValid, isTrue);
      expect(parsed.type, WalletTxType.buy);
      expect(parsed.totalLyd, closeTo(142.0, 1e-6));
      expect(parsed.priceLyd, closeTo(11.71, 1e-6));
      expect(parsed.grossUsdt, closeTo(12.12, 1e-6));
      expect(parsed.netUsdt, closeTo(12.06, 1e-6));
      expect(parsed.feeUsdt, closeTo(0.06, 1e-6));
      expect(parsed.orderNo, '22970470440126742528');
      expect(parsed.counterparty, 'ABRAHEEMHASAN');
      expect(parsed.mathVerified, isTrue);
      expect(parsed.warningCode, isNull);
    });
  });
}

DateTime tupleNoOrderTs(DateTime ts) => ts.add(const Duration(minutes: 3));
