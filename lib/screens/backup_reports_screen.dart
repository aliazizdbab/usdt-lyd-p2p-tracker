import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/price_snapshot.dart';
import '../models/wallet_transaction.dart';
import '../services/cloud_history_service.dart';
import '../services/database_service.dart';
import '../services/google_drive_backup_service.dart';
import '../services/market_data_service.dart';
import '../services/pdf_report_service.dart';
import '../services/wallet_calculator.dart';
import '../theme/app_theme.dart';

class BackupReportsScreen extends StatefulWidget {
  const BackupReportsScreen({
    super.key,
    required this.strings,
    required this.settings,
    required this.driveService,
    required this.googleUser,
    required this.lastBackupUtc,
    required this.transactions,
    required this.totalSnapshots,
    required this.liveSellPrice,
    required this.onSettingsChanged,
    required this.onGoogleUserChanged,
    required this.onBackupTimestampChanged,
    required this.onDataReloadRequired,
    required this.onSyncFullCloudArchive,
  });

  final AppStrings strings;
  final AppSettings settings;
  final GoogleDriveBackupService driveService;
  final GoogleSignInAccount? googleUser;
  final String? lastBackupUtc;
  final List<WalletTransaction> transactions;
  final int totalSnapshots;
  final double liveSellPrice;
  final Future<void> Function(AppSettings next) onSettingsChanged;
  final ValueChanged<GoogleSignInAccount?> onGoogleUserChanged;
  final ValueChanged<String?> onBackupTimestampChanged;
  final Future<void> Function() onDataReloadRequired;
  final Future<void> Function() onSyncFullCloudArchive;

  @override
  State<BackupReportsScreen> createState() => _BackupReportsScreenState();
}

class _BackupReportsScreenState extends State<BackupReportsScreen> {
  TimeframeFilter _reportPeriod = TimeframeFilter.all;
  bool _busyGoogle = false;
  bool _busyPdf = false;
  bool _busyMarket = false;
  bool _busyCloud = false;
  Map<String, dynamic> _cloudMeta = const {};

  @override
  void initState() {
    super.initState();
    _loadCloudMeta();
  }

