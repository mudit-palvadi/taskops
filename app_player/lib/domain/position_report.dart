class PositionReport {
  const PositionReport({
    required this.accepted,
    required this.zoneId,
    required this.unlockedTaskIds,
    required this.arrivedTaskIds,
    required this.sessionElapsedSeconds,
    this.visitedZoneIds = const [],
  });

  final int accepted;
  final String? zoneId;
  final List<String> unlockedTaskIds;
  final List<String> arrivedTaskIds;
  final int? sessionElapsedSeconds;

  /// Zones newly recorded for this team by this batch. A non-empty list means
  /// the fog snapshot changed even when [zoneId] is unchanged.
  final List<String> visitedZoneIds;

  factory PositionReport.fromJson(Map<String, dynamic> json) {
    return PositionReport(
      accepted: _int(json['accepted']),
      zoneId: json['zone_id'] as String?,
      unlockedTaskIds: _strings(json['unlocked_task_ids']),
      arrivedTaskIds: _strings(json['arrived_task_ids']),
      sessionElapsedSeconds: json['session_elapsed_seconds'] == null
          ? null
          : _int(json['session_elapsed_seconds']),
      visitedZoneIds: _strings(json['visited_zone_ids']),
    );
  }
}

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

List<String> _strings(Object? value) {
  if (value is! List) return const [];
  return value.whereType<String>().toList();
}
