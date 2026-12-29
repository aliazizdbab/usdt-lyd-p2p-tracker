import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/alert_rule.dart';
import '../models/app_settings.dart';
import '../models/chart_drawing.dart';
import '../models/pinned_custom_chart.dart';
import '../models/price_snapshot.dart';
import '../models/saved_plan.dart';
import '../models/wallet_transaction.dart';
import 'database_service.dart';

class DriveBackupException implements Exception {
  DriveBackupException(this.message, {this.isOAuthNotConfigured = false});
  final String message;
  final bool isOAuthNotConfigured;

  @override
  String toString() => message;
}

class DriveBackupMetadata {
  const DriveBackupMetadata({
    required this.fileId,
    required this.modifiedTimeUtc,
    required this.sizeBytes,
  });

  final String fileId;
  final DateTime? modifiedTimeUtc;
  final int sizeBytes;
}

class BackupRestoreResult {
  const BackupRestoreResult({
    required this.transactionsRestored,
    required this.snapshotsMerged,
    required this.restoredSettings,
  });

  final int transactionsRestored;
  final int snapshotsMerged;
  final AppSettings? restoredSettings;
}

class GoogleDriveBackupService {
  GoogleDriveBackupService({http.Client? client})
      : _client = client ?? http.Client();

  static const String backupFileName = 'usdt_lyd_full_backup.json';
  static const String backupType = 'full_private_backup';
  static const String _kLastDriveBackupUtc = 'last_drive_backup_utc';
  static const List<String> _scopes = [
    'https://www.googleapis.com/auth/drive.appdata',
  ];

  final http.Client _client;
  final GoogleSignIn _googleSignIn = GoogleSignIn(scopes: _scopes);

  GoogleSignInAccount? get currentUser => _googleSignIn.currentUser;

  Future<GoogleSignInAccount?> signInSilently() async {
    try {
      return await _googleSignIn.signInSilently();
    } catch (e) {
      debugPrint('Silent Google sign-in skipped: $e');
      return null;
    }
  }

  Future<GoogleSignInAccount?> signIn() async {
    try {
      final account = await _googleSignIn.signIn();
      if (account == null) return null;
      return account;
    } on PlatformException catch (e) {
      final msg = e.message ?? e.code;
      final isConfigError = msg.contains('ApiException: 10') ||
          msg.contains('DEVELOPER_ERROR') ||
          e.code == 'sign_in_failed';
      throw DriveBackupException(
        isConfigError
            ? 'Google Sign-In needs OAuth Client ID (SHA-1) configured in Google Cloud Console. Local JSON backup works right now!'
            : 'Google Sign-In failed: $msg',
        isOAuthNotConfigured: isConfigError,
      );
    } catch (e) {
      throw DriveBackupException('Google Sign-In failed: $e');
    }
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut();
  }

