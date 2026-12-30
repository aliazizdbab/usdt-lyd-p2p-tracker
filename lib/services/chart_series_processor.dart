import 'dart:math' as math;

class TimedValue {
  const TimedValue({required this.timeSec, required this.value});
  final int timeSec;
  final double value;
}

class OhlcBar {
  const OhlcBar({
    required this.timeSec,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
  });

  final int timeSec;
  final double open;
  final double high;
  final double low;
  final double close;

  Map<String, dynamic> toSingleChartPoint() => {
        't': timeSec,
        'bo': open,
        'bh': high,
        'bl': low,
        'bc': close,
        'so': open,
        'sh': high,
        'sl': low,
        'sc': close,
      };
}

class ProcessedSeries {
  const ProcessedSeries({
    required this.key,
    required this.solidPoints,
    required this.dashedSegments,
    this.livePrice,
  });

  final String key;
  final List<TimedValue> solidPoints;
  final List<List<TimedValue>> dashedSegments;
  final double? livePrice;
}

class ChartSeriesProcessor {
  ChartSeriesProcessor._();

  /// Sorts ascending by `timeSec`, deduplicates identical timestamps (keeping latest),
  /// drops invalid (`<= 0`, NaN, infinite) values, and optionally removes isolated
  /// single-point spikes (> 5% off neighbor midpoint while neighbors agree within 2%).
  static List<TimedValue> cleanSeries(
    List<TimedValue> raw, {
    bool filterOutliers = true,
  }) {
    if (raw.isEmpty) return const [];

    final byTime = <int, double>{};
    for (final pt in raw) {
      if (pt.value.isNaN || pt.value.isInfinite || pt.value <= 0) continue;
      if (pt.timeSec <= 0) continue;
      byTime[pt.timeSec] = pt.value;
    }

    final sortedTimes = byTime.keys.toList()..sort();
    final cleaned = <TimedValue>[
      for (final t in sortedTimes) TimedValue(timeSec: t, value: byTime[t]!),
    ];

    if (!filterOutliers || cleaned.length < 3) return cleaned;

    final out = <TimedValue>[cleaned.first];
    for (var i = 1; i < cleaned.length - 1; i++) {
      final prev = cleaned[i - 1].value;
      final cur = cleaned[i].value;
      final next = cleaned[i + 1].value;
      final mid = (prev + next) / 2.0;
      final neighborsAgree = mid > 0 && ((prev - next).abs() / mid) <= 0.02;
      final isSpike = mid > 0 && ((cur - mid).abs() / mid) > 0.05;
      if (neighborsAgree && isSpike) {
        continue;
      }
      out.add(cleaned[i]);
    }
    out.add(cleaned.last);
    return out;
  }

