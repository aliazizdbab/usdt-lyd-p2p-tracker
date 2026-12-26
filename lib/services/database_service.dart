import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/app_settings.dart';
import '../models/price_snapshot.dart';

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  static const String _dbName = 'p2p_history.db';
  static const String _tableName = 'price_snapshots';

  Database? _db;

  Future<Database> get database async {
    final existing = _db;
    if (existing != null && existing.isOpen) return existing;

    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);

    _db = await openDatabase(
      fullPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_tableName (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp_utc TEXT NOT NULL,
            timestamp_libya TEXT NOT NULL,
            buy_best_price REAL NOT NULL,
            buy_avg_price REAL NOT NULL,
            sell_best_price REAL NOT NULL,
            sell_avg_price REAL NOT NULL,
            spread REAL NOT NULL,
            spread_percent REAL NOT NULL DEFAULT 0,
            buy_sample_count INTEGER NOT NULL DEFAULT 0,
            sell_sample_count INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_timestamp_utc ON $_tableName(timestamp_utc)',
        );
      },
    );
    return _db!;
  }

  Future<int> insertSnapshot(PriceSnapshot snapshot) async {
    final db = await database;
    return db.insert(_tableName, snapshot.toMap());
  }

  /// Inserts a live snapshot or updates the current minute's row so manual/live
  /// refreshes always show the latest price & timestamp without creating
  /// duplicate points in the same minute.
  Future<void> upsertLiveSnapshot(PriceSnapshot snapshot) async {
    final db = await database;
    final iso = snapshot.timestampUtc.toIso8601String();
    final key = iso.length >= 16 ? iso.substring(0, 16) : iso;
    final existing = await db.query(
      _tableName,
      columns: ['id'],
      where: 'substr(timestamp_utc, 1, 16) = ?',
      whereArgs: [key],
      limit: 1,
    );
    final map = snapshot.toMap()..remove('id');
    if (existing.isNotEmpty) {
      await db.update(
        _tableName,
        map,
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    } else {
      await db.insert(_tableName, map);
    }
  }

  /// Merges cloud historical snapshots into local SQLite while deduplicating
  /// by UTC minute (`YYYY-MM-DDTHH:MM`) so local and cloud data never clash.
  Future<int> mergeSnapshots(List<PriceSnapshot> snapshots) async {
    if (snapshots.isEmpty) return 0;
    final db = await database;

    final existingRows = await db.rawQuery(
      'SELECT substr(timestamp_utc, 1, 16) AS minute_key FROM $_tableName',
    );
    final existingKeys = <String>{
      for (final r in existingRows)
        if (r['minute_key'] is String) r['minute_key']! as String,
    };

    var inserted = 0;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final snap in snapshots) {
        final iso = snap.timestampUtc.toIso8601String();
        final key = iso.length >= 16 ? iso.substring(0, 16) : iso;
        if (existingKeys.contains(key)) continue;
        existingKeys.add(key);
        final map = snap.toMap()..remove('id');
        batch.insert(_tableName, map);
        inserted++;
      }
      if (inserted > 0) {
        await batch.commit(noResult: true);
      }
    });
    return inserted;
  }

  Future<PriceSnapshot?> getLatestSnapshot() async {
    final db = await database;
    final rows = await db.query(
      _tableName,
      orderBy: 'timestamp_utc DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return PriceSnapshot.fromMap(rows.first);
  }

  Future<List<PriceSnapshot>> getSnapshots({
    TimeframeFilter timeframe = TimeframeFilter.all,
    int? limit,
  }) async {
    final db = await database;
    String? where;
    List<Object?>? whereArgs;

    final now = DateTime.now().toUtc();
    DateTime? cutoff;
    switch (timeframe) {
      case TimeframeFilter.h1:
        cutoff = now.subtract(const Duration(hours: 1));
      case TimeframeFilter.h24:
        cutoff = now.subtract(const Duration(hours: 24));
      case TimeframeFilter.d7:
        cutoff = now.subtract(const Duration(days: 7));
      case TimeframeFilter.d30:
        cutoff = now.subtract(const Duration(days: 30));
      case TimeframeFilter.all:
        cutoff = null;
    }

    if (cutoff != null) {
      where = 'timestamp_utc >= ?';
      whereArgs = [cutoff.toIso8601String()];
    }

    final rows = await db.query(
      _tableName,
      where: where,
      whereArgs: whereArgs,
      orderBy: 'timestamp_utc ASC',
      limit: limit,
    );

    return rows.map(PriceSnapshot.fromMap).toList();
  }

  Future<List<PriceSnapshot>> getRecentSnapshots({int limit = 25}) async {
    final db = await database;
    final rows = await db.query(
      _tableName,
      orderBy: 'timestamp_utc DESC',
      limit: limit,
    );
    return rows.map(PriceSnapshot.fromMap).toList();
  }

  Future<int> getCount() async {
    final db = await database;
    final res = await db.rawQuery('SELECT COUNT(*) AS c FROM $_tableName');
    return Sqflite.firstIntValue(res) ?? 0;
  }

  Future<int> clearAll() async {
    final db = await database;
    return db.delete(_tableName);
  }

  Future<void> close() async {
    final db = _db;
    if (db != null && db.isOpen) {
      await db.close();
    }
    _db = null;
  }
}
