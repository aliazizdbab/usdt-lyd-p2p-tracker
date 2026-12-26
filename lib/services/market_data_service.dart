import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/price_snapshot.dart';
import 'cloud_history_service.dart';
import 'csv_export_service.dart';
import 'database_service.dart';

class MarketDataService {
  MarketDataService._();

  static const String marketFormatType = 'usdt_lyd_market_data';

  /// Builds a JSON payload containing strictly market price snapshots
  /// (ZERO wallet transactions or personal/account data).
  static String buildMarketJson(List<PriceSnapshot> snapshots) {
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final payload = {
      'type': marketFormatType,
      'version': 1,
      'pair': 'USDT/LYD',
      'source': 'Binance P2P',
      'exported_utc': nowUtc,
      'count': snapshots.length,
      'snapshots': snapshots.map((s) => s.toMap()..remove('id')).toList(),
    };
    return jsonEncode(payload);
  }

  /// Exports ONLY market price snapshots as JSON for sharing with other users.
  static Future<int> exportMarketJsonAndShare({required String subject}) async {
    final snapshots = await DatabaseService.instance.getAllSnapshotsRaw();
    if (snapshots.isEmpty) return 0;

    final dir = await getTemporaryDirectory();
    final now = DateTime.now().toUtc();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final file = File(p.join(dir.path, 'usdt_lyd_market_data_$stamp.json'));
    await file.writeAsString(buildMarketJson(snapshots), flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: subject,
      ),
    );
    return snapshots.length;
  }

  /// Exports ONLY market price snapshots as CSV.
  static Future<int> exportMarketCsvAndShare({required String subject}) async {
    final snapshots = await DatabaseService.instance.getAllSnapshotsRaw();
    if (snapshots.isEmpty) return 0;
    await CsvExportService.exportAndShare(
      snapshots: snapshots,
      subject: subject,
    );
    return snapshots.length;
  }

  /// Parses market snapshots from JSON (object or compact monthly format) or CSV.
  static List<PriceSnapshot> parseMarketContent(String content, String ext) {
    final trimmed = content.trim().replaceFirst('\uFEFF', '');
    if (trimmed.isEmpty) return const [];

    final lowerExt = ext.toLowerCase();
    if (lowerExt == 'json' || trimmed.startsWith('{') || trimmed.startsWith('[')) {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        if (decoded['rows'] is List) {
          return CloudHistoryService.decodeCompactMonth(trimmed);
        }
        final list = decoded['snapshots'] ?? decoded['price_snapshots'];
        if (list is List) {
          return list
              .whereType<Map<String, dynamic>>()
              .map(PriceSnapshot.fromMap)
              .toList();
        }
      } else if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(PriceSnapshot.fromMap)
            .toList();
      }
      return const [];
    }

    // CSV parsing
    final lines = const LineSplitter().convert(trimmed);
    final out = <PriceSnapshot>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      if (i == 0 && line.toLowerCase().contains('timestamp_utc')) continue;
      final cols = line.split(',');
      if (cols.length < 7) continue;
      try {
        final utc = DateTime.parse(cols[0].trim()).toUtc();
        out.add(
          PriceSnapshot(
            timestampUtc: utc,
            timestampLibya: cols[1].trim().isNotEmpty
                ? cols[1].trim()
                : PriceSnapshot.formatLibyaTime(utc),
            buyBestPrice: double.parse(cols[2].trim()),
            buyAvgPrice: double.parse(cols[3].trim()),
            sellBestPrice: double.parse(cols[4].trim()),
            sellAvgPrice: double.parse(cols[5].trim()),
            spread: double.parse(cols[6].trim()),
            spreadPercent: cols.length > 7
                ? (double.tryParse(cols[7].trim()) ?? 0.0)
                : 0.0,
            buySampleCount: cols.length > 8
                ? (int.tryParse(cols[8].trim()) ?? 0)
                : 0,
            sellSampleCount: cols.length > 9
                ? (int.tryParse(cols[9].trim()) ?? 0)
                : 0,
          ),
        );
      } catch (_) {}
    }
    return out;
  }

  /// Opens file picker so user can import another user's market JSON/CSV file.
  /// Returns null if user cancelled, or count of newly merged snapshots.
  static Future<int?> pickAndImportMarketData() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json', 'csv'],
    );
    if (files.isEmpty) return null;

    final file = files.first;
    final bytes = await file.readAsBytes();
    final content = utf8.decode(bytes);

    final ext = file.extension ?? p.extension(file.name).replaceFirst('.', '');
    final parsed = parseMarketContent(content, ext);
    if (parsed.isEmpty) return 0;

    return DatabaseService.instance.mergeSnapshots(parsed);
  }
}
