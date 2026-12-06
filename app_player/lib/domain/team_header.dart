class SabotageView {
  const SabotageView({
    required this.id,
    required this.kind,
    required this.state,
    this.endsAt,
  });

  final String id;
  final String kind;
  final String state;
  final DateTime? endsAt;

  factory SabotageView.fromJson(Map<String, dynamic> json) {
    return SabotageView(
      id: json['id'] as String,
      kind: json['kind'] as String? ?? 'zone_lockout',
      state: json['state'] as String? ?? 'active',
      endsAt: _date(json['ends_at']),
    );
  }
}

class ShieldUsedView {
  const ShieldUsedView({required this.sabotageId, this.usedAt});

  final String sabotageId;
  final DateTime? usedAt;

  factory ShieldUsedView.fromJson(Map<String, dynamic> json) {
    return ShieldUsedView(
      sabotageId: json['sabotage_id'] as String,
      usedAt: _date(json['used_at']),
    );
  }
}

class TeamHeader {
  const TeamHeader({
    required this.id,
    required this.name,
    required this.color,
    required this.points,
    required this.energy,
    required this.isImposter,
    this.shieldUntil,
    this.shieldUsed,
    this.sabotage,
  });

  final String id;
  final String name;
  final String color;
  final int points;
  final int energy;
  final bool isImposter;
  final DateTime? shieldUntil;

  /// Set while a meltdown is active that a Sabotage Shield absorbed.
  final ShieldUsedView? shieldUsed;

  /// The team's current or last sabotage; `null` means the power is unused.
  final SabotageView? sabotage;

  factory TeamHeader.fromJson(Map<String, dynamic> json) {
    final sabotage = json['sabotage'];
    final shieldUsed = json['shield_used'];
    return TeamHeader(
      id: json['team_id'] as String,
      name: json['name'] as String,
      color: json['color'] as String,
      points: (json['points'] as num).toInt(),
      energy: (json['energy'] as num).toInt(),
      isImposter: json['is_imposter'] as bool? ?? false,
      shieldUntil: _date(json['shield_until']),
      shieldUsed: shieldUsed is Map
          ? ShieldUsedView.fromJson(shieldUsed.cast<String, dynamic>())
          : null,
      sabotage: sabotage is Map
          ? SabotageView.fromJson(sabotage.cast<String, dynamic>())
          : null,
    );
  }
}

DateTime? _date(Object? value) {
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}
