import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/price_snapshot.dart';

class CsvExportService {
  CsvExportService._();

  static Future<File> writeCsv(List<PriceSnapshot> snapshots) async {
    final dir = await getTemporaryDirectory();
    final now = DateTime.now().toUtc();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final file = File(p.join(dir.path, 'binance_p2p_usdt_lyd_$stamp.csv'));

    final buffer = StringBuffer();
    buffer.writeln(PriceSnapshot.csvHeader);
    for (final s in snapshots) {
      buffer.writeln(s.toCsvRow());
    }

    // Include UTF-8 BOM for clean spreadsheet compatibility.
    final bytes = <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(buffer.toString())];
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  static Future<void> exportAndShare({
    required List<PriceSnapshot> snapshots,
    required String subject,
  }) async {
    final file = await writeCsv(snapshots);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: subject,
      ),
    );
  }
}
