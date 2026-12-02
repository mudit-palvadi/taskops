class PositionFix {
  const PositionFix({
    required this.lat,
    required this.lng,
    required this.recordedAt,
    this.accuracyM,
    this.heading,
    this.speed,
  });

  final double lat;
  final double lng;
  final double? accuracyM;
  final double? heading;
  final double? speed;
  final DateTime recordedAt;

  Map<String, dynamic> toJson() {
    return {
      'lat': lat,
      'lng': lng,
      if (accuracyM != null) 'accuracy_m': accuracyM,
      if (heading != null) 'heading': heading,
      if (speed != null) 'speed': speed,
      'at': recordedAt.toUtc().toIso8601String(),
    };
  }
}
