class TeamHeader {
  const TeamHeader({
    required this.id,
    required this.name,
    required this.color,
    required this.points,
    required this.energy,
    required this.isImposter,
    this.shieldUntil,
  });

  final String id;
  final String name;
  final String color;
  final int points;
  final int energy;
  final bool isImposter;
  final DateTime? shieldUntil;

  factory TeamHeader.fromJson(Map<String, dynamic> json) {
    return TeamHeader(
      id: json['team_id'] as String,
      name: json['name'] as String,
      color: json['color'] as String,
      points: (json['points'] as num).toInt(),
      energy: (json['energy'] as num).toInt(),
      isImposter: json['is_imposter'] as bool? ?? false,
      shieldUntil: _date(json['shield_until']),
    );
  }
}

DateTime? _date(Object? value) {
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}