  static Future<String?> getLastDriveBackupUtc() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kLastDriveBackupUtc);
  }

  Future<Map<String, String>> _authHeaders() async {
    final account =
        _googleSignIn.currentUser ?? await _googleSignIn.signInSilently();
    if (account == null) {
      throw DriveBackupException('Not signed in to Google.');
    }
    final headers = await account.authHeaders;
    return Map<String, String>.from(headers);
  }

  Future<String> buildFullBackupJson(AppSettings settings) async {
    final db = DatabaseService.instance;
    final snapshots = await db.getAllSnapshotsRaw();
    final transactions = await db.getTransactions();
    final alertRules = await db.getAlertRules();
    final savedPlans = await db.getSavedPlans();
    final drawings = await db.getAllChartDrawings();
    final pinnedCharts = await db.getPinnedCharts();

    final payload = {
      'type': backupType,
      'version': 6,
      'updated_utc': DateTime.now().toUtc().toIso8601String(),
      'settings': settings.toBackupJson(),
      'wallet_transactions': transactions.map((t) => t.toJson()).toList(),
      'alert_rules': alertRules.map((r) => r.toJson()).toList(),
      'saved_plans': savedPlans.map((p) => p.toJson()).toList(),
      'chart_drawings': drawings.map((d) => d.toJson()).toList(),
      'pinned_charts': pinnedCharts.map((c) => c.toJson()).toList(),
      'price_snapshots': snapshots.map((s) => s.toMap()..remove('id')).toList(),
    };
    return jsonEncode(payload);
  }

  Future<DriveBackupMetadata?> getBackupMetadata() async {
    final headers = await _authHeaders();
    final query = Uri.encodeQueryComponent(
      "name = '$backupFileName' and trashed = false",
    );
    final uri = Uri.parse(
      'https://www.googleapis.com/drive/v3/files?spaces=appDataFolder&q=$query&fields=files(id,name,modifiedTime,size)&pageSize=1',
    );
    final resp = await _client
        .get(uri, headers: headers)
        .timeout(const Duration(seconds: 20));
    if (resp.statusCode != 200) {
      throw DriveBackupException(
        'Google Drive lookup failed (HTTP ${resp.statusCode}).',
      );
    }

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final files = (data['files'] as List<dynamic>?) ?? const [];
    if (files.isEmpty) return null;

    final f = files.first as Map<String, dynamic>;
    return DriveBackupMetadata(
      fileId: f['id'] as String,
      modifiedTimeUtc: DateTime.tryParse((f['modifiedTime'] as String?) ?? '')
          ?.toUtc(),
      sizeBytes: int.tryParse((f['size'] as String?) ?? '0') ?? 0,
    );
  }

  /// Uploads or updates `usdt_lyd_full_backup.json` in Google Drive appDataFolder.
  Future<DateTime> backupNow(AppSettings settings) async {
    final headers = await _authHeaders();
    final existing = await getBackupMetadata();
    final jsonContent = await buildFullBackupJson(settings);
    final jsonBytes = utf8.encode(jsonContent);

    http.Response resp;
    if (existing != null) {
      final uploadUri = Uri.parse(
        'https://www.googleapis.com/upload/drive/v3/files/${existing.fileId}?uploadType=media',
      );
      resp = await _client
          .patch(
            uploadUri,
            headers: {
              ...headers,
              'Content-Type': 'application/json; charset=UTF-8',
            },
            body: jsonBytes,
          )
          .timeout(const Duration(seconds: 45));
    } else {
      const boundary = '----p2p_lyd_backup_boundary_9821';
      final metadata = jsonEncode({
        'name': backupFileName,
        'parents': ['appDataFolder'],
        'mimeType': 'application/json',
      });
      final bodyBuilder = BytesBuilder(copy: false)
        ..add(utf8.encode('--$boundary\r\n'))
        ..add(utf8.encode('Content-Type: application/json; charset=UTF-8\r\n\r\n'))
        ..add(utf8.encode('$metadata\r\n'))
        ..add(utf8.encode('--$boundary\r\n'))
        ..add(utf8.encode('Content-Type: application/json; charset=UTF-8\r\n\r\n'))
        ..add(jsonBytes)
        ..add(utf8.encode('\r\n--$boundary--\r\n'));

      final uploadUri = Uri.parse(
        'https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart',
      );
      resp = await _client
          .post(
            uploadUri,
            headers: {
              ...headers,
              'Content-Type': 'multipart/related; boundary=$boundary',
            },
            body: bodyBuilder.toBytes(),
          )
          .timeout(const Duration(seconds: 45));
    }

    if (resp.statusCode != 200 && resp.statusCode != 201) {
      throw DriveBackupException(
        'Google Drive upload failed (HTTP ${resp.statusCode}).',
      );
    }

    final nowUtc = DateTime.now().toUtc();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastDriveBackupUtc, nowUtc.toIso8601String());
    return nowUtc;
  }

  /// Downloads `usdt_lyd_full_backup.json` from Google Drive and restores it.
  Future<BackupRestoreResult> restoreFromDrive(AppSettings current) async {
    final headers = await _authHeaders();
    final meta = await getBackupMetadata();
    if (meta == null) {
      throw DriveBackupException('No backup found in Google Drive yet.');
    }

    final uri = Uri.parse(
      'https://www.googleapis.com/drive/v3/files/${meta.fileId}?alt=media',
    );
    final resp = await _client
        .get(uri, headers: headers)
        .timeout(const Duration(seconds: 45));
    if (resp.statusCode != 200) {
      throw DriveBackupException(
        'Google Drive download failed (HTTP ${resp.statusCode}).',
      );
    }

    return _applyFullBackupJson(utf8.decode(resp.bodyBytes), current);
  }

  /// Exports a complete private backup JSON (wallet + prices + settings) locally.
  Future<void> exportLocalFullBackup({
    required AppSettings settings,
    required String subject,
  }) async {
    final jsonContent = await buildFullBackupJson(settings);
    final dir = await getTemporaryDirectory();
    final now = DateTime.now().toUtc();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final file = File(p.join(dir.path, 'usdt_lyd_full_backup_$stamp.json'));
    await file.writeAsString(jsonContent, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: subject,
      ),
    );
  }

  /// Imports a complete local backup JSON (wallet + prices + settings).
  /// Returns null if user cancelled.
  Future<BackupRestoreResult?> importLocalFullBackup(
    AppSettings current,
  ) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (files.isEmpty) return null;

    final file = files.first;
    final bytes = await file.readAsBytes();
    final content = utf8.decode(bytes);

    return _applyFullBackupJson(content, current);
  }

  Future<BackupRestoreResult> _applyFullBackupJson(
    String rawJson,
    AppSettings current,
  ) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw DriveBackupException('Invalid backup file format.');
    }

    final db = DatabaseService.instance;
    var txRestored = 0;
    var snapMerged = 0;
    AppSettings? restoredSettings;

    if (decoded['wallet_transactions'] is List) {
      final list = (decoded['wallet_transactions'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(WalletTransaction.fromMap)
          .toList();
      await db.replaceAllTransactions(list);
      txRestored = list.length;
    }

    if (decoded['alert_rules'] is List) {
      final rules = (decoded['alert_rules'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(AlertRule.fromMap)
          .toList();
      await db.replaceAllAlertRules(rules);
    }

    if (decoded['saved_plans'] is List) {
      final plans = (decoded['saved_plans'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(SavedPlan.fromMap)
          .toList();
      await db.replaceAllSavedPlans(plans);
    }

    if (decoded['chart_drawings'] is List) {
      final drawings = (decoded['chart_drawings'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(ChartDrawing.fromMap)
          .toList();
      await db.replaceAllChartDrawings(drawings);
    }

    if (decoded['pinned_charts'] is List) {
      final charts = (decoded['pinned_charts'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(PinnedCustomChart.fromMap)
          .toList();
      await db.replaceAllPinnedCharts(charts);
    }

    final snapList = decoded['price_snapshots'] ?? decoded['snapshots'];
    if (snapList is List) {
      final snaps = snapList
          .whereType<Map<String, dynamic>>()
          .map(PriceSnapshot.fromMap)
          .toList();
      snapMerged = await db.mergeSnapshots(snaps);
    }

    if (decoded['settings'] is Map<String, dynamic>) {
      restoredSettings = current.mergeFromBackupJson(
        decoded['settings'] as Map<String, dynamic>,
      );
      await restoredSettings.save();
    }

    return BackupRestoreResult(
      transactionsRestored: txRestored,
      snapshotsMerged: snapMerged,
      restoredSettings: restoredSettings,
    );
  }

  void dispose() => _client.close();
}
