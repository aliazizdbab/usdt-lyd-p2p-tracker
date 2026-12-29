import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../services/timezone_service.dart';
import '../theme/app_theme.dart';

Future<String?> showTimezonePickerSheet(
  BuildContext context, {
  required AppStrings strings,
  required String currentId,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Directionality(
      textDirection: strings.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: _TimezonePickerBody(
        strings: strings,
        currentId: currentId,
      ),
    ),
  );
}

class _TimezonePickerBody extends StatelessWidget {
  const _TimezonePickerBody({
    required this.strings,
    required this.currentId,
  });

  final AppStrings strings;
  final String currentId;

  @override
  Widget build(BuildContext context) {
    final nowUtc = DateTime.now().toUtc();
    final maxH = MediaQuery.of(context).size.height * 0.78;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.public_rounded,
                    color: AppColors.binanceGold,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      strings.timezoneSetting,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: AppTimezone.presets.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final opt = AppTimezone.presets[i];
                    final selected = opt.id == currentId;
                    final offMin = AppTimezone.offsetMinutesFor(opt.id);
                    final clock = AppTimezone.formatClock(
                      nowUtc,
                      timezoneId: opt.id,
                    );
                    final offLabel = AppTimezone.utcOffsetLabel(offMin);

                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.pop(context, opt.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.binanceGoldSoft
                              : AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? AppColors.binanceGold
                                : AppColors.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              selected
                                  ? Icons.check_circle_rounded
                                  : (opt.id == AppTimezone.autoId
                                      ? Icons.phonelink_setup_rounded
                                      : Icons.schedule_rounded),
                              size: 18,
                              color: selected
                                  ? AppColors.binanceGold
                                  : AppColors.textSecondary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    opt.labelFor(isArabic: strings.isArabic),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: selected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: selected
                                          ? AppColors.binanceGold
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                  if (opt.id == AppTimezone.autoId)
                                    Text(
                                      '${strings.timezoneAutoDesc} ($offLabel)',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Text(
                              clock,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: selected
                                    ? AppColors.binanceGold
                                    : AppColors.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
