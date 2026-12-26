import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/price_snapshot.dart';

class CloudSyncResult {
  const CloudSyncResult({
    required this.snapshots,
    required this.monthsSynced,
    required this.totalCloudMonths,
    required this.totalCloudCount,
  });

  final List<PriceSnapshot> snapshots;
  final int monthsSynced;
  final int totalCloudMonths;
  final int totalCloudCount;
}

class CloudHistoryService {
  CloudHistoryService({http.Client? client}) : _client = client ?? http.Client();

  static const String _kSyncedMonthsKey = 'synced_cloud_months_v2';
  static const String _kCloudMetaKey = 'cloud_archive_meta_v2';

  final http.Client _client;

  /// Downloads 24/7 cloud-collected USDT/LYD historical snapshots from:
  ///   1) `index.json` + compact monthly `months/YYYY-MM.json` (1+ year archive)
  ///   2) rolling `history.json` (fast last-48h incremental sync)
  Future<List<PriceSnapshot>> fetchCloudHistory({
    required String githubRepo,
    bool forceFullResync = false,
  }) async {
    final res = await fetchCloudHistoryDetailed(
      githubRepo: githubRepo,
      forceFullResync: forceFullResync,
    );
    return res.snapshots;
  }

  Future<CloudSyncResult> fetchCloudHistoryDetailed({
    required String githubRepo,
    bool forceFullResync = false,
  }) async {
    final cacheBust = DateTime.now().millisecondsSinceEpoch;
    final headers = const {
      'Accept': 'application/json',
      'Cache-Control': 'no-cache',
      'User-Agent': 'usdt-lyd-p2p-tracker-android',
    };

    final collected = <PriceSnapshot>[];
    var monthsSynced = 0;
    var totalCloudMonths = 0;
    var totalCloudCount = 0;

    // 1. Try monthly archive manifest (index.json) for full multi-month/year history.
    try {
      final indexUri = Uri.parse(
        'https://raw.githubusercontent.com/$githubRepo/history-data/index.json?t=$cacheBust',
      );
      final indexResp = await _client
          .get(indexUri, headers: headers)
          .timeout(const Duration(seconds: 15));

      if (indexResp.statusCode == 200) {
        final indexData = jsonDecode(indexResp.body);
        if (indexData is Map<String, dynamic> && indexData['months'] is List) {
          final monthsList = indexData['months'] as List<dynamic>;
          totalCloudMonths = monthsList.length;
          totalCloudCount = (indexData['total_count'] as num?)?.toInt() ?? 0;

          final prefs = await SharedPreferences.getInstance();
          final savedRaw = prefs.getString(_kSyncedMonthsKey);
          final syncedCounts = <String, int>{};
          if (!forceFullResync && savedRaw != null && savedRaw.isNotEmpty) {
            try {
              final decoded = jsonDecode(savedRaw) as Map<String, dynamic>;
              decoded.forEach((k, v) {
                if (v is num) syncedCounts[k] = v.toInt();
              });
            } catch (_) {}
          }

          final monthsToFetch = <Map<String, dynamic>>[];
          for (final item in monthsList) {
            if (item is! Map<String, dynamic>) continue;
            final m = item['month'] as String?;
            final count = (item['count'] as num?)?.toInt() ?? 0;
            final path = item['path'] as String?;
            if (m == null || path == null) continue;
            if (forceFullResync || (syncedCounts[m] ?? -1) < count) {
              monthsToFetch.add(item);
            }
          }

          // Fetch changed/new monthly archives in parallel.
          final fetched = await Future.wait(
            monthsToFetch.map((entry) async {
              final path = entry['path'] as String;
              final month = entry['month'] as String;
              final count = (entry['count'] as num?)?.toInt() ?? 0;
              try {
                final mUri = Uri.parse(
                  'https://raw.githubusercontent.com/$githubRepo/history-data/$path?t=$cacheBust',
                );
                final mResp = await _client
                    .get(mUri, headers: headers)
                    .timeout(const Duration(seconds: 25));
                if (mResp.statusCode == 200) {
                  final rows = decodeCompactMonth(mResp.body);
                  if (rows.isNotEmpty) {
                    return MapEntry(month, _MonthFetch(count: count, rows: rows));
                  }
                }
              } catch (_) {}
              return null;
            }),
          );

          for (final item in fetched) {
            if (item == null) continue;
            collected.addAll(item.value.rows);
            syncedCounts[item.key] = item.value.count;
            monthsSynced++;
          }

          await prefs.setString(_kSyncedMonthsKey, jsonEncode(syncedCounts));
          await prefs.setString(
            _kCloudMetaKey,
            jsonEncode({
              'months': totalCloudMonths,
              'total_count': totalCloudCount,
              'updated_utc': indexData['updated_utc'] ?? '',
            }),
          );
        }
      }
    } catch (_) {
      // Fallback gracefully to rolling history.json below.
    }

    // 2. Always check rolling history.json (fast 48h feed).
    try {
      final uri = Uri.parse(
        'https://raw.githubusercontent.com/$githubRepo/history-data/history.json?t=$cacheBust',
      );
      final response = await _client
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        List<dynamic> rawList = const [];
        if (decoded is Map<String, dynamic> && decoded['snapshots'] is List) {
          rawList = decoded['snapshots'] as List<dynamic>;
        } else if (decoded is List) {
          rawList = decoded;
        }
        for (final item in rawList) {
          if (item is! Map<String, dynamic>) continue;
          try {
            collected.add(PriceSnapshot.fromMap(item));
          } catch (_) {}
        }
      }
    } catch (_) {}

    return CloudSyncResult(
      snapshots: collected,
      monthsSynced: monthsSynced,
      totalCloudMonths: totalCloudMonths,
      totalCloudCount: totalCloudCount,
    );
  }

  static Future<Map<String, dynamic>> getCachedArchiveMeta() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kCloudMetaKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return const {};
    }
  }

  /// Decodes compact columnar `months/YYYY-MM.json` format:
  /// `{"cols":["t","bb","ba","sb","sa","sp","spp"],"rows":[[epoch,bb,ba,sb,sa,sp,spp], ...]}`
  static List<PriceSnapshot> decodeCompactMonth(String jsonBody) {
    final decoded = jsonDecode(jsonBody);
    if (decoded is! Map<String, dynamic>) return const [];
    final rows = decoded['rows'];
    if (rows is! List) return const [];

    final out = <PriceSnapshot>[];
    for (final r in rows) {
      if (r is! List || r.length < 6) continue;
      final epochSec = (r[0] as num).toInt();
      final utc = DateTime.fromMillisecondsSinceEpoch(
        epochSec * 1000,
        isUtc: true,
      );
      out.add(
        PriceSnapshot(
          timestampUtc: utc,
          timestampLibya: PriceSnapshot.formatLibyaTime(utc),
          buyBestPrice: (r[1] as num).toDouble(),
          buyAvgPrice: (r[2] as num).toDouble(),
          sellBestPrice: (r[3] as num).toDouble(),
          sellAvgPrice: (r[4] as num).toDouble(),
          spread: (r[5] as num).toDouble(),
          spreadPercent: r.length > 6 ? (r[6] as num).toDouble() : 0.0,
          buySampleCount: 5,
          sellSampleCount: 5,
        ),
      );
    }
    return out;
  }

  void dispose() => _client.close();
}

class _MonthFetch {
  const _MonthFetch({required this.count, required this.rows});
  final int count;
  final List<PriceSnapshot> rows;
}
