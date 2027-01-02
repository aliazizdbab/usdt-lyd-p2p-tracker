import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/price_series_key.dart';
import '../services/notification_price_parser.dart';
import '../services/timezone_service.dart';
import '../theme/app_theme.dart';
import 'timezone_picker_sheet.dart';

class SettingsSheet extends StatefulWidget {
  const SettingsSheet({
    super.key,
    required this.settings,
    required this.totalCount,
    required this.appVersion,
    required this.onSettingsChanged,
    required this.onCheckUpdates,
    required this.onClearData,
  });

  final AppSettings settings;
  final int totalCount;
  final String appVersion;
  final ValueChanged<AppSettings> onSettingsChanged;
  final Future<void> Function() onCheckUpdates;
  final Future<void> Function() onClearData;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet>
    with WidgetsBindingObserver {
  late AppSettings _draft;
  bool _checkingUpdate = false;
  bool _notifListenerGranted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _draft = widget.settings;
    _refreshNotifPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshNotifPermission();
    }
  }

  Future<void> _refreshNotifPermission() async {
    final granted = await NotificationPriceBridge.isPermissionGranted();
    if (mounted) {
      setState(() => _notifListenerGranted = granted);
    }
  }

  void _update(AppSettings next) {
    setState(() => _draft = next);
    widget.onSettingsChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(isArabic: _draft.isArabic);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 12,
          bottom: 20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(Icons.tune_rounded, color: AppColors.binanceGold),
                  const SizedBox(width: 10),
                  Text(
                    s.settings,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  if (widget.appVersion.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'v${widget.appVersion}',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                s.refreshInterval,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppSettings.availableRefreshSeconds.map((sec) {
                  final selected = _draft.refreshSeconds == sec;
                  final label = sec < 60
                      ? (s.isArabic ? '$sec ث' : '${sec}s')
                      : (s.isArabic ? '${sec ~/ 60} د' : '${sec ~/ 60}m');
                  return ChoiceChip(
                    label: Text(label),
                    selected: selected,
                    selectedColor: AppColors.binanceGold,
                    backgroundColor: AppColors.surfaceElevated,
                    labelStyle: TextStyle(
                      color: selected ? AppColors.background : AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    onSelected: (_) => _update(
                      _draft.copyWith(
                        refreshSeconds: sec,
                        intervalMinutes: (sec / 60).ceil().clamp(1, 60),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 6),
              Text(
                s.intervalNote,
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
              const Divider(height: 26),
              Text(
                s.appThemeLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppThemeId.values.map((tid) {
                  final palette = AppThemePalette.forId(tid);
                  final selected = _draft.themeId == tid.id;
                  return ChoiceChip(
                    avatar: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: palette.previewSwatch,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? AppColors.background
                              : palette.binanceGold,
                          width: 1.5,
                        ),
                      ),
                    ),
                    label: Text(tid.label(isArabic: s.isArabic)),
                    selected: selected,
                    selectedColor: AppColors.binanceGold,
                    backgroundColor: AppColors.surfaceElevated,
                    labelStyle: TextStyle(
                      color: selected
                          ? (AppColors.isLight ? Colors.white : AppColors.background)
                          : AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    onSelected: (_) {
                      AppTheme.apply(tid.id);
                      _update(_draft.copyWith(themeId: tid.id));
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Text(
                s.defaultSourceTitle,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                s.defaultSourceSubtitle,
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ('auto', s.defaultSourceAuto),
                  (PriceSeriesKey.lydollarSource, PriceSeriesKey.sourceLabel(PriceSeriesKey.lydollarSource, isArabic: s.isArabic)),
                  (PriceSeriesKey.dollar2daySource, PriceSeriesKey.sourceLabel(PriceSeriesKey.dollar2daySource, isArabic: s.isArabic)),
                  (PriceSeriesKey.almashhadSource, PriceSeriesKey.sourceLabel(PriceSeriesKey.almashhadSource, isArabic: s.isArabic)),
                  (PriceSeriesKey.notifLiveSource, PriceSeriesKey.sourceLabel(PriceSeriesKey.notifLiveSource, isArabic: s.isArabic)),
                ].map((opt) {
                  final selected = _draft.defaultPriceSource == opt.$1;
                  return ChoiceChip(
                    label: Text(opt.$2),
                    selected: selected,
                    selectedColor: AppColors.binanceGold,
                    backgroundColor: AppColors.surfaceElevated,
                    labelStyle: TextStyle(
                      color: selected
                          ? (AppColors.isLight ? Colors.white : AppColors.background)
                          : AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                    ),
                    onSelected: (_) =>
                        _update(_draft.copyWith(defaultPriceSource: opt.$1)),
                  );
                }).toList(),
              ),
              const Divider(height: 26),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.keepScreenOnLabel,
                  style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
                ),
                subtitle: Text(
                  s.keepScreenOnSubtitle,
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
                value: _draft.keepScreenOn,
                activeThumbColor: AppColors.binanceGold,
                onChanged: (v) => _update(_draft.copyWith(keepScreenOn: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.showWalletAvgBuySetting,
                  style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
                ),
                subtitle: Text(
                  s.showWalletAvgBuySubtitle,
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
                value: _draft.showWalletAvgBuyLine,
                activeThumbColor: AppColors.buyGreen,
                onChanged: (v) =>
                    _update(_draft.copyWith(showWalletAvgBuyLine: v)),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.public_rounded,
                  color: AppColors.binanceGold,
                  size: 20,
                ),
                title: Text(
                  s.timezoneSetting,
                  style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
                ),
                subtitle: Text(
                  AppTimezone.labelFor(_draft.timezoneId, isArabic: s.isArabic),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.binanceGold,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textMuted,
                ),
                onTap: () async {
                  final picked = await showTimezonePickerSheet(
                    context,
                    strings: s,
                    currentId: _draft.timezoneId,
                  );
                  if (picked != null && picked != _draft.timezoneId) {
                    AppTimezone.setActive(picked);
                    _update(_draft.copyWith(timezoneId: picked));
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _notifListenerGranted
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_outlined,
                  color: _notifListenerGranted
                      ? AppColors.buyGreen
                      : AppColors.binanceGold,
                  size: 20,
                ),
                title: Text(
                  s.notifCaptureTitle,
                  style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
                ),
                subtitle: Text(
                  '${_notifListenerGranted ? s.notifPermGranted : s.notifPermNeeded}\n${s.notifCaptureSubtitle}',
                  style: TextStyle(
                    fontSize: 11,
                    color: _notifListenerGranted
                        ? AppColors.buyGreen
                        : AppColors.textMuted,
                  ),
                ),
                trailing: TextButton(
                  onPressed: () async {
                    await NotificationPriceBridge.openPermissionSettings();
                  },
                  child: Text(
                    s.openNotifSettingsBtn,
                    style: TextStyle(
                      color: AppColors.binanceGold,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
                onTap: () async {
                  await NotificationPriceBridge.openPermissionSettings();
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.filterOutliers,
                  style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
                ),
                value: _draft.filterOutliers,
                activeThumbColor: AppColors.binanceGold,
                onChanged: (v) => _update(_draft.copyWith(filterOutliers: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.autoCheckOnStartup,
                  style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
                ),
                subtitle: Text(
                  '${s.githubRepoLabel}: ${_draft.githubRepo}',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
                value: _draft.autoCheckUpdates,
                activeThumbColor: AppColors.binanceGold,
                onChanged: (v) => _update(_draft.copyWith(autoCheckUpdates: v)),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.language,
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'ar', label: Text('العربية')),
                      ButtonSegment(value: 'en', label: Text('English')),
                    ],
                    selected: {_draft.languageCode},
                    onSelectionChanged: (vals) =>
                        _update(_draft.copyWith(languageCode: vals.first)),
                  ),
                ],
              ),
              const Divider(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _checkingUpdate
                      ? null
                      : () async {
                          setState(() => _checkingUpdate = true);
                          try {
                            await widget.onCheckUpdates();
                          } finally {
                            if (mounted) setState(() => _checkingUpdate = false);
                          }
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.surfaceElevated,
                    foregroundColor: AppColors.binanceGold,
                    side: BorderSide(color: AppColors.binanceGold),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: _checkingUpdate
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.binanceGold,
                          ),
                        )
                      : const Icon(Icons.system_update_rounded),
                  label: Text(
                    _checkingUpdate ? s.checkingUpdates : s.checkUpdateNow,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: widget.totalCount == 0
                      ? null
                      : () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              backgroundColor: AppColors.surfaceElevated,
                              title: Text(s.clearConfirmTitle),
                              content: Text(s.clearConfirmBody),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: Text(s.cancel),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.sellRed,
                                  ),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: Text(s.delete),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await widget.onClearData();
                          }
                        },
                  icon: Icon(Icons.delete_outline_rounded, color: AppColors.sellRed),
                  label: Text(
                    '${s.clearData} (${widget.totalCount})',
                    style: TextStyle(color: AppColors.sellRed),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