  /// Aligns multiple series either strictly to their **common overlap window**
  /// (`overlapOnly: true`) or across the **full union window** (`overlapOnly: false`)
  /// extending unknown leading/trailing/internal spans as **dashed segments**.
  static Map<String, ProcessedSeries> processMultiSeries({
    required Map<String, List<TimedValue>> rawByKey,
    required bool overlapOnly,
    required bool percentMode,
    bool filterOutliers = true,
  }) {
    final cleaned = <String, List<TimedValue>>{};
    rawByKey.forEach((k, list) {
      final c = cleanSeries(list, filterOutliers: filterOutliers);
      if (c.isNotEmpty) cleaned[k] = c;
    });
    if (cleaned.isEmpty) return const {};

    var globalMin = cleaned.values.first.first.timeSec;
    var globalMax = cleaned.values.first.last.timeSec;
    var overlapStart = globalMin;
    var overlapEnd = globalMax;

    for (final list in cleaned.values) {
      final s = list.first.timeSec;
      final e = list.last.timeSec;
      if (s < globalMin) globalMin = s;
      if (e > globalMax) globalMax = e;
      if (s > overlapStart) overlapStart = s;
      if (e < overlapEnd) overlapEnd = e;
    }

    // Check whether overlap window actually holds >= 2 points across every series.
    var effectiveOverlap = overlapOnly && overlapStart < overlapEnd;
    if (effectiveOverlap) {
      var anyHasTwo = false;
      for (final list in cleaned.values) {
        final count = list
            .where((p) => p.timeSec >= overlapStart && p.timeSec <= overlapEnd)
            .length;
        if (count >= 2) {
          anyHasTwo = true;
          break;
        }
      }
      if (!anyHasTwo) effectiveOverlap = false;
    }

    final result = <String, ProcessedSeries>{};

    cleaned.forEach((key, list) {
      final liveRaw = list.last.value;
      List<TimedValue> solid;
      final dashed = <List<TimedValue>>[];

      if (effectiveOverlap) {
        solid = list
            .where((p) => p.timeSec >= overlapStart && p.timeSec <= overlapEnd)
            .toList();
        // If a series had readings just before overlapStart but none inside, carry last known flat dashed line.
        if (solid.isEmpty) {
          TimedValue? before;
          for (final p in list) {
            if (p.timeSec <= overlapStart) before = p;
          }
          final carry = before?.value ?? list.first.value;
          dashed.add([
            TimedValue(timeSec: overlapStart, value: carry),
            TimedValue(timeSec: overlapEnd, value: carry),
          ]);
        } else {
          if (solid.first.timeSec > overlapStart) {
            dashed.add([
              TimedValue(timeSec: overlapStart, value: solid.first.value),
              solid.first,
            ]);
          }
          if (solid.last.timeSec < overlapEnd) {
            dashed.add([
              solid.last,
              TimedValue(timeSec: overlapEnd, value: solid.last.value),
            ]);
          }
        }
      } else {
        solid = list;
        // Extend unknown leading span with dashed line.
        if (solid.first.timeSec > globalMin) {
          dashed.add([
            TimedValue(timeSec: globalMin, value: solid.first.value),
            solid.first,
          ]);
        }
        // Extend unknown trailing span with dashed line.
        if (solid.last.timeSec < globalMax) {
          dashed.add([
            solid.last,
            TimedValue(timeSec: globalMax, value: solid.last.value),
          ]);
        }
        // Detect unusually large internal gaps (> 6x median step and >= 12 hours).
        if (solid.length >= 4) {
          final diffs = <int>[];
          for (var i = 1; i < solid.length; i++) {
            final d = solid[i].timeSec - solid[i - 1].timeSec;
            if (d > 0) diffs.add(d);
          }
          if (diffs.isNotEmpty) {
            diffs.sort();
            final median = diffs[diffs.length ~/ 2];
            final gapThresh = math.max(median * 6, 43200);
            for (var i = 1; i < solid.length; i++) {
              final d = solid[i].timeSec - solid[i - 1].timeSec;
              if (d > gapThresh) {
                dashed.add([
                  solid[i - 1],
                  TimedValue(
                    timeSec: solid[i].timeSec,
                    value: solid[i - 1].value,
                  ),
                ]);
              }
            }
          }
        }
      }

      if (percentMode) {
        final baseVal = solid.isNotEmpty
            ? solid.first.value
            : (dashed.isNotEmpty && dashed.first.isNotEmpty
                ? dashed.first.first.value
                : liveRaw);
        if (baseVal > 0) {
          solid = solid
              .map(
                (p) => TimedValue(
                  timeSec: p.timeSec,
                  value: ((p.value - baseVal) / baseVal) * 100.0,
                ),
              )
              .toList();
          for (var i = 0; i < dashed.length; i++) {
            dashed[i] = dashed[i]
                .map(
                  (p) => TimedValue(
                    timeSec: p.timeSec,
                    value: ((p.value - baseVal) / baseVal) * 100.0,
                  ),
                )
                .toList();
          }
        }
      }

      result[key] = ProcessedSeries(
        key: key,
        solidPoints: solid,
        dashedSegments: dashed,
        livePrice: liveRaw,
      );
    });

    return result;
  }

