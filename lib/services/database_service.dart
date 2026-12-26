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
