class StaffPasscode {
  const StaffPasscode({
    required this.code,
    required this.expiresAt,
    required this.serverTime,
    required this.intervalSeconds,
    required this.eventId,
    required this.eventName,
  });

  factory StaffPasscode.fromJson(Map<String, dynamic> json) {
    return StaffPasscode(
      code: json['code'] as String? ?? '',
      expiresAt: DateTime.parse(json['expires_at'] as String).toUtc(),
      serverTime: DateTime.parse(json['server_time'] as String).toUtc(),
      intervalSeconds: _int(json['interval_seconds']),
      eventId: json['event_id'] as String? ?? '',
      eventName: json['event_name'] as String? ?? '',
    );
  }

  final String code;
  final DateTime expiresAt;
  final DateTime serverTime;
  final int intervalSeconds;
  final String eventId;
  final String eventName;
}

int _int(Object? value) => switch (value) {
  int v => v,
  num v => v.round(),
  String v => int.tryParse(v) ?? 0,
  _ => 0,
};