  /// Buckets cleaned time-series ticks into a **strictly uniform contiguous**
  /// OHLC time grid where every consecutive bar is separated by exactly
  /// [bucketSec] seconds (e.g., 60s on 1m, 300s on 5m, 900s on 15m, 3600s on 1H,
  /// 86400s on 1D), or exact calendar weeks/months/years when [calendarUnit] is
  /// `'week'`, `'month'`, or `'year'`.
  ///
  /// - Quiet intervals without new ticks are carried forward as flat doji bars
  ///   (`O = H = L = C = prevClose`) just like TradingView, so a 5m candle
  ///   always represents exactly 5 minutes (never 25m or 2h).
  /// - Active buckets connect `open = prevClose` so single-tick changes draw
  ///   crisp bullish/bearish bodies instead of zero-height dashes.
  static List<OhlcBar> buildOhlcBuckets(
    List<TimedValue> clean,
    int bucketSec, {
    int maxBars = 1500,
    String? calendarUnit,
  }) {
    if (clean.isEmpty || bucketSec <= 0) return const [];

    if (calendarUnit == 'month' || calendarUnit == 'year') {
      return _buildCalendarOhlcBuckets(
        clean,
        isYear: calendarUnit == 'year',
        maxBars: maxBars,
      );
    }

    int alignBucket(int sec) {
      if (calendarUnit == 'week') {
        // Align to Monday 00:00 UTC (1970-01-01 was Thursday -> offset +3 days)
        const weekSec = 604800;
        const thuToMon = 3 * 86400;
        return (((sec + thuToMon) ~/ weekSec) * weekSec) - thuToMon;
      }
      return (sec ~/ bucketSec) * bucketSec;
    }

    final stepSec = calendarUnit == 'week' ? 604800 : bucketSec;
    final buckets = <int, List<double>>{};
    for (final p in clean) {
      final b = alignBucket(p.timeSec);
      buckets.putIfAbsent(b, () => []).add(p.value);
    }
    final sortedBucketTimes = buckets.keys.toList()..sort();
    if (sortedBucketTimes.isEmpty) return const [];

    final firstBucket = sortedBucketTimes.first;
    final lastBucket = sortedBucketTimes.last;
    final minAllowedBucket = lastBucket - ((math.max(1, maxBars) - 1) * stepSec);
    final windowStart =
        firstBucket > minAllowedBucket ? firstBucket : minAllowedBucket;

    // Seed prevClose with the last known price strictly before windowStart.
    double? prevClose;
    for (final bt in sortedBucketTimes) {
      if (bt < windowStart) {
        prevClose = buckets[bt]!.last;
      } else {
        break;
      }
    }

    final bars = <OhlcBar>[];
    for (var t = windowStart; t <= lastBucket; t += stepSec) {
      final vals = buckets[t];
      if (vals != null && vals.isNotEmpty) {
        final open = prevClose ?? vals.first;
        final close = vals.last;
        var high = open;
        var low = open;
        for (final v in vals) {
          if (v > high) high = v;
          if (v < low) low = v;
        }
        bars.add(
          OhlcBar(
            timeSec: t,
            open: open,
            high: high,
            low: low,
            close: close,
          ),
        );
        prevClose = close;
      } else if (prevClose != null) {
        bars.add(
          OhlcBar(
            timeSec: t,
            open: prevClose,
            high: prevClose,
            low: prevClose,
            close: prevClose,
          ),
        );
      }
    }
    return bars;
  }

  static List<OhlcBar> _buildCalendarOhlcBuckets(
    List<TimedValue> clean, {
    required bool isYear,
    required int maxBars,
  }) {
    DateTime bucketStart(int sec) {
      final dt = DateTime.fromMillisecondsSinceEpoch(sec * 1000, isUtc: true);
      return isYear ? DateTime.utc(dt.year, 1, 1) : DateTime.utc(dt.year, dt.month, 1);
    }

    DateTime nextBucket(DateTime cur) => isYear
        ? DateTime.utc(cur.year + 1, 1, 1)
        : (cur.month == 12
            ? DateTime.utc(cur.year + 1, 1, 1)
            : DateTime.utc(cur.year, cur.month + 1, 1));

    final buckets = <int, List<double>>{};
    for (final p in clean) {
      final bSec = bucketStart(p.timeSec).millisecondsSinceEpoch ~/ 1000;
      buckets.putIfAbsent(bSec, () => []).add(p.value);
    }
    final sortedTimes = buckets.keys.toList()..sort();
    if (sortedTimes.isEmpty) return const [];

    var curDt = DateTime.fromMillisecondsSinceEpoch(sortedTimes.first * 1000, isUtc: true);
    final endSec = sortedTimes.last;
    final allBars = <OhlcBar>[];
    double? prevClose;

    while (curDt.millisecondsSinceEpoch ~/ 1000 <= endSec) {
      final t = curDt.millisecondsSinceEpoch ~/ 1000;
      final vals = buckets[t];
      if (vals != null && vals.isNotEmpty) {
        final open = prevClose ?? vals.first;
        final close = vals.last;
        var high = open;
        var low = open;
        for (final v in vals) {
          if (v > high) high = v;
          if (v < low) low = v;
        }
        allBars.add(
          OhlcBar(timeSec: t, open: open, high: high, low: low, close: close),
        );
        prevClose = close;
      } else if (prevClose != null) {
        allBars.add(
          OhlcBar(
            timeSec: t,
            open: prevClose,
            high: prevClose,
            low: prevClose,
            close: prevClose,
          ),
        );
      }
      curDt = nextBucket(curDt);
    }

    if (allBars.length > maxBars) {
      return allBars.sublist(allBars.length - maxBars);
    }
    return allBars;
  }

  /// Exact difference and percentage gap between crosshair cursor value and live price.
  static ({double diff, double pct}) cursorDeltaVsLive(
    double cursorVal,
    double liveVal,
  ) {
    final diff = cursorVal - liveVal;
    final pct = liveVal > 0 ? (diff / liveVal) * 100.0 : 0.0;
    return (diff: diff, pct: pct);
  }
}
