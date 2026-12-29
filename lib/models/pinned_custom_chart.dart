import 'dart:convert';

import 'app_settings.dart';

class PinnedCustomChart {
  const PinnedCustomChart({
    this.id,
    required this.title,
    required this.seriesKeys,
    this.timeframe = TimeframeFilter.d7,
    this.percentMode = false,
    this.overlapOnly = true,
    this.isPinned = true,
    this.sortOrder = 0,
    required this.createdUtc,
  });

  final int? id;
  final String title;
  final List<String> seriesKeys;
  final TimeframeFilter timeframe;
  final bool percentMode;
  final bool overlapOnly;
  final bool isPinned;
  final int sortOrder;
  final DateTime createdUtc;

  String get drawingChartKey =>
      id != null ? 'pinned_chart_$id' : 'pinned_chart_draft';

  PinnedCustomChart copyWith({
    int? id,
    String? title,
    List<String>? seriesKeys,
    TimeframeFilter? timeframe,
    bool? percentMode,
    bool? overlapOnly,
    bool? isPinned,
    int? sortOrder,
    DateTime? createdUtc,
  }) =>
      PinnedCustomChart(
        id: id ?? this.id,
        title: title ?? this.title,
        seriesKeys: seriesKeys ?? this.seriesKeys,
        timeframe: timeframe ?? this.timeframe,
        percentMode: percentMode ?? this.percentMode,
        overlapOnly: overlapOnly ?? this.overlapOnly,
        isPinned: isPinned ?? this.isPinned,
        sortOrder: sortOrder ?? this.sortOrder,
        createdUtc: createdUtc ?? this.createdUtc,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'series_keys_json': jsonEncode(seriesKeys),
        'timeframe': timeframe.name,
        'percent_mode': percentMode ? 1 : 0,
        'overlap_only': overlapOnly ? 1 : 0,
        'is_pinned': isPinned ? 1 : 0,
        'sort_order': sortOrder,
        'created_utc': createdUtc.toIso8601String(),
      };

  Map<String, dynamic> toJson() => {
        'title': title,
        'series_keys': seriesKeys,
        'timeframe': timeframe.name,
        'percent_mode': percentMode,
        'overlap_only': overlapOnly,
        'is_pinned': isPinned,
        'sort_order': sortOrder,
        'created_utc': createdUtc.toIso8601String(),
      };

  factory PinnedCustomChart.fromMap(Map<String, Object?> map) {
    final keys = <String>[];
    final rawKeys = map['series_keys'] ?? map['series_keys_json'];
    if (rawKeys is List) {
      for (final e in rawKeys) {
        final s = e?.toString().trim() ?? '';
        if (s.isNotEmpty) keys.add(s);
      }
    } else if (rawKeys is String && rawKeys.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawKeys);
        if (decoded is List) {
          for (final e in decoded) {
            final s = e?.toString().trim() ?? '';
            if (s.isNotEmpty) keys.add(s);
          }
        }
      } catch (_) {}
    }

    final rawTf = (map['timeframe'] as String?) ?? 'd7';
    final tf = TimeframeFilter.values.firstWhere(
      (e) => e.name == rawTf,
      orElse: () => TimeframeFilter.d7,
    );

    bool parseBool(Object? v, bool fallback) {
      if (v is bool) return v;
      if (v is num) return v != 0;
      return fallback;
    }

    final rawCreated = (map['created_utc'] as String?) ?? '';
    final created =
        DateTime.tryParse(rawCreated)?.toUtc() ?? DateTime.now().toUtc();

    return PinnedCustomChart(
      id: map['id'] as int?,
      title: ((map['title'] as String?) ?? '').trim(),
      seriesKeys: keys,
      timeframe: tf,
      percentMode: parseBool(map['percent_mode'], false),
      overlapOnly: parseBool(map['overlap_only'], true),
      isPinned: parseBool(map['is_pinned'], true),
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      createdUtc: created,
    );
  }
}
