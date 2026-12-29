class TimezoneOption {
  const TimezoneOption({
    required this.id,
    required this.labelAr,
    required this.labelEn,
    this.fixedOffsetMinutes,
  });

  final String id;
  final String labelAr;
  final String labelEn;

  /// `null` means automatic detection from device system clock.
  final int? fixedOffsetMinutes;

  String labelFor({required bool isArabic}) => isArabic ? labelAr : labelEn;
}

class AppTimezone {
  AppTimezone._();

  static const String autoId = 'auto';

  static const List<TimezoneOption> presets = [
    TimezoneOption(
      id: 'auto',
      labelAr: 'تلقائي (ساعة الهاتف)',
      labelEn: 'Auto (Device Clock)',
    ),
    TimezoneOption(
      id: 'Africa/Tripoli',
      labelAr: 'ليبيا — طرابلس (UTC+2)',
      labelEn: 'Libya — Tripoli (UTC+2)',
      fixedOffsetMinutes: 120,
    ),
    TimezoneOption(
      id: 'Africa/Cairo',
      labelAr: 'مصر — القاهرة (UTC+2)',
      labelEn: 'Egypt — Cairo (UTC+2)',
      fixedOffsetMinutes: 120,
    ),
    TimezoneOption(
      id: 'Africa/Tunis',
      labelAr: 'تونس / الجزائر / المغرب (UTC+1)',
      labelEn: 'Tunis / Algiers / Rabat (UTC+1)',
      fixedOffsetMinutes: 60,
    ),
    TimezoneOption(
      id: 'Asia/Riyadh',
      labelAr: 'السعودية / قطر / الكويت (UTC+3)',
      labelEn: 'Saudi / Qatar / Kuwait (UTC+3)',
      fixedOffsetMinutes: 180,
    ),
    TimezoneOption(
      id: 'Europe/Istanbul',
      labelAr: 'تركيا — إسطنبول (UTC+3)',
      labelEn: 'Turkey — Istanbul (UTC+3)',
      fixedOffsetMinutes: 180,
    ),
    TimezoneOption(
      id: 'Asia/Dubai',
      labelAr: 'الإمارات — دبي (UTC+4)',
      labelEn: 'UAE — Dubai (UTC+4)',
      fixedOffsetMinutes: 240,
    ),
    TimezoneOption(
      id: 'Europe/London',
      labelAr: 'لندن / غرينتش (UTC+0)',
      labelEn: 'London / GMT (UTC+0)',
      fixedOffsetMinutes: 0,
    ),
    TimezoneOption(
      id: 'Europe/Berlin',
      labelAr: 'أوروبا الوسطى (UTC+1)',
      labelEn: 'Central Europe (UTC+1)',
      fixedOffsetMinutes: 60,
    ),
    TimezoneOption(
      id: 'Europe/Athens',
      labelAr: 'أوروبا الشرقية (UTC+2)',
      labelEn: 'Eastern Europe (UTC+2)',
      fixedOffsetMinutes: 120,
    ),
    TimezoneOption(
      id: 'America/New_York',
      labelAr: 'أمريكا — نيويورك (UTC-5)',
      labelEn: 'USA — New York (UTC-5)',
      fixedOffsetMinutes: -300,
    ),
    TimezoneOption(
      id: 'America/Los_Angeles',
      labelAr: 'أمريكا — لوس أنجلوس (UTC-8)',
      labelEn: 'USA — Los Angeles (UTC-8)',
      fixedOffsetMinutes: -480,
    ),
    TimezoneOption(
      id: 'Asia/Tokyo',
      labelAr: 'اليابان — طوكيو (UTC+9)',
      labelEn: 'Japan — Tokyo (UTC+9)',
      fixedOffsetMinutes: 540,
    ),
  ];

  static String activeId = autoId;

  static void setActive(String id) {
    activeId = id.trim().isEmpty ? autoId : id.trim();
  }

