enum PlanType { dcaBuy, takeProfitLadder, capitalRisk, scenarioSim, arbitrage }

enum PlanSourceMode { autoWallet, manualExternal }

enum DcaWeightMode { equal, pyramid }

class SavedPlan {
  const SavedPlan({
    this.id,
    required this.title,
    required this.planType,
    required this.sourceMode,
    required this.configJson,
    this.summaryText = '',
    required this.createdUtc,
    required this.updatedUtc,
  });

  final int? id;
  final String title;
  final PlanType planType;
  final PlanSourceMode sourceMode;
  final String configJson;
  final String summaryText;
  final DateTime createdUtc;
  final DateTime updatedUtc;

  SavedPlan copyWith({
    int? id,
    String? title,
    PlanType? planType,
    PlanSourceMode? sourceMode,
    String? configJson,
    String? summaryText,
    DateTime? createdUtc,
    DateTime? updatedUtc,
  }) =>
      SavedPlan(
        id: id ?? this.id,
        title: title ?? this.title,
        planType: planType ?? this.planType,
        sourceMode: sourceMode ?? this.sourceMode,
        configJson: configJson ?? this.configJson,
        summaryText: summaryText ?? this.summaryText,
        createdUtc: createdUtc ?? this.createdUtc,
        updatedUtc: updatedUtc ?? this.updatedUtc,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'plan_type': planType.name,
        'source_mode': sourceMode.name,
        'config_json': configJson,
        'summary_text': summaryText,
        'created_utc': createdUtc.toIso8601String(),
        'updated_utc': updatedUtc.toIso8601String(),
      };

  Map<String, dynamic> toJson() => {
        'title': title,
        'plan_type': planType.name,
        'source_mode': sourceMode.name,
        'config_json': configJson,
        'summary_text': summaryText,
        'created_utc': createdUtc.toIso8601String(),
        'updated_utc': updatedUtc.toIso8601String(),
      };

  factory SavedPlan.fromMap(Map<String, Object?> map) {
    final rawType = (map['plan_type'] as String?) ?? 'dcaBuy';
    final rawSource = (map['source_mode'] as String?) ?? 'autoWallet';
    final rawCreated = (map['created_utc'] as String?) ??
        DateTime.now().toUtc().toIso8601String();
    final rawUpdated = (map['updated_utc'] as String?) ?? rawCreated;

    return SavedPlan(
      id: map['id'] as int?,
      title: (map['title'] as String?) ?? '',
      planType: PlanType.values.firstWhere(
        (e) => e.name == rawType,
        orElse: () => PlanType.dcaBuy,
      ),
      sourceMode: PlanSourceMode.values.firstWhere(
        (e) => e.name == rawSource,
        orElse: () => PlanSourceMode.autoWallet,
      ),
      configJson: (map['config_json'] as String?) ?? '{}',
      summaryText: (map['summary_text'] as String?) ?? '',
      createdUtc:
          DateTime.tryParse(rawCreated)?.toUtc() ?? DateTime.now().toUtc(),
      updatedUtc:
          DateTime.tryParse(rawUpdated)?.toUtc() ?? DateTime.now().toUtc(),
    );
  }
}
