import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/alert_rule.dart';
import '../models/app_settings.dart';
import '../models/chart_drawing.dart';
import '../models/lydollar_models.dart';
import '../models/p2p_order_book.dart';
import '../models/pinned_custom_chart.dart';
import '../models/price_series_key.dart';
import '../models/price_snapshot.dart';
import '../models/saved_plan.dart';
import '../models/wallet_transaction.dart';

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  static const String _dbName = 'p2p_history.db';
  static const String _tableName = 'price_snapshots';
  static const String _walletTable = 'wallet_transactions';
  static const String _alertRulesTable = 'alert_rules';
  static const String _alertEventsTable = 'alert_events';
  static const String _savedPlansTable = 'saved_plans';
  static const String _lydollarRatesTable = 'lydollar_rates';
  static const String _lydollarNewsTable = 'lydollar_news';
  static const String _chartDrawingsTable = 'chart_drawings';
  static const String _pinnedChartsTable = 'pinned_charts';
  static const String _p2pDepthTable = 'p2p_depth_snapshots';

  Database? _db;

  Future<Database> get database async {
    final existing = _db;
    if (existing != null && existing.isOpen) return existing;

    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);

    _db = await openDatabase(
      fullPath,
      version: 10,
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
        await _createWalletTable(db);
        await _createAlertsTables(db);
        await _createSavedPlansTable(db);
        await _createLydollarTables(db);
        await _createChartDrawingsTable(db);
        await _createPinnedChartsTable(db);
        await _createP2pDepthTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createWalletTable(db);
        }
        if (oldVersion < 3) {
          await _createAlertsTables(db);
        }
        if (oldVersion < 4) {
          await _createSavedPlansTable(db);
        }
        if (oldVersion < 5) {
          await _createLydollarTables(db);
        }
        if (oldVersion < 6) {
          try {
            await db.execute(
              "ALTER TABLE $_lydollarRatesTable ADD COLUMN source TEXT NOT NULL DEFAULT 'lydollar'",
            );
          } catch (_) {}
        }
        if (oldVersion < 7) {
          try {
            await db.execute(
              "ALTER TABLE $_alertRulesTable ADD COLUMN source_key TEXT NOT NULL DEFAULT ''",
            );
          } catch (_) {}
          try {
            await db.execute(
              "ALTER TABLE $_alertRulesTable ADD COLUMN target_key TEXT NOT NULL DEFAULT ''",
            );
          } catch (_) {}
        }
        if (oldVersion < 8) {
          await _createChartDrawingsTable(db);
        }
        if (oldVersion < 9) {
          try {
            await db.execute(
              "ALTER TABLE $_walletTable ADD COLUMN funding_mode TEXT NOT NULL DEFAULT 'external'",
            );
          } catch (_) {}
          await _createPinnedChartsTable(db);
          try {
            await db.execute(
              'CREATE INDEX IF NOT EXISTS idx_lydollar_source_asset_ts ON $_lydollarRatesTable(source, asset_key, timestamp_utc)',
            );
          } catch (_) {}
        }
        if (oldVersion < 10) {
          await _createP2pDepthTable(db);
        }
      },
    );
    return _db!;
  }

  // ==================== CHART DRAWINGS ====================

  Future<List<ChartDrawing>> getChartDrawings(String chartKey) async {
    final db = await database;
    final rows = await db.query(
      _chartDrawingsTable,
      where: 'chart_key = ?',
      whereArgs: [chartKey],
      orderBy: 'id ASC',
    );
    return rows.map(ChartDrawing.fromMap).toList();
  }

  Future<List<ChartDrawing>> getAllChartDrawings() async {
    final db = await database;
    final rows = await db.query(_chartDrawingsTable, orderBy: 'id ASC');
    return rows.map(ChartDrawing.fromMap).toList();
  }

  Future<int> insertChartDrawing(ChartDrawing drawing) async {
    final db = await database;
    final map = drawing.toMap()..remove('id');
    return db.insert(_chartDrawingsTable, map);
  }

  Future<void> deleteChartDrawing(int id) async {
    final db = await database;
    await db.delete(_chartDrawingsTable, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> updateChartDrawingColor(int id, String colorHex) async {
    final db = await database;
    return db.update(
      _chartDrawingsTable,
      {'color_hex': colorHex},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> updateChartDrawingPoints(
    int id,
    List<ChartDrawingPoint> points,
  ) async {
    final db = await database;
    return db.update(
      _chartDrawingsTable,
      {'points_json': jsonEncode(points.map((p) => p.toJson()).toList())},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> clearChartDrawings(String chartKey) async {
    final db = await database;
    await db.delete(
      _chartDrawingsTable,
      where: 'chart_key = ?',
      whereArgs: [chartKey],
    );
  }

  Future<void> replaceAllChartDrawings(List<ChartDrawing> drawings) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(_chartDrawingsTable);
      final batch = txn.batch();
      for (final d in drawings) {
        batch.insert(_chartDrawingsTable, d.toMap()..remove('id'));
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> _createWalletTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_walletTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        timestamp_utc TEXT NOT NULL,
        timestamp_libya TEXT NOT NULL,
        tx_type TEXT NOT NULL,
        usdt_amount REAL NOT NULL,
        price_lyd REAL NOT NULL,
        fee_amount REAL NOT NULL DEFAULT 0,
        fee_currency TEXT NOT NULL DEFAULT 'usdt',
        funding_mode TEXT NOT NULL DEFAULT 'external',
        note TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_wallet_ts ON $_walletTable(timestamp_utc)',
    );
  }

  Future<void> _createAlertsTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_alertRulesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL,
        metric TEXT NOT NULL,
        condition TEXT NOT NULL,
        threshold REAL NOT NULL,
        window_minutes INTEGER NOT NULL DEFAULT 60,
        is_percent INTEGER NOT NULL DEFAULT 0,
        is_enabled INTEGER NOT NULL DEFAULT 1,
        repeat_mode TEXT NOT NULL DEFAULT 'once',
        cooldown_minutes INTEGER NOT NULL DEFAULT 30,
        last_triggered_utc TEXT,
        note TEXT NOT NULL DEFAULT '',
        source_key TEXT NOT NULL DEFAULT '',
        target_key TEXT NOT NULL DEFAULT '',
        created_utc TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_alertEventsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        rule_id INTEGER,
        timestamp_utc TEXT NOT NULL,
        timestamp_libya TEXT NOT NULL,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        triggered_value REAL NOT NULL,
        was_silenced INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_alert_events_ts ON $_alertEventsTable(timestamp_utc)',
    );
  }

  Future<void> _createSavedPlansTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_savedPlansTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        plan_type TEXT NOT NULL,
        source_mode TEXT NOT NULL,
        config_json TEXT NOT NULL,
        summary_text TEXT NOT NULL DEFAULT '',
        created_utc TEXT NOT NULL,
        updated_utc TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createLydollarTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_lydollarRatesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        msg_id INTEGER NOT NULL,
        asset_key TEXT NOT NULL,
        label_ar TEXT NOT NULL,
        label_en TEXT NOT NULL,
        category TEXT NOT NULL,
        unit TEXT NOT NULL,
        price REAL NOT NULL,
        timestamp_utc TEXT NOT NULL,
        timestamp_libya TEXT NOT NULL,
        source TEXT NOT NULL DEFAULT 'lydollar',
        UNIQUE(msg_id, asset_key)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_lydollar_asset_ts ON $_lydollarRatesTable(asset_key, timestamp_utc)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_lydollar_source_asset_ts ON $_lydollarRatesTable(source, asset_key, timestamp_utc)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_lydollarNewsTable (
        msg_id INTEGER PRIMARY KEY,
        timestamp_utc TEXT NOT NULL,
        timestamp_libya TEXT NOT NULL,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        article_url TEXT
      )
    ''');
  }

  // ==================== PRICE SNAPSHOTS ====================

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

  /// Merges cloud or imported historical snapshots into local SQLite while
  /// deduplicating by UTC minute (`YYYY-MM-DDTHH:MM`).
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
    int? maxPoints = 600,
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

    final all = rows.map(PriceSnapshot.fromMap).toList();
    if (maxPoints != null && all.length > maxPoints && maxPoints >= 2) {
      return downsample(all, maxPoints);
    }
    return all;
  }

  /// Fetches historical snapshots from [cutoffUtc] onwards, prepending one
  /// anchor snapshot strictly before [cutoffUtc] when available so curves
  /// have an accurate opening price.
  Future<List<PriceSnapshot>> getSnapshotsSince(
    DateTime cutoffUtc, {
    int maxPoints = 240,
  }) async {
    final db = await database;
    final cutoffIso = cutoffUtc.toUtc().toIso8601String();

    final beforeRows = await db.query(
      _tableName,
      where: 'timestamp_utc < ?',
      whereArgs: [cutoffIso],
      orderBy: 'timestamp_utc DESC',
      limit: 1,
    );

    final rows = await db.query(
      _tableName,
      where: 'timestamp_utc >= ?',
      whereArgs: [cutoffIso],
      orderBy: 'timestamp_utc ASC',
    );

    var inWindow = rows.map(PriceSnapshot.fromMap).toList();
    if (maxPoints >= 2 && inWindow.length > maxPoints) {
      inWindow = downsample(inWindow, maxPoints);
    }

    if (beforeRows.isNotEmpty) {
      return [PriceSnapshot.fromMap(beforeRows.first), ...inWindow];
    }
    return inWindow;
  }

  /// Fetches every raw price snapshot without downsampling for backup/export.
  Future<List<PriceSnapshot>> getAllSnapshotsRaw() async {
    final db = await database;
    final rows = await db.query(_tableName, orderBy: 'timestamp_utc ASC');
    return rows.map(PriceSnapshot.fromMap).toList();
  }

  static List<PriceSnapshot> downsample(
    List<PriceSnapshot> input,
    int maxPoints,
  ) {
    if (input.length <= maxPoints || maxPoints < 2) return input;
    final result = <PriceSnapshot>[];
    final step = (input.length - 1) / (maxPoints - 1);
    for (var i = 0; i < maxPoints - 1; i++) {
      result.add(input[(i * step).round()]);
    }
    result.add(input.last);
    return result;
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

  // ==================== WALLET TRANSACTIONS ====================

  Future<int> insertTransaction(WalletTransaction tx) async {
    final db = await database;
    final map = tx.toMap()..remove('id');
    return db.insert(_walletTable, map);
  }

  Future<int> updateTransaction(WalletTransaction tx) async {
    if (tx.id == null) return 0;
    final db = await database;
    final map = tx.toMap()..remove('id');
    return db.update(
      _walletTable,
      map,
      where: 'id = ?',
      whereArgs: [tx.id],
    );
  }

  Future<int> deleteTransaction(int id) async {
    final db = await database;
    return db.delete(_walletTable, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<WalletTransaction>> getTransactions() async {
    final db = await database;
    final rows = await db.query(
      _walletTable,
      orderBy: 'timestamp_utc DESC, id DESC',
    );
    return rows.map(WalletTransaction.fromMap).toList();
  }

  Future<int> getTransactionCount() async {
    final db = await database;
    final res = await db.rawQuery('SELECT COUNT(*) AS c FROM $_walletTable');
    return Sqflite.firstIntValue(res) ?? 0;
  }

  Future<int> clearTransactions() async {
    final db = await database;
    return db.delete(_walletTable);
  }

  Future<void> replaceAllTransactions(List<WalletTransaction> items) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(_walletTable);
      final batch = txn.batch();
      for (final tx in items) {
        final map = tx.toMap()..remove('id');
        batch.insert(_walletTable, map);
      }
      await batch.commit(noResult: true);
    });
  }

  // ==================== ALERT RULES & EVENTS ====================

  Future<int> insertAlertRule(AlertRule rule) async {
    final db = await database;
    final map = rule.toMap()..remove('id');
    return db.insert(_alertRulesTable, map);
  }

  Future<int> updateAlertRule(AlertRule rule) async {
    if (rule.id == null) return 0;
    final db = await database;
    final map = rule.toMap()..remove('id');
    return db.update(
      _alertRulesTable,
      map,
      where: 'id = ?',
      whereArgs: [rule.id],
    );
  }

  Future<int> deleteAlertRule(int id) async {
    final db = await database;
    return db.delete(_alertRulesTable, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<AlertRule>> getAlertRules() async {
    final db = await database;
    final rows = await db.query(
      _alertRulesTable,
      orderBy: 'is_enabled DESC, id DESC',
    );
    return rows.map(AlertRule.fromMap).toList();
  }

  Future<int> getActiveAlertRuleCount() async {
    final db = await database;
    final res = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM $_alertRulesTable WHERE is_enabled = 1',
    );
    return Sqflite.firstIntValue(res) ?? 0;
  }

  Future<void> replaceAllAlertRules(List<AlertRule> rules) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(_alertRulesTable);
      final batch = txn.batch();
      for (final rule in rules) {
        final map = rule.toMap()..remove('id');
        batch.insert(_alertRulesTable, map);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<int> insertAlertEvent(AlertEvent event) async {
    final db = await database;
    final map = event.toMap()..remove('id');
    return db.insert(_alertEventsTable, map);
  }

  Future<List<AlertEvent>> getAlertEvents({int limit = 100}) async {
    final db = await database;
    final rows = await db.query(
      _alertEventsTable,
      orderBy: 'timestamp_utc DESC, id DESC',
      limit: limit,
    );
    return rows.map(AlertEvent.fromMap).toList();
  }

  Future<int> clearAlertEvents() async {
    final db = await database;
    return db.delete(_alertEventsTable);
  }

  // ==================== SAVED PLANS ====================

  Future<int> insertSavedPlan(SavedPlan plan) async {
    final db = await database;
    final map = plan.toMap()..remove('id');
    return db.insert(_savedPlansTable, map);
  }

  Future<int> updateSavedPlan(SavedPlan plan) async {
    if (plan.id == null) return 0;
    final db = await database;
    final map = plan.toMap()..remove('id');
    return db.update(
      _savedPlansTable,
      map,
      where: 'id = ?',
      whereArgs: [plan.id],
    );
  }

  Future<int> deleteSavedPlan(int id) async {
    final db = await database;
    return db.delete(_savedPlansTable, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<SavedPlan>> getSavedPlans() async {
    final db = await database;
    final rows = await db.query(
      _savedPlansTable,
      orderBy: 'updated_utc DESC, id DESC',
    );
    return rows.map(SavedPlan.fromMap).toList();
  }

  Future<void> replaceAllSavedPlans(List<SavedPlan> plans) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(_savedPlansTable);
      final batch = txn.batch();
      for (final p in plans) {
        final map = p.toMap()..remove('id');
        batch.insert(_savedPlansTable, map);
      }
      await batch.commit(noResult: true);
    });
  }

  // ==================== @LYDOLLAR RATES & NEWS ====================

  Future<void> upsertLydollarRates(List<LydollarRatePoint> points) async {
    if (points.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final pt in points) {
        final map = pt.toMap()..remove('id');
        batch.insert(
          _lydollarRatesTable,
          map,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> upsertLydollarNews(List<LydollarNewsItem> items) async {
    if (items.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final item in items) {
        batch.insert(
          _lydollarNewsTable,
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<LydollarRatePoint>> getLydollarHistory(
    String assetKey, {
    String? source,
    TimeframeFilter timeframe = TimeframeFilter.all,
    int? maxPoints = 600,
  }) async {
    final db = await database;
    final parsed = PriceSeriesKey.parse(assetKey);
    final resolvedAsset = parsed.assetKey;
    final resolvedSource =
        (source != null && source.isNotEmpty) ? source : parsed.source;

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

    final clauses = <String>['asset_key = ?'];
    final whereArgs = <Object?>[resolvedAsset];
    if (resolvedSource != null && resolvedSource.isNotEmpty) {
      clauses.add('source = ?');
      whereArgs.add(resolvedSource);
    }
    if (cutoff != null) {
      clauses.add('timestamp_utc >= ?');
      whereArgs.add(cutoff.toIso8601String());
    }

    final rows = await db.query(
      _lydollarRatesTable,
      where: clauses.join(' AND '),
      whereArgs: whereArgs,
      orderBy: 'timestamp_utc ASC, msg_id ASC',
    );
    final all = rows.map(LydollarRatePoint.fromMap).toList();
    if (maxPoints != null && all.length > maxPoints && maxPoints >= 2) {
      final out = <LydollarRatePoint>[];
      final step = (all.length - 1) / (maxPoints - 1);
      for (var i = 0; i < maxPoints - 1; i++) {
        out.add(all[(i * step).round()]);
      }
      out.add(all.last);
      return out;
    }
    return all;
  }

  LydollarAssetSummary _buildSummaryFromPoints(
    String assetKey,
    List<LydollarRatePoint> list,
  ) {
    final latest = list.last;
    double? prev;
    for (var i = list.length - 2; i >= 0; i--) {
      if (list[i].price != latest.price) {
        prev = list[i].price;
        break;
      }
    }
    prev ??= list.length >= 2 ? list[list.length - 2].price : null;

    final cutoff24 = latest.timestampUtc.subtract(const Duration(hours: 24));
    final cutoff7d = latest.timestampUtc.subtract(const Duration(days: 7));
    double? base24;
    double? base7d;
    for (final pt in list) {
      if (base24 == null && !pt.timestampUtc.isBefore(cutoff24)) {
        base24 = pt.price;
      }
      if (base7d == null && !pt.timestampUtc.isBefore(cutoff7d)) {
        base7d = pt.price;
      }
    }
    final chg24 = (base24 != null && base24 > 0 && base24 != latest.price)
        ? ((latest.price - base24) / base24) * 100.0
        : (base24 != null && base24 > 0 ? 0.0 : null);
    final chg7d = (base7d != null && base7d > 0)
        ? ((latest.price - base7d) / base7d) * 100.0
        : null;

    final sparkStart = list.length > 14 ? list.length - 14 : 0;
    final sparkline = list.sublist(sparkStart).map((e) => e.price).toList();

    return LydollarAssetSummary(
      assetKey: assetKey,
      labelAr: latest.labelAr,
      labelEn: latest.labelEn,
      category: latest.category,
      unit: latest.unit,
      latestPrice: latest.price,
      previousPrice: prev,
      latestUtc: latest.timestampUtc,
      latestLibya: latest.timestampLibya,
      pointCount: list.length,
      sparkline: sparkline,
      change24hPercent: chg24,
      change7dPercent: chg7d,
      latestSource: latest.source,
    );
  }

  Future<List<LydollarAssetSummary>> getAllLydollarAssetSummaries() async {
    final db = await database;
    final rows = await db.query(
      _lydollarRatesTable,
      orderBy: 'timestamp_utc ASC, msg_id ASC',
    );
    if (rows.isEmpty) return const [];

    final grouped = <String, List<LydollarRatePoint>>{};
    for (final r in rows) {
      final pt = LydollarRatePoint.fromMap(r);
      grouped.putIfAbsent(pt.assetKey, () => []).add(pt);
    }

    final summaries = <LydollarAssetSummary>[];
    grouped.forEach((key, list) {
      if (list.isEmpty) return;
      summaries.add(_buildSummaryFromPoints(key, list));
    });

    summaries.sort((a, b) {
      final ra = LydollarCanonicalOrder.rankOf(a.assetKey);
      final rb = LydollarCanonicalOrder.rankOf(b.assetKey);
      if (ra != rb) return ra.compareTo(rb);
      return a.labelAr.compareTo(b.labelAr);
    });

    return summaries;
  }

  /// Returns one summary per `(asset_key, source)` pair so every source's exact
  /// rates and sparklines can be inspected or charted independently.
  Future<List<LydollarAssetSummary>> getLydollarAssetSummariesBySource({
    String? sourceFilter,
  }) async {
    final db = await database;
    final rows = await db.query(
      _lydollarRatesTable,
      where: (sourceFilter != null && sourceFilter.isNotEmpty)
          ? 'source = ?'
          : null,
      whereArgs: (sourceFilter != null && sourceFilter.isNotEmpty)
          ? [sourceFilter]
          : null,
      orderBy: 'timestamp_utc ASC, msg_id ASC',
    );
    if (rows.isEmpty) return const [];

    final grouped = <String, List<LydollarRatePoint>>{};
    for (final r in rows) {
      final pt = LydollarRatePoint.fromMap(r);
      final compKey = '${pt.assetKey}@${pt.source}';
      grouped.putIfAbsent(compKey, () => []).add(pt);
    }

    final summaries = <LydollarAssetSummary>[];
    grouped.forEach((_, list) {
      if (list.isEmpty) return;
      summaries.add(_buildSummaryFromPoints(list.last.assetKey, list));
    });

    summaries.sort((a, b) {
      final ra = LydollarCanonicalOrder.rankOf(a.assetKey);
      final rb = LydollarCanonicalOrder.rankOf(b.assetKey);
      if (ra != rb) return ra.compareTo(rb);
      final sa = PriceSeriesKey.sourceRank(a.latestSource);
      final sb = PriceSeriesKey.sourceRank(b.latestSource);
      if (sa != sb) return sa.compareTo(sb);
      return a.labelAr.compareTo(b.labelAr);
    });

    return summaries;
  }

  // ==================== PINNED CUSTOM CHARTS ====================

  Future<void> _createPinnedChartsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_pinnedChartsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        series_keys_json TEXT NOT NULL,
        timeframe TEXT NOT NULL DEFAULT 'd7',
        percent_mode INTEGER NOT NULL DEFAULT 0,
        overlap_only INTEGER NOT NULL DEFAULT 1,
        is_pinned INTEGER NOT NULL DEFAULT 1,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_utc TEXT NOT NULL
      )
    ''');
  }

  Future<List<PinnedCustomChart>> getPinnedCharts({bool pinnedOnly = false}) async {
    final db = await database;
    final rows = await db.query(
      _pinnedChartsTable,
      where: pinnedOnly ? 'is_pinned = 1' : null,
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(PinnedCustomChart.fromMap).toList();
  }

  Future<int> insertPinnedChart(PinnedCustomChart chart) async {
    final db = await database;
    final map = chart.toMap()..remove('id');
    return db.insert(_pinnedChartsTable, map);
  }

  Future<int> updatePinnedChart(PinnedCustomChart chart) async {
    if (chart.id == null) return 0;
    final db = await database;
    final map = chart.toMap()..remove('id');
    return db.update(
      _pinnedChartsTable,
      map,
      where: 'id = ?',
      whereArgs: [chart.id],
    );
  }

  Future<int> deletePinnedChart(int id) async {
    final db = await database;
    await clearChartDrawings('pinned_chart_$id');
    return db.delete(_pinnedChartsTable, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> replaceAllPinnedCharts(List<PinnedCustomChart> charts) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(_pinnedChartsTable);
      final batch = txn.batch();
      for (final c in charts) {
        batch.insert(_pinnedChartsTable, c.toMap()..remove('id'));
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> bulkUpdateTransactions(List<WalletTransaction> txs) async {
    if (txs.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final tx in txs) {
        if (tx.id == null) continue;
        final map = tx.toMap()..remove('id');
        batch.update(
          _walletTable,
          map,
          where: 'id = ?',
          whereArgs: [tx.id],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<int?> getOldestLydollarMsgId() async {
    final db = await database;
    final res = await db.rawQuery(
      "SELECT MIN(msg_id) AS m FROM $_lydollarRatesTable WHERE source = 'lydollar'",
    );
    return Sqflite.firstIntValue(res);
  }

  Future<List<LydollarNewsItem>> getLydollarNews({int limit = 40}) async {
    final db = await database;
    final rows = await db.query(
      _lydollarNewsTable,
      orderBy: 'timestamp_utc DESC, msg_id DESC',
      limit: limit,
    );
    return rows.map(LydollarNewsItem.fromMap).toList();
  }

  Future<void> _createChartDrawingsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_chartDrawingsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        chart_key TEXT NOT NULL,
        tool TEXT NOT NULL,
        points_json TEXT NOT NULL,
        color_hex TEXT NOT NULL,
        text TEXT NOT NULL DEFAULT '',
        created_utc TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_chart_drawings_key ON $_chartDrawingsTable(chart_key)',
    );
  }

  // ==================== P2P ORDER BOOK DEPTH SNAPSHOTS ====================

  Future<void> _createP2pDepthTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_p2pDepthTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        timestamp_utc TEXT NOT NULL UNIQUE,
        timestamp_libya TEXT NOT NULL,
        mid_price REAL NOT NULL DEFAULT 0,
        spread REAL NOT NULL DEFAULT 0,
        total_buy_usdt REAL NOT NULL DEFAULT 0,
        total_sell_usdt REAL NOT NULL DEFAULT 0,
        filled_usdt REAL NOT NULL DEFAULT 0,
        cancelled_usdt REAL NOT NULL DEFAULT 0,
        payload_json TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_p2p_depth_ts ON $_p2pDepthTable(timestamp_utc)',
    );
  }

  Future<void> upsertP2pDepthSnapshot(P2POrderBookSnapshot snap) async {
    final db = await database;
    await db.insert(
      _p2pDepthTable,
      snap.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> upsertP2pDepthSnapshots(List<P2POrderBookSnapshot> list) async {
    if (list.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final snap in list) {
        batch.insert(
          _p2pDepthTable,
          snap.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<P2POrderBookSnapshot>> getP2pDepthSnapshots({
    int limit = 300,
  }) async {
    final db = await database;
    final rows = await db.query(
      _p2pDepthTable,
      orderBy: 'timestamp_utc DESC',
      limit: limit,
    );
    return rows.map(P2POrderBookSnapshot.fromDbMap).toList();
  }

  Future<P2POrderBookSnapshot?> getLatestP2pDepthSnapshot() async {
    final list = await getP2pDepthSnapshots(limit: 1);
    return list.isEmpty ? null : list.first;
  }

  Future<void> close() async {
    final db = _db;
    if (db != null && db.isOpen) {
      await db.close();
    }
    _db = null;
  }
}
