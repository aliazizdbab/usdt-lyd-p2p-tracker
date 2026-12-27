import 'dart:math' as math;

import '../models/price_snapshot.dart';
import '../models/wallet_transaction.dart';
import 'wallet_calculator.dart';

class OcrLine {
  const OcrLine({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.colorHint = 'neutral',
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final String colorHint;

  factory OcrLine.fromMap(Map<Object?, Object?> map) => OcrLine(
        text: (map['text'] as String?) ?? '',
        left: (map['left'] as num?)?.toDouble() ?? 0.0,
        top: (map['top'] as num?)?.toDouble() ?? 0.0,
        right: (map['right'] as num?)?.toDouble() ?? 1.0,
        bottom: (map['bottom'] as num?)?.toDouble() ?? 0.0,
        colorHint: (map['colorHint'] as String?) ?? 'neutral',
      );
}

class OcrScanResult {
  const OcrScanResult({
    required this.imagePath,
    required this.width,
    required this.height,
    this.fileModifiedMs,
    required this.fullText,
    required this.lines,
  });

  final String imagePath;
  final int width;
  final int height;
  final int? fileModifiedMs;
  final String fullText;
  final List<OcrLine> lines;
}

enum ReceiptScreenKind { orderPreview, completedOrder, unknown }

class ParsedBinanceReceipt {
  const ParsedBinanceReceipt({
    required this.imagePath,
    required this.type,
    required this.totalLyd,
    required this.priceLyd,
    required this.grossUsdt,
    required this.netUsdt,
    required this.feeUsdt,
    required this.timestampUtc,
    required this.timestampFromReceipt,
    this.orderNo,
    this.counterparty,
    required this.suggestedNote,
    required this.screenKind,
    required this.mathVerified,
    required this.directionCertain,
    this.warningCode,
  });

  final String imagePath;
  final WalletTxType type;
  final double totalLyd;
  final double priceLyd;
  final double grossUsdt;
  final double netUsdt;
  final double feeUsdt;
  final DateTime timestampUtc;
  final bool timestampFromReceipt;
  final String? orderNo;
  final String? counterparty;
  final String suggestedNote;
  final ReceiptScreenKind screenKind;
  final bool mathVerified;
  final bool directionCertain;
  final String? warningCode;

  bool get isValid => totalLyd > 0 && priceLyd > 0 && grossUsdt > 0;

  ParsedBinanceReceipt copyWith({
    WalletTxType? type,
    double? totalLyd,
    double? priceLyd,
    double? grossUsdt,
    double? netUsdt,
    double? feeUsdt,
    DateTime? timestampUtc,
    bool? timestampFromReceipt,
    String? orderNo,
    String? counterparty,
    String? suggestedNote,
    ReceiptScreenKind? screenKind,
    bool? mathVerified,
    bool? directionCertain,
    String? warningCode,
  }) =>
      ParsedBinanceReceipt(
        imagePath: imagePath,
        type: type ?? this.type,
        totalLyd: totalLyd ?? this.totalLyd,
        priceLyd: priceLyd ?? this.priceLyd,
        grossUsdt: grossUsdt ?? this.grossUsdt,
        netUsdt: netUsdt ?? this.netUsdt,
        feeUsdt: feeUsdt ?? this.feeUsdt,
        timestampUtc: timestampUtc ?? this.timestampUtc,
        timestampFromReceipt: timestampFromReceipt ?? this.timestampFromReceipt,
        orderNo: orderNo ?? this.orderNo,
        counterparty: counterparty ?? this.counterparty,
        suggestedNote: suggestedNote ?? this.suggestedNote,
        screenKind: screenKind ?? this.screenKind,
        mathVerified: mathVerified ?? this.mathVerified,
        directionCertain: directionCertain ?? this.directionCertain,
        warningCode: warningCode ?? this.warningCode,
      );

  WalletTransaction toWalletTransaction() {
    final resolved = WalletCalculator.resolveInput(
      type: type,
      mode: TxEntryMode.byLydTotal,
      inputValue: totalLyd,
      priceLyd: priceLyd,
      feeAmount: feeUsdt,
      feeCurrency: FeeCurrency.usdt,
    );
    return WalletTransaction(
      timestampUtc: timestampUtc.toUtc(),
      timestampLibya: PriceSnapshot.formatLibyaTime(timestampUtc.toUtc()),
      type: type,
      usdtAmount: resolved.grossUsdt,
      priceLyd: resolved.priceLyd,
      feeAmount: resolved.feeAmount,
      feeCurrency: FeeCurrency.usdt,
      note: suggestedNote,
    );
  }
}

class _AmountToken {
  const _AmountToken({
    required this.value,
    required this.rawText,
    required this.hasPlus,
    required this.hasMinus,
    required this.top,
    required this.left,
    required this.colorHint,
  });

  final double value;
  final String rawText;
  final bool hasPlus;
  final bool hasMinus;
  final double top;
  final double left;
  final String colorHint;
}

class BinanceReceiptParser {
  BinanceReceiptParser._();

  static final RegExp _rangePattern = RegExp(
    r'\d[\d.,]*\s*-\s*\d[\d.,]*',
  );

  static final RegExp _orderNoPattern = RegExp(r'\b\d{15,22}\b');

  static final RegExp _timeFirstDatePattern = RegExp(
    r'(\d{2}):(\d{2}):(\d{2})\s+(\d{2})[-/](\d{2})[-/](\d{4})',
  );

  static final RegExp _isoDateTimePattern = RegExp(
    r'(\d{4})[-/](\d{2})[-/](\d{2})\s+(\d{2}):(\d{2})(?::(\d{2}))?',
  );

  static final RegExp _dmyDateTimePattern = RegExp(
    r'(\d{2})[-/](\d{2})[-/](\d{4})\s+(\d{2}):(\d{2})(?::(\d{2}))?',
  );

  static final RegExp _lydPrefixPattern = RegExp(
    r'LYD\s*([0-9][0-9,]*(?:\.[0-9]+)?)',
    caseSensitive: false,
  );

  static final RegExp _lydSuffixPattern = RegExp(
    r'([0-9][0-9,]*(?:\.[0-9]+)?)\s*LYD\b',
    caseSensitive: false,
  );

  static final RegExp _usdtPrefixPattern = RegExp(
    r'([+-]?)\s*USDT\s*([+-]?)\s*([0-9][0-9,]*(?:\.[0-9]+)?)\s*([+-]?)',
    caseSensitive: false,
  );

  static final RegExp _usdtSuffixPattern = RegExp(
    r'([+-]?)\s*([0-9][0-9,]*(?:\.[0-9]+)?)\s*([+-]?)\s*USDT\b',
    caseSensitive: false,
  );

  static final RegExp _nicknamePattern = RegExp(r'^[A-Za-z][A-Za-z0-9_.-]{3,28}$');

  static const Set<String> _stopwords = {
    'USDT',
    'LYD',
    'BUY',
    'SELL',
    'P2P',
    'BINANCE',
    'EARN',
    'ORDER',
    'ORDERS',
    'DETAILS',
    'DETAIL',
    'PRICE',
    'FEE',
    'FEES',
    'FIAT',
    'AMOUNT',
    'CRYPTO',
    'STATUS',
    'COMPLETED',
    'COMPLETE',
    'OK',
    'MAX',
    'ALL',
    'BANK',
    'TRANSFER',
    'PAYMENT',
    'METHOD',
    'TIME',
    'CREATED',
    'NICKNAME',
    'SELLER',
    'BUYER',
    'CHAT',
    'HELP',
    'NEED',
    'CONFIRM',
    'CANCEL',
    'APR',
    'RECEIVE',
    'PAY',
    'PAID',
    'QUANTITY',
    'RELEASED',
    'RELEASE',
    'AGAIN',
    'FOLLOW',
    'USER',
    'POSITIVE',
    'NEGATIVE',
    'ONLINE',
    'ACTIVE',
    'LIMIT',
    'BALANCE',
    'SPOT',
    'FUNDING',
    'TOTAL',
    'REFERENCE',
    'COPY',
    'COPIED',
    'DONE',
    'NEXT',
    'BACK',
    'CLOSE',
    'INFO',
    'ADVERTISER',
    'TERMS',
  };

  static String normalizeText(String input) {
    final buffer = StringBuffer();
    for (final code in input.runes) {
      if (code >= 0x0660 && code <= 0x0669) {
        buffer.writeCharCode(0x30 + (code - 0x0660));
      } else if (code >= 0x06F0 && code <= 0x06F9) {
        buffer.writeCharCode(0x30 + (code - 0x06F0));
      } else if (code == 0x066B) {
        // Arabic decimal separator
        buffer.write('.');
      } else if (code == 0x066C) {
        // Arabic thousands separator
        buffer.write(',');
      } else if (code == 0x2212 || code == 0x2013 || code == 0x2014) {
        buffer.write('-');
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString();
  }

  static double? _parseNumber(String raw) {
    final cleaned = raw.replaceAll(',', '').trim();
    final v = double.tryParse(cleaned);
    if (v == null || !v.isFinite || v < 0) return null;
    return v;
  }

  static ParsedBinanceReceipt parse(
    OcrScanResult scan, {
    DateTime? fallbackNowUtc,
  }) {
    final normLines = scan.lines
        .map(
          (l) => OcrLine(
            text: normalizeText(l.text).trim(),
            left: l.left,
            top: l.top,
            right: l.right,
            bottom: l.bottom,
            colorHint: l.colorHint,
          ),
        )
        .where((l) => l.text.isNotEmpty)
        .toList()
      ..sort((a, b) {
        final cmp = a.top.compareTo(b.top);
        if (cmp != 0) return cmp;
        return a.left.compareTo(b.left);
      });

    final fullNorm = normalizeText(
      scan.fullText.isNotEmpty
          ? scan.fullText
          : normLines.map((l) => l.text).join('\n'),
    );
    final fullLower = fullNorm.toLowerCase();

    // 1. Extract metadata: orderNo & timestamp
    final orderNo = _orderNoPattern.firstMatch(fullNorm)?.group(0);

    final parsedDate = _extractTimestampUtc(normLines, fullNorm);
    final timestampFromReceipt = parsedDate != null;
    final timestampUtc = parsedDate ??
        (scan.fileModifiedMs != null && scan.fileModifiedMs! > 0
            ? DateTime.fromMillisecondsSinceEpoch(
                scan.fileModifiedMs!,
                isUtc: true,
              )
            : (fallbackNowUtc ?? DateTime.now().toUtc()).toUtc());

    // 2. Extract LYD & USDT tokens from all lines
    final lydTokens = <_AmountToken>[];
    final usdtTokens = <_AmountToken>[];

    for (final line in normLines) {
      final t = line.text;
      // Skip limit range lines like "10 - 11928 LYD"
      final isRange = _rangePattern.hasMatch(t);

      if (!isRange) {
        var foundLyd = false;
        for (final m in _lydPrefixPattern.allMatches(t)) {
          final v = _parseNumber(m.group(1) ?? '');
          if (v != null && v > 0) {
            lydTokens.add(
              _AmountToken(
                value: v,
                rawText: m.group(0) ?? t,
                hasPlus: t.contains('+'),
                hasMinus: t.contains('-'),
                top: line.top,
                left: line.left,
                colorHint: line.colorHint,
              ),
            );
            foundLyd = true;
          }
        }
        if (!foundLyd) {
          for (final m in _lydSuffixPattern.allMatches(t)) {
            final v = _parseNumber(m.group(1) ?? '');
            if (v != null && v > 0) {
              lydTokens.add(
                _AmountToken(
                  value: v,
                  rawText: m.group(0) ?? t,
                  hasPlus: t.contains('+'),
                  hasMinus: t.contains('-'),
                  top: line.top,
                  left: line.left,
                  colorHint: line.colorHint,
                ),
              );
            }
          }
        }
      }

      if (!isRange) {
        var foundUsdt = false;
        for (final m in _usdtPrefixPattern.allMatches(t)) {
          final v = _parseNumber(m.group(3) ?? '');
          if (v != null && v >= 0) {
            final signs = '${m.group(1) ?? ''}${m.group(2) ?? ''}${m.group(4) ?? ''}';
            usdtTokens.add(
              _AmountToken(
                value: v,
                rawText: m.group(0) ?? t,
                hasPlus: signs.contains('+'),
                hasMinus: signs.contains('-'),
                top: line.top,
                left: line.left,
                colorHint: line.colorHint,
              ),
            );
            foundUsdt = true;
          }
        }
        if (!foundUsdt) {
          for (final m in _usdtSuffixPattern.allMatches(t)) {
            final v = _parseNumber(m.group(2) ?? '');
            if (v != null && v >= 0) {
              final signs = '${m.group(1) ?? ''}${m.group(3) ?? ''}';
              usdtTokens.add(
                _AmountToken(
                  value: v,
                  rawText: m.group(0) ?? t,
                  hasPlus: signs.contains('+'),
                  hasMinus: signs.contains('-'),
                  top: line.top,
                  left: line.left,
                  colorHint: line.colorHint,
                ),
              );
            }
          }
        }
      }
    }

    // 3. Classify screen kind
    final headerUsdtTokens =
        usdtTokens.where((t) => t.top < 0.22 && (t.hasPlus || t.hasMinus)).toList();
    final hasCompletedKeywords = fullLower.contains('order no') ||
        fullLower.contains('created time') ||
        fullLower.contains('completed');
    final bottomLyd = lydTokens.where((t) => t.top >= 0.54).toList();
    final bottomUsdt = usdtTokens.where((t) => t.top >= 0.54).toList();

    ReceiptScreenKind screenKind;
    if (orderNo != null || headerUsdtTokens.isNotEmpty || hasCompletedKeywords) {
      screenKind = ReceiptScreenKind.completedOrder;
    } else if (bottomLyd.length >= 2 && bottomUsdt.length >= 2) {
      screenKind = ReceiptScreenKind.orderPreview;
    } else if (lydTokens.where((t) => t.top >= 0.45).length >= 2 &&
        usdtTokens.where((t) => t.top >= 0.45).length >= 1) {
      screenKind = ReceiptScreenKind.orderPreview;
    } else {
      screenKind = ReceiptScreenKind.unknown;
    }

    // 4. Select primary tokens inside the bright Order Details region
    List<_AmountToken> primaryLyd;
    List<_AmountToken> primaryUsdt;

    if (screenKind == ReceiptScreenKind.completedOrder) {
      primaryLyd = lydTokens.where((t) => t.top >= 0.20 && t.top <= 0.76).toList();
      primaryUsdt = usdtTokens.where((t) => t.top >= 0.20 && t.top <= 0.76).toList();
    } else if (screenKind == ReceiptScreenKind.orderPreview) {
      primaryLyd = lydTokens.where((t) => t.top >= 0.54).toList();
      primaryUsdt = usdtTokens.where((t) => t.top >= 0.54).toList();
      if (primaryLyd.length < 2 || primaryUsdt.length < 2) {
        primaryLyd = lydTokens.where((t) => t.top >= 0.45).toList();
        primaryUsdt = usdtTokens.where((t) => t.top >= 0.45).toList();
      }
    } else {
      primaryLyd = lydTokens.where((t) => t.top >= 0.15 && t.top <= 0.92).toList();
      primaryUsdt = usdtTokens.where((t) => t.top >= 0.15 && t.top <= 0.92).toList();
    }

    if (primaryLyd.length < 2) {
      primaryLyd = lydTokens.where((t) => t.top >= 0.15 && t.top <= 0.95).toList();
    }
    if (primaryUsdt.isEmpty) {
      primaryUsdt = usdtTokens.where((t) => t.top >= 0.15 && t.top <= 0.95).toList();
    }

    primaryLyd.sort((a, b) => a.top.compareTo(b.top));
    primaryUsdt.sort((a, b) => a.top.compareTo(b.top));

    // 5. Extract counterparty nickname
    final counterparty = _extractCounterparty(
      normLines,
      screenKind: screenKind,
      orderNo: orderNo,
    );

    // 6. Best-fit (totalLyd, priceLyd)
    var totalLyd = 0.0;
    var priceLyd = 0.0;

    if (primaryLyd.length >= 2) {
      var bestScore = -1e9;
      for (var i = 0; i < primaryLyd.length; i++) {
        for (var j = 0; j < primaryLyd.length; j++) {
          if (i == j) continue;
          final candTotal = primaryLyd[i];
          final candPrice = primaryLyd[j];
          if (candPrice.value <= 0) continue;

          final expectedGross = candTotal.value / candPrice.value;
          if (!expectedGross.isFinite || expectedGross <= 0) continue;

          var score = 0.0;
          var bestRelErr = 1e9;
          for (final u in primaryUsdt) {
            if (u.value <= 0) continue;
            final relErr = (u.value - expectedGross).abs() / expectedGross;
            if (relErr < bestRelErr) bestRelErr = relErr;
          }

          if (bestRelErr <= 0.025) {
            score += 100.0;
            if (bestRelErr <= 0.005) {
              score += 20.0;
            }
          } else if (bestRelErr <= 0.08) {
            score += 30.0;
          }

          if (candPrice.value >= 2.0 && candPrice.value <= 40.0) {
            score += 30.0;
          }
          if (candTotal.value > candPrice.value) {
            score += 5.0;
          }
          if (candTotal.top < candPrice.top) {
            score += 10.0;
          }

          if (score > bestScore) {
            bestScore = score;
            totalLyd = candTotal.value;
            priceLyd = candPrice.value;
          }
        }
      }
    } else if (primaryLyd.length == 1) {
      totalLyd = primaryLyd.first.value;
    }

    // 7. Extract (grossUsdt, primaryUsdt, feeUsdt)
    var grossUsdt = 0.0;
    var primaryUsdtVal = 0.0;
    var feeUsdt = 0.0;
    var feeHasMinus = false;
    final expectedGross =
        (totalLyd > 0 && priceLyd > 0) ? totalLyd / priceLyd : 0.0;

    if (primaryUsdt.length >= 3) {
      // Sort copy by value to locate fee candidate (usually smallest).
      final indexed = List<int>.generate(primaryUsdt.length, (i) => i);
      indexed.sort((a, b) => primaryUsdt[a].value.compareTo(primaryUsdt[b].value));

      var feeIdx = -1;
      for (final idx in indexed) {
        final u = primaryUsdt[idx];
        final isSmallVsGross =
            expectedGross > 0 ? u.value < expectedGross * 0.25 : u.value < 5.0;
        if (isSmallVsGross) {
          feeIdx = idx;
          break;
        }
      }
      if (feeIdx == -1 && primaryUsdt[indexed.first].hasMinus) {
        feeIdx = indexed.first;
      }

      if (feeIdx != -1) {
        feeUsdt = primaryUsdt[feeIdx].value;
        feeHasMinus = primaryUsdt[feeIdx].hasMinus;
        final remaining = <_AmountToken>[
          for (var i = 0; i < primaryUsdt.length; i++)
            if (i != feeIdx) primaryUsdt[i],
        ];
        if (remaining.length >= 2) {
          if (expectedGross > 0) {
            remaining.sort(
              (a, b) => (a.value - expectedGross)
                  .abs()
                  .compareTo((b.value - expectedGross).abs()),
            );
            grossUsdt = remaining[0].value;
            primaryUsdtVal = remaining[1].value;
          } else {
            primaryUsdtVal = remaining[0].value;
            grossUsdt = remaining[1].value;
          }
        } else if (remaining.length == 1) {
          grossUsdt = remaining.first.value;
          primaryUsdtVal = remaining.first.value;
        }
      } else {
        // Fallback: pick token closest to expectedGross
        if (expectedGross > 0) {
          final byErr = List<_AmountToken>.from(primaryUsdt)
            ..sort(
              (a, b) => (a.value - expectedGross)
                  .abs()
                  .compareTo((b.value - expectedGross).abs()),
            );
          grossUsdt = byErr.first.value;
          primaryUsdtVal = byErr.first.value;
        } else {
          grossUsdt = primaryUsdt.first.value;
          primaryUsdtVal = primaryUsdt.first.value;
        }
      }
    } else if (primaryUsdt.length == 2) {
      final a = primaryUsdt[0];
      final b = primaryUsdt[1];
      final smaller = a.value <= b.value ? a : b;
      final larger = a.value <= b.value ? b : a;
      final largerMatchesGross = expectedGross > 0 &&
          (larger.value - expectedGross).abs() / expectedGross <= 0.05;
      if (smaller.value < larger.value * 0.20 && largerMatchesGross) {
        feeUsdt = smaller.value;
        feeHasMinus = smaller.hasMinus;
        grossUsdt = larger.value;
        primaryUsdtVal = larger.value;
      } else {
        grossUsdt = largerMatchesGross
            ? larger.value
            : (expectedGross > 0 &&
                    (a.value - expectedGross).abs() <=
                        (b.value - expectedGross).abs()
                ? a.value
                : b.value);
        primaryUsdtVal = grossUsdt;
      }
    } else if (primaryUsdt.length == 1) {
      grossUsdt = primaryUsdt.first.value;
      primaryUsdtVal = primaryUsdt.first.value;
    }

    // 8. Multi-signal Direction Voting (BUY vs SELL)
    var buyScore = 0;
    var sellScore = 0;

    // Signal A: Mathematical equation with fee
    if (feeUsdt > 0.0001 && grossUsdt > 0 && primaryUsdtVal > 0) {
      final buyEqErr = (primaryUsdtVal - (grossUsdt - feeUsdt)).abs();
      final sellEqErr = (primaryUsdtVal - (grossUsdt + feeUsdt)).abs();
      if (buyEqErr <= 0.025 && buyEqErr < sellEqErr) {
        buyScore += 5;
      } else if (sellEqErr <= 0.025 && sellEqErr < buyEqErr) {
        sellScore += 5;
      } else if (primaryUsdtVal < grossUsdt && feeHasMinus) {
        buyScore += 4;
      } else if (primaryUsdtVal > grossUsdt) {
        sellScore += 4;
      }
    }

    // Signal B: Completed header +/- sign
    if (headerUsdtTokens.isNotEmpty) {
      final h = headerUsdtTokens.first;
      if (h.hasPlus && !h.hasMinus) {
        buyScore += 4;
      } else if (h.hasMinus && !h.hasPlus) {
        sellScore += 4;
      }
    }

    // Signal C: English OCR keywords
    for (final kw in const ['buy usdt', 'you pay', 'via crypto', 'receive quantity']) {
      if (fullLower.contains(kw)) buyScore += 3;
    }
    for (final kw in const [
      'sell usdt',
      'you sell',
      'released quantity',
      'release quantity',
      'insufficient',
    ]) {
      if (fullLower.contains(kw)) sellScore += 3;
    }

    // Signal D: Pixel color hint of title row containing USDT (0.15 <= top <= 0.38)
    for (final line in normLines) {
      if (line.top >= 0.15 &&
          line.top <= 0.38 &&
          line.text.toUpperCase().contains('USDT')) {
        if (line.colorHint == 'green') {
          buyScore += 3;
          break;
        } else if (line.colorHint == 'red') {
          sellScore += 3;
          break;
        }
      }
    }

    // Signal E: Order Preview dimmed background receive currency (0.24 <= top <= 0.44)
    if (screenKind == ReceiptScreenKind.orderPreview) {
      final bgUsdt = usdtTokens.any((t) => t.top >= 0.24 && t.top <= 0.44);
      final bgLyd = lydTokens.any((t) => t.top >= 0.24 && t.top <= 0.44);
      if (bgUsdt && !bgLyd) {
        buyScore += 2;
      } else if (bgLyd && !bgUsdt) {
        sellScore += 2;
      }
    }

    final type = buyScore >= sellScore ? WalletTxType.buy : WalletTxType.sell;
    final directionCertain = (buyScore - sellScore).abs() >= 2;

    // 9. Compute netUsdt for wallet impact
    final double netUsdt;
    if (feeUsdt > 0.0001) {
      if (type == WalletTxType.buy) {
        netUsdt = primaryUsdtVal > 0 && primaryUsdtVal < grossUsdt
            ? primaryUsdtVal
            : math.max(0.0, grossUsdt - feeUsdt);
      } else {
        netUsdt = primaryUsdtVal > grossUsdt
            ? primaryUsdtVal
            : grossUsdt + feeUsdt;
      }
    } else {
      netUsdt = grossUsdt;
    }

    // 10. Verification status
    final isValid = totalLyd > 0 && priceLyd > 0 && grossUsdt > 0;
    final priceRatioErr =
        isValid ? ((grossUsdt * priceLyd) - totalLyd).abs() / totalLyd : 1.0;
    final mathVerified = isValid && priceRatioErr <= 0.02 && directionCertain;

    String? warningCode;
    if (!isValid) {
      warningCode = 'incomplete';
    } else if (!directionCertain) {
      warningCode = 'direction_uncertain';
    } else if (priceRatioErr > 0.02) {
      warningCode = 'math_mismatch';
    }

    // 11. Suggested note
    final String suggestedNote;
    if (orderNo != null && counterparty != null) {
      suggestedNote = 'Binance P2P #$orderNo • $counterparty';
    } else if (orderNo != null) {
      suggestedNote = 'Binance P2P #$orderNo';
    } else if (counterparty != null) {
      suggestedNote = 'Binance P2P • $counterparty';
    } else {
      suggestedNote = 'Binance P2P';
    }

    return ParsedBinanceReceipt(
      imagePath: scan.imagePath,
      type: type,
      totalLyd: totalLyd,
      priceLyd: priceLyd,
      grossUsdt: grossUsdt,
      netUsdt: netUsdt,
      feeUsdt: feeUsdt,
      timestampUtc: timestampUtc,
      timestampFromReceipt: timestampFromReceipt,
      orderNo: orderNo,
      counterparty: counterparty,
      suggestedNote: suggestedNote,
      screenKind: screenKind,
      mathVerified: mathVerified,
      directionCertain: directionCertain,
      warningCode: warningCode,
    );
  }

  static DateTime? _extractTimestampUtc(
    List<OcrLine> lines,
    String fullNorm,
  ) {
    final sources = [
      ...lines.map((l) => l.text),
      fullNorm,
    ];

    for (final src in sources) {
      // Arabic Binance format: 13:49:47 27-12-2026
      final m1 = _timeFirstDatePattern.firstMatch(src);
      if (m1 != null) {
        final hh = int.tryParse(m1.group(1) ?? '');
        final mm = int.tryParse(m1.group(2) ?? '');
        final ss = int.tryParse(m1.group(3) ?? '');
        final dd = int.tryParse(m1.group(4) ?? '');
        final mo = int.tryParse(m1.group(5) ?? '');
        final yy = int.tryParse(m1.group(6) ?? '');
        final dt = _buildLibyaUtc(yy, mo, dd, hh, mm, ss ?? 0);
        if (dt != null) return dt;
      }

      // English Binance format: 2026-12-27 13:49:47
      final m2 = _isoDateTimePattern.firstMatch(src);
      if (m2 != null) {
        final yy = int.tryParse(m2.group(1) ?? '');
        final mo = int.tryParse(m2.group(2) ?? '');
        final dd = int.tryParse(m2.group(3) ?? '');
        final hh = int.tryParse(m2.group(4) ?? '');
        final mm = int.tryParse(m2.group(5) ?? '');
        final ss = int.tryParse(m2.group(6) ?? '');
        final dt = _buildLibyaUtc(yy, mo, dd, hh, mm, ss ?? 0);
        if (dt != null) return dt;
      }

      // Alternative DMY format: 27-12-2026 13:49:47
      final m3 = _dmyDateTimePattern.firstMatch(src);
      if (m3 != null) {
        final dd = int.tryParse(m3.group(1) ?? '');
        final mo = int.tryParse(m3.group(2) ?? '');
        final yy = int.tryParse(m3.group(3) ?? '');
        final hh = int.tryParse(m3.group(4) ?? '');
        final mm = int.tryParse(m3.group(5) ?? '');
        final ss = int.tryParse(m3.group(6) ?? '');
        final dt = _buildLibyaUtc(yy, mo, dd, hh, mm, ss ?? 0);
        if (dt != null) return dt;
      }
    }
    return null;
  }

  static DateTime? _buildLibyaUtc(
    int? year,
    int? month,
    int? day,
    int? hour,
    int? minute,
    int second,
  ) {
    if (year == null ||
        month == null ||
        day == null ||
        hour == null ||
        minute == null) {
      return null;
    }
    if (year < 2020 || year > 2035) return null;
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > 31) return null;
    if (hour < 0 || hour > 23) return null;
    if (minute < 0 || minute > 59) return null;
    if (second < 0 || second > 59) return null;

    // Receipt timestamps are in Libya time (UTC+2 year-round).
    return DateTime.utc(year, month, day, hour, minute, second)
        .subtract(const Duration(hours: 2));
  }

  static String? _extractCounterparty(
    List<OcrLine> lines, {
    required ReceiptScreenKind screenKind,
    required String? orderNo,
  }) {
    final maxTop = screenKind == ReceiptScreenKind.completedOrder ? 0.85 : 0.72;
    final candidates = <({String text, double score})>[];

    double? orderNoTop;
    if (orderNo != null) {
      for (final l in lines) {
        if (l.text.contains(orderNo)) {
          orderNoTop = l.top;
          break;
        }
      }
    }

    for (final line in lines) {
      if (line.top < 0.42 || line.top > maxTop) continue;
      final token = line.text.trim();
      if (!_nicknamePattern.hasMatch(token)) continue;
      final upper = token.toUpperCase();
      if (_stopwords.contains(upper)) continue;
      if (upper.startsWith('LYD') || upper.startsWith('USDT')) continue;
      if (upper.contains('LYD') || upper.contains('USDT')) continue;
      if (upper.contains('EARN') || upper.contains('BINANCE')) continue;

      var score = 10.0;
      if (orderNoTop != null && line.top >= orderNoTop) {
        score += 20.0;
      }
      if (screenKind == ReceiptScreenKind.orderPreview &&
          line.top >= 0.48 &&
          line.top <= 0.68) {
        score += 15.0;
      }
      if (token == token.toUpperCase() && token.length >= 5) {
        score += 8.0;
      }
      if (token.contains('_') || token.contains(RegExp(r'\d'))) {
        score += 4.0;
      }
      candidates.add((text: token, score: score));
    }

    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => b.score.compareTo(a.score));
    return candidates.first.text;
  }

  static WalletTransaction? findDuplicate(
    ParsedBinanceReceipt receipt,
    List<WalletTransaction> existing,
  ) {
    if (receipt.orderNo != null && receipt.orderNo!.isNotEmpty) {
      for (final tx in existing) {
        if (tx.note.contains(receipt.orderNo!)) {
          return tx;
        }
      }
    }
    for (final tx in existing) {
      if (tx.type != receipt.type) continue;
      if ((tx.totalLyd - receipt.totalLyd).abs() > 0.05) continue;
      if ((tx.priceLyd - receipt.priceLyd).abs() > 0.01) continue;
      if (tx.timestampUtc.difference(receipt.timestampUtc).abs().inMinutes <= 10) {
        return tx;
      }
    }
    return null;
  }
}