  Future<void> _loadCloudMeta() async {
    final meta = await CloudHistoryService.getCachedArchiveMeta();
    if (mounted) setState(() => _cloudMeta = meta);
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  String _periodLabel(TimeframeFilter tf, AppStrings s) {
    switch (tf) {
      case TimeframeFilter.h1:
        return '1H';
      case TimeframeFilter.h24:
        return '24H';
      case TimeframeFilter.d7:
        return '7D';
      case TimeframeFilter.d30:
        return '30D';
      case TimeframeFilter.all:
        return s.txAll;
    }
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() => _busyGoogle = true);
    try {
      final account = await widget.driveService.signIn();
      widget.onGoogleUserChanged(account);
      if (account != null) {
        final meta = await widget.driveService.getBackupMetadata();
        if (meta?.modifiedTimeUtc != null) {
          widget.onBackupTimestampChanged(meta!.modifiedTimeUtc!.toIso8601String());
        }
      }
    } on DriveBackupException catch (e) {
      if (e.isOAuthNotConfigured && mounted) {
        await _showGoogleOAuthHelpDialog();
      } else {
        _snack(e.message);
      }
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busyGoogle = false);
    }
  }

  Future<void> _showGoogleOAuthHelpDialog() async {
    final s = widget.strings;
    const pkgName = 'ly.p2p.usdt_lyd_tracker';
    const sha1 = '9F:8F:71:74:8E:24:F9:36:0C:32:65:E3:67:F5:E8:FF:B3:FC:68:41';

    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: s.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.border),
          ),
          title: Row(
            children: [
              const Icon(Icons.key_rounded, color: AppColors.binanceGold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.googleSetupTitle,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  s.googleSetupIntro,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                Text(s.googleSetupStep1, style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                Text(s.googleSetupStep2, style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                Text(s.googleSetupStep3, style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 10),
                _CopyRow(
                  label: s.pkgNameLabel,
                  value: pkgName,
                  onCopy: () {
                    Clipboard.setData(const ClipboardData(text: pkgName));
                    _snack(s.copiedLabel);
                  },
                ),
                const SizedBox(height: 8),
                _CopyRow(
                  label: s.sha1Label,
                  value: sha1,
                  onCopy: () {
                    Clipboard.setData(const ClipboardData(text: sha1));
                    _snack(s.copiedLabel);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.close),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.binanceGold,
                foregroundColor: AppColors.background,
              ),
              onPressed: () {
                launchUrl(
                  Uri.parse('https://console.cloud.google.com/apis/credentials'),
                  mode: LaunchMode.externalApplication,
                );
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(
                s.openGoogleConsole,
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleGoogleBackup() async {
    final s = widget.strings;
    setState(() => _busyGoogle = true);
    try {
      final ts = await widget.driveService.backupNow(widget.settings);
      widget.onBackupTimestampChanged(ts.toIso8601String());
      _snack(s.backupSuccess);
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busyGoogle = false);
    }
  }

  Future<void> _handleGoogleRestore() async {
    final s = widget.strings;
    setState(() => _busyGoogle = true);
    try {
      final res = await widget.driveService.restoreFromDrive(widget.settings);
      if (res.restoredSettings != null) {
        await widget.onSettingsChanged(res.restoredSettings!);
      }
      await widget.onDataReloadRequired();
      _snack(s.restoreSuccess(res.transactionsRestored, res.snapshotsMerged));
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busyGoogle = false);
    }
  }

  Future<void> _handleLocalBackupExport() async {
    setState(() => _busyGoogle = true);
    try {
      await widget.driveService.exportLocalFullBackup(
        settings: widget.settings,
        subject: 'Binance P2P Libya Full Backup',
      );
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busyGoogle = false);
    }
  }

  Future<void> _handleLocalBackupImport() async {
    final s = widget.strings;
    setState(() => _busyGoogle = true);
    try {
      final res = await widget.driveService.importLocalFullBackup(widget.settings);
      if (res == null) return;
      if (res.restoredSettings != null) {
        await widget.onSettingsChanged(res.restoredSettings!);
      }
      await widget.onDataReloadRequired();
      _snack(s.restoreSuccess(res.transactionsRestored, res.snapshotsMerged));
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busyGoogle = false);
    }
  }

  Future<void> _generatePdf({required bool share}) async {
    final s = widget.strings;
    setState(() => _busyPdf = true);
    try {
      final market = _reportPeriod == TimeframeFilter.all
          ? await DatabaseService.instance.getAllSnapshotsRaw()
          : await DatabaseService.instance.getSnapshots(
              timeframe: _reportPeriod,
              maxPoints: null,
            );
      final summary = WalletCalculator.calculate(
        widget.transactions,
        widget.liveSellPrice,
      );
      if (share) {
        await PdfReportService.shareReportPdf(
          isArabic: s.isArabic,
          periodLabel: _periodLabel(_reportPeriod, s),
          summary: summary,
          marketSnapshots: market,
        );
      } else {
        await PdfReportService.printReport(
          isArabic: s.isArabic,
          periodLabel: _periodLabel(_reportPeriod, s),
          summary: summary,
          marketSnapshots: market,
        );
      }
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busyPdf = false);
    }
  }

  Future<void> _exportMarketJson() async {
    final s = widget.strings;
    setState(() => _busyMarket = true);
    try {
      final count = await MarketDataService.exportMarketJsonAndShare(
        subject: 'USDT/LYD Binance P2P Market Data',
      );
      if (count == 0) _snack(s.noDataToExport);
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busyMarket = false);
    }
  }

  Future<void> _exportMarketCsv() async {
    final s = widget.strings;
    setState(() => _busyMarket = true);
    try {
      final count = await MarketDataService.exportMarketCsvAndShare(
        subject: 'USDT/LYD Binance P2P Market Data (CSV)',
      );
      if (count == 0) _snack(s.noDataToExport);
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busyMarket = false);
    }
  }

  Future<void> _importMarket() async {
    final s = widget.strings;
    setState(() => _busyMarket = true);
    try {
      final count = await MarketDataService.pickAndImportMarketData();
      if (count == null) return;
      if (count > 0) {
        await widget.onDataReloadRequired();
        _snack(s.importMarketSuccess(count));
      } else {
        _snack(s.importMarketEmpty);
      }
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busyMarket = false);
    }
  }

  Future<void> _syncCloudArchive() async {
    setState(() => _busyCloud = true);
    try {
      await widget.onSyncFullCloudArchive();
      await _loadCloudMeta();
    } finally {
      if (mounted) setState(() => _busyCloud = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final user = widget.googleUser;
    final lastStr = widget.lastBackupUtc != null
        ? (() {
            final dt = DateTime.tryParse(widget.lastBackupUtc!)?.toUtc();
            return dt != null ? PriceSnapshot.formatLibyaTime(dt) : s.neverBackedUp;
          })()
        : s.neverBackedUp;
    final archivedMonths = (_cloudMeta['months'] as num?)?.toInt() ?? 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        // 1. Google Sign-In & Auto-Backup Card
        _SectionCard(
          icon: Icons.cloud_done_rounded,
          iconColor: const Color(0xFF38BDF8),
          title: s.googleBackupTitle,
          subtitle: s.googleBackupSubtitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (user == null) ...[
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF38BDF8),
                    foregroundColor: AppColors.background,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _busyGoogle ? null : _handleGoogleSignIn,
                  icon: _busyGoogle
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.background,
                          ),
                        )
                      : const Icon(Icons.login_rounded),
                  label: Text(
                    s.signInWithGoogle,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton.icon(
                  onPressed: _showGoogleOAuthHelpDialog,
                  icon: const Icon(Icons.help_outline_rounded, size: 16),
                  label: Text(
                    s.googleSetupHelpBtn,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ]
              else ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.background.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: AppColors.surfaceElevated,
                        backgroundImage: user.photoUrl != null
                            ? NetworkImage(user.photoUrl!)
                            : null,
                        child: user.photoUrl == null
                            ? const Icon(Icons.person_rounded, size: 20)
                            : null,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.displayName ?? user.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              '${s.lastBackupLabel}: $lastStr',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          await widget.driveService.signOut();
                          widget.onGoogleUserChanged(null);
                        },
                        child: Text(
                          s.signOut,
                          style: const TextStyle(
                            color: AppColors.sellRed,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    s.autoBackupToggle,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  activeThumbColor: AppColors.binanceGold,
                  value: widget.settings.autoBackupToDrive,
                  onChanged: (v) => widget.onSettingsChanged(
                    widget.settings.copyWith(autoBackupToDrive: v),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.binanceGold,
                          foregroundColor: AppColors.background,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _busyGoogle ? null : _handleGoogleBackup,
                        icon: const Icon(Icons.backup_rounded, size: 17),
                        label: Text(
                          s.backupNow,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textPrimary,
                          side: const BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _busyGoogle ? null : _handleGoogleRestore,
                        icon: const Icon(Icons.restore_rounded, size: 17),
                        label: Text(
                          s.restoreFromDrive,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const Divider(height: 22),
              Text(
                s.localBackupTitle,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.binanceGold,
                        side: BorderSide(
                          color: AppColors.binanceGold.withValues(alpha: 0.6),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _busyGoogle ? null : _handleLocalBackupExport,
                      icon: const Icon(Icons.save_alt_rounded, size: 17),
                      label: Text(
                        s.exportFullBackup,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _busyGoogle ? null : _handleLocalBackupImport,
                      icon: const Icon(Icons.upload_file_rounded, size: 17),
                      label: Text(
                        s.importFullBackup,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Professional Printable PDF Reports Card
        _SectionCard(
          icon: Icons.picture_as_pdf_rounded,
          iconColor: AppColors.sellRed,
          title: s.reportsTitle,
          subtitle: s.reportsSubtitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  for (final tf in [
                    TimeframeFilter.h24,
                    TimeframeFilter.d7,
                    TimeframeFilter.d30,
                    TimeframeFilter.all,
                  ])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setState(() => _reportPeriod = tf),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _reportPeriod == tf
                                  ? AppColors.binanceGold.withValues(alpha: 0.2)
                                  : AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _reportPeriod == tf
                                    ? AppColors.binanceGold
                                    : AppColors.border,
                              ),
                            ),
                            child: Text(
                              _periodLabel(tf, s),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _reportPeriod == tf
                                    ? AppColors.binanceGold
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.binanceGold,
                        foregroundColor: AppColors.background,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed:
                          _busyPdf ? null : () => _generatePdf(share: false),
                      icon: _busyPdf
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.background,
                              ),
                            )
                          : const Icon(Icons.print_rounded, size: 18),
                      label: Text(
                        s.printPdf,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed:
                          _busyPdf ? null : () => _generatePdf(share: true),
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: Text(
                        s.sharePdf,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Market Data Only Sharing Card (Zero Wallet Data)
        _SectionCard(
          icon: Icons.share_location_rounded,
          iconColor: AppColors.buyGreen,
          title: s.marketOnlyTitle,
          subtitle: s.marketOnlySubtitle,
          badge: s.marketOnlyBadge,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.buyGreen,
                        foregroundColor: AppColors.background,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _busyMarket ? null : _exportMarketJson,
                      icon: const Icon(Icons.data_object_rounded, size: 17),
                      label: Text(
                        s.exportMarketJson,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.buyGreen,
                        side: BorderSide(
                          color: AppColors.buyGreen.withValues(alpha: 0.6),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _busyMarket ? null : _exportMarketCsv,
                      icon: const Icon(Icons.table_chart_outlined, size: 17),
                      label: Text(
                        s.exportMarketCsv,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  side: const BorderSide(color: AppColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _busyMarket ? null : _importMarket,
                icon: const Icon(Icons.download_for_offline_outlined, size: 18),
                label: Text(
                  s.importMarketData,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. 24/7 Cloud 1-Minute Archive Card
        _SectionCard(
          icon: Icons.history_toggle_off_rounded,
          iconColor: AppColors.binanceGold,
          title: s.cloudArchiveTitle,
          subtitle: s.cloudArchiveSubtitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _StatBox(
                      label: s.totalRecords,
                      value: widget.totalSnapshots.toString(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatBox(
                      label: s.syncedMonthsLabel,
                      value: archivedMonths.toString(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.binanceGold,
                  side: const BorderSide(color: AppColors.binanceGold),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _busyCloud ? null : _syncCloudArchive,
                icon: _busyCloud
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.binanceGold,
                        ),
                      )
                    : const Icon(Icons.cloud_sync_rounded, size: 18),
                label: Text(
                  s.syncFullArchiveNow,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.child,
    this.badge,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Widget child;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: iconColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (badge != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                badge!,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: iconColor,
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({
    required this.label,
    required this.value,
    required this.onCopy,
  });

  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.binanceGold,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onCopy,
            icon: const Icon(
              Icons.copy_rounded,
              size: 18,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
