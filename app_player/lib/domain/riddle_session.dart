class RiddleSession {
  const RiddleSession({
    required this.sessionId,
    required this.taskId,
    required this.state,
    required this.enteredAt,
    required this.elapsedSeconds,
  });

  final String sessionId;
  final String taskId;
  final String state;
  final DateTime? enteredAt;
  final int elapsedSeconds;

  factory RiddleSession.fromJson(Map<String, dynamic> json) {
    return RiddleSession(
      sessionId: json['session_id'] as String,
      taskId: json['task_id'] as String,
      state: json['state'] as String? ?? 'active',
      enteredAt: _date(json['entered_at']),
      elapsedSeconds: _int(json['elapsed_seconds']),
    );
  }
}

DateTime? _date(Object? value) {
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}
