import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/price_snapshot.dart';

class CloudHistoryService {
  CloudHistoryService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Downloads the 24/7 cloud-collected USDT/LYD historical snapshots
  /// published by the repository's GitHub Actions scheduled collector.
  Future<List<PriceSnapshot>> fetchCloudHistory({
    required String githubRepo,
  }) async {
    final cacheBust = DateTime.now().millisecondsSinceEpoch;
    final uri = Uri.parse(
      'https://raw.githubusercontent.com/$githubRepo/history-data/history.json?t=$cacheBust',
    );

    final response = await _client.get(
      uri,
      headers: const {
        'Accept': 'application/json',
        'Cache-Control': 'no-cache',
        'User-Agent': 'usdt-lyd-p2p-tracker-android',
      },
    ).timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      return const [];
    }

    final decoded = jsonDecode(response.body);
    List<dynamic> rawList = const [];
    if (decoded is Map<String, dynamic> && decoded['snapshots'] is List) {
      rawList = decoded['snapshots'] as List<dynamic>;
    } else if (decoded is List) {
      rawList = decoded;
    }

    final snapshots = <PriceSnapshot>[];
    for (final item in rawList) {
      if (item is! Map<String, dynamic>) continue;
      try {
        snapshots.add(PriceSnapshot.fromMap(item));
      } catch (_) {
        // Ignore malformed entries
      }
    }
    return snapshots;
  }

  void dispose() => _client.close();
}
