import 'package:flutter/services.dart';

import 'binance_receipt_parser.dart';

class ReceiptOcrBridge {
  ReceiptOcrBridge._();

  static const MethodChannel _channel =
      MethodChannel('ly.p2p.usdt_lyd_tracker/receipt_ocr');

  static void Function(List<String> paths)? _sharedListener;
  static bool _handlerRegistered = false;

  static void _ensureHandler() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedImages') {
        final raw = call.arguments;
        if (raw is List) {
          final paths = raw.whereType<String>().toList();
          if (paths.isNotEmpty) {
            _sharedListener?.call(paths);
          }
        }
      }
    });
  }

  static void setOnSharedImagesListener(
    void Function(List<String> paths)? listener,
  ) {
    _ensureHandler();
    _sharedListener = listener;
  }

  static Future<List<String>> consumePendingSharedImages() async {
    _ensureHandler();
    try {
      final raw = await _channel.invokeMethod<List<Object?>>(
        'consumeSharedImages',
      );
      if (raw == null) return const [];
      return raw.whereType<String>().toList();
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  static Future<OcrScanResult> scanImage(String path) async {
    _ensureHandler();
    final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
      'scanImage',
      {'path': path},
    );
    if (raw == null) {
      return OcrScanResult(
        imagePath: path,
        width: 1,
        height: 1,
        fullText: '',
        lines: const [],
      );
    }

    final linesRaw = raw['lines'];
    final lines = <OcrLine>[];
    if (linesRaw is List) {
      for (final item in linesRaw) {
        if (item is Map<Object?, Object?>) {
          lines.add(OcrLine.fromMap(item));
        }
      }
    }

    return OcrScanResult(
      imagePath: path,
      width: (raw['width'] as num?)?.toInt() ?? 1,
      height: (raw['height'] as num?)?.toInt() ?? 1,
      fileModifiedMs: (raw['fileModifiedMs'] as num?)?.toInt(),
      fullText: (raw['fullText'] as String?) ?? '',
      lines: lines,
    );
  }
}
