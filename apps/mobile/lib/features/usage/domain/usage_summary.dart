/// One metered thing on the student's plan this month.
class UsageMetric {
  const new({required this.metric, required this.used, this.limit});

  /// `lecture_minutes`, `quiz_generations` or `coach_messages`.
  final String metric;
  final num used;

  /// Null when the plan has no limit for [metric].
  final num? limit;

  /// Share of the limit used, from 0 to 1; null without a limit.
  double? get fraction {
    final cap = limit;
    if (cap == null) {
      return null;
    }
    if (cap <= 0) {
      return 1;
    }
    return (used / cap).clamp(0, 1).toDouble();
  }

  bool get isUsedUp => limit != null && used >= limit!;
}

/// What `GET /usage` reports: the student's plan, this month's usage per
/// metric, and when it resets.
class UsageSummary {
  const new({required this.plan, required this.metrics, this.resetsOn});

  /// Null when the response has no metrics, as in demo mode, so the app
  /// shows nothing instead of made-up numbers.
  static UsageSummary? fromJson(Map<String, Object?> json) {
    final rows = json['metrics'];
    if (rows is! List || rows.isEmpty) {
      return null;
    }
    final metrics = <UsageMetric>[
      for (final row in rows)
        if (row is Map && row['metric'] is String)
          UsageMetric(
            metric: row['metric'] as String,
            used: (row['used'] as num?) ?? 0,
            limit: row['limit'] as num?,
          ),
    ];
    if (metrics.isEmpty) {
      return null;
    }
    return UsageSummary(
      plan: json['plan'] as String? ?? '',
      metrics: metrics,
      resetsOn: DateTime.tryParse(json['resets_on'] as String? ?? ''),
    );
  }

  final String plan;
  final List<UsageMetric> metrics;
  final DateTime? resetsOn;
}
