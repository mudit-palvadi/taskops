class FinishClaim {
  const FinishClaim({
    required this.claimId,
    required this.code,
    required this.qrPayload,
    required this.createdAt,
    required this.elapsedSeconds,
  });

  final String claimId;
  final String code;
  final String qrPayload;
  final DateTime? createdAt;
  final int elapsedSeconds;

  factory FinishClaim.fromJson(Map<String, dynamic> json) {
    return FinishClaim(
      claimId: json['claim_id'] as String,
      code: json['code'] as String,
      qrPayload: json['qr_payload'] as String,
      createdAt: _date(json['created_at']),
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
