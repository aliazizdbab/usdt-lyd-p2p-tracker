import 'dart:convert';

enum DrawingTool {
  none,
  hline,
  trendline,
  ruler,
  fibRet,
  fibExt,
  channel,
  box,
  note,
  eraser,
}

extension DrawingToolX on DrawingTool {
  int get requiredPoints => switch (this) {
        DrawingTool.none => 0,
        DrawingTool.eraser => 0,
        DrawingTool.hline => 1,
        DrawingTool.note => 1,
        DrawingTool.trendline => 2,
        DrawingTool.ruler => 2,
        DrawingTool.fibRet => 2,
        DrawingTool.box => 2,
        DrawingTool.fibExt => 3,
        DrawingTool.channel => 3,
      };

  String get defaultColorHex => switch (this) {
        DrawingTool.hline => '#F0B90B',
        DrawingTool.trendline => '#38BDF8',
        DrawingTool.ruler => '#94A3B8',
        DrawingTool.fibRet => '#F59E0B',
        DrawingTool.fibExt => '#A855F7',
        DrawingTool.channel => '#14B8A6',
        DrawingTool.box => '#3B82F6',
        DrawingTool.note => '#F0B90B',
        DrawingTool.eraser => '#F23645',
        DrawingTool.none => '#F0B90B',
      };
}

class ChartDrawingPoint {
  const ChartDrawingPoint({
    required this.timeSec,
    required this.price,
  });

  final int timeSec;
  final double price;

  Map<String, dynamic> toJson() => {
        't': timeSec,
        'p': price,
      };

  factory ChartDrawingPoint.fromJson(Map<String, dynamic> json) =>
      ChartDrawingPoint(
        timeSec: (json['t'] as num?)?.toInt() ?? 0,
        price: (json['p'] as num?)?.toDouble() ?? 0.0,
      );
}

class ChartDrawing {
  const ChartDrawing({
    this.id,
    required this.chartKey,
    required this.tool,
    required this.points,
    this.colorHex = '#F0B90B',
    this.text = '',
    required this.createdUtc,
  });

  final int? id;
  final String chartKey;
  final DrawingTool tool;
  final List<ChartDrawingPoint> points;
  final String colorHex;
  final String text;
  final DateTime createdUtc;

  ChartDrawing copyWith({
    int? id,
    String? chartKey,
    DrawingTool? tool,
    List<ChartDrawingPoint>? points,
    String? colorHex,
    String? text,
    DateTime? createdUtc,
  }) =>
      ChartDrawing(
        id: id ?? this.id,
        chartKey: chartKey ?? this.chartKey,
        tool: tool ?? this.tool,
        points: points ?? this.points,
        colorHex: colorHex ?? this.colorHex,
        text: text ?? this.text,
        createdUtc: createdUtc ?? this.createdUtc,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'chart_key': chartKey,
        'tool': tool.name,
        'points_json': jsonEncode(points.map((p) => p.toJson()).toList()),
        'color_hex': colorHex,
        'text': text,
        'created_utc': createdUtc.toIso8601String(),
      };

  Map<String, dynamic> toJson() => {
        'chart_key': chartKey,
        'tool': tool.name,
        'points': points.map((p) => p.toJson()).toList(),
        'color_hex': colorHex,
        'text': text,
        'created_utc': createdUtc.toIso8601String(),
      };

  factory ChartDrawing.fromMap(Map<String, Object?> map) {
    final rawTool = (map['tool'] as String?) ?? 'hline';
    final tool = DrawingTool.values.firstWhere(
      (e) => e.name == rawTool,
      orElse: () => DrawingTool.hline,
    );

    final pts = <ChartDrawingPoint>[];
    final rawPts = map['points'];
    final rawPtsJson = map['points_json'];
    if (rawPts is List) {
      for (final item in rawPts) {
        if (item is Map) {
          pts.add(
            ChartDrawingPoint.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    } else if (rawPtsJson is String && rawPtsJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawPtsJson);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              pts.add(
                ChartDrawingPoint.fromJson(Map<String, dynamic>.from(item)),
              );
            }
          }
        }
      } catch (_) {}
    }

    final rawCreated = (map['created_utc'] as String?) ??
        DateTime.now().toUtc().toIso8601String();
    return ChartDrawing(
      id: map['id'] as int?,
      chartKey: (map['chart_key'] as String?) ?? 'p2p_main',
      tool: tool,
      points: pts,
      colorHex: (map['color_hex'] as String?) ?? tool.defaultColorHex,
      text: (map['text'] as String?) ?? '',
      createdUtc:
          DateTime.tryParse(rawCreated)?.toUtc() ?? DateTime.now().toUtc(),
    );
  }
}
