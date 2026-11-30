class AdjustmentRecommendation {
  final String? id;
  final String title;
  final String details;
  final String? category;
  final int? priorityOrder;

  /// From get_setup_advice (shared with the website's Setup Log): the tip's
  /// rank, H/M/L priority, the part of the car it is about, and the stage and
  /// symptom it answers.
  final int? rank;
  final String? priority;
  final String? area;
  final String? areaLabel;
  final String? stage;
  final String? symptom;

  /// The car details the tip was asked for, in get_setup_advice's words.
  final Map<String, String>? car;

  AdjustmentRecommendation({
    this.id,
    required this.title,
    required this.details,
    this.category,
    this.priorityOrder,
    this.rank,
    this.priority,
    this.area,
    this.areaLabel,
    this.stage,
    this.symptom,
    this.car,
  });

  /// One `advice` entry for the Setup Log (format agreed with Alan).
  Map<String, dynamic> toSetupLogAdvice(DateTime askedAt) => {
        'askedAt': askedAt.toUtc().toIso8601String(),
        'stage': stage,
        'symptom': symptom,
        'car': car,
        'tip': {
          'rank': rank,
          'adjustment': title,
          'reason': details,
          'setupLevel': category,
          'priority': priority,
          'area': area,
        },
      };

  factory AdjustmentRecommendation.fromJson(Map<String, dynamic> json) {
    return AdjustmentRecommendation(
      id: json['id'] as String?,
      title: json['title'] as String? ?? '',
      details: json['details'] as String? ?? '',
      category: json['category'] as String?,
      priorityOrder: json['priority_order'] as int?,
    );
  }
}