  static int offsetMinutesFor(String id) {
    final clean = id.trim();
    if (clean.isEmpty || clean == autoId) {
      return DateTime.now().timeZoneOffset.inMinutes;
    }
    for (final opt in presets) {
      if (opt.id == clean && opt.fixedOffsetMinutes != null) {
        return opt.fixedOffsetMinutes!;
      }
    }
    // Support custom "UTC+H" / "UTC-H" / "UTC+H:MM" format.
    final m = RegExp(r'^UTC([+-])(\d{1,2})(?::(\d{2}))?$', caseSensitive: false)
        .firstMatch(clean);
    if (m != null) {
      final sign = m.group(1) == '-' ? -1 : 1;
      final hours = int.tryParse(m.group(2) ?? '0') ?? 0;
      final mins = int.tryParse(m.group(3) ?? '0') ?? 0;
      return sign * (hours * 60 + mins);
    }
    return DateTime.now().timeZoneOffset.inMinutes;
  }

  static int get activeOffsetMinutes => offsetMinutesFor(activeId);

  static int get activeOffsetSeconds => activeOffsetMinutes * 60;

  static Duration get activeOffset => Duration(minutes: activeOffsetMinutes);

  static DateTime toLocal(DateTime utc, {String? timezoneId}) {
    final offsetMin =
        timezoneId != null ? offsetMinutesFor(timezoneId) : activeOffsetMinutes;
    return utc.toUtc().add(Duration(minutes: offsetMin));
  }

  static DateTime fromLocalToUtc(DateTime localWallClock, {String? timezoneId}) {
    final offsetMin =
        timezoneId != null ? offsetMinutesFor(timezoneId) : activeOffsetMinutes;
    return DateTime.utc(
      localWallClock.year,
      localWallClock.month,
      localWallClock.day,
      localWallClock.hour,
      localWallClock.minute,
      localWallClock.second,
    ).subtract(Duration(minutes: offsetMin));
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String formatFull(DateTime utc, {String? timezoneId}) {
    final l = toLocal(utc, timezoneId: timezoneId);
    return '${l.year}-${_two(l.month)}-${_two(l.day)} ${_two(l.hour)}:${_two(l.minute)}:${_two(l.second)}';
  }

  static String formatShort(DateTime utc, {String? timezoneId}) {
    final l = toLocal(utc, timezoneId: timezoneId);
    return '${_two(l.month)}-${_two(l.day)} ${_two(l.hour)}:${_two(l.minute)}';
  }

  static String formatDateTimeMin(DateTime utc, {String? timezoneId}) {
    final l = toLocal(utc, timezoneId: timezoneId);
    return '${l.year}-${_two(l.month)}-${_two(l.day)} ${_two(l.hour)}:${_two(l.minute)}';
  }

  static String formatClock(DateTime utc, {String? timezoneId}) {
    final l = toLocal(utc, timezoneId: timezoneId);
    return '${_two(l.hour)}:${_two(l.minute)}:${_two(l.second)}';
  }

  static String formatDayTime(DateTime utc, {String? timezoneId}) {
    final l = toLocal(utc, timezoneId: timezoneId);
    return '${_two(l.day)}/${_two(l.month)} ${_two(l.hour)}:${_two(l.minute)}';
  }

  static String utcOffsetLabel([int? offsetMin]) {
    final mins = offsetMin ?? activeOffsetMinutes;
    final sign = mins >= 0 ? '+' : '-';
    final abs = mins.abs();
    final h = abs ~/ 60;
    final m = abs % 60;
    if (m == 0) return 'UTC$sign$h';
    return 'UTC$sign$h:${_two(m)}';
  }

  static String labelFor(String id, {required bool isArabic}) {
    for (final opt in presets) {
      if (opt.id == id) {
        if (opt.id == autoId) {
          final off = utcOffsetLabel(offsetMinutesFor(autoId));
          return isArabic ? '${opt.labelAr} • $off' : '${opt.labelEn} • $off';
        }
        return opt.labelFor(isArabic: isArabic);
      }
    }
    return id;
  }
}
