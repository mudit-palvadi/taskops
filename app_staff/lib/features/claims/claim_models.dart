/// A claim as shown to the volunteer before points are entered.
class ClaimPreview {
  const ClaimPreview({
    required this.claimId,
    required this.state,
    required this.eventId,
    required this.eventPhase,
    required this.teamName,
    required this.teamColor,
    required this.taskId,
    required this.zoneLabel,
    required this.basePoints,
    required this.elapsedSeconds,
    required this.timeMult,
    required this.rushMult,
    required this.projectedBaseTotal,
  });

  factory ClaimPreview.fromJson(Map<String, dynamic> json) {
    final team = _map(json['team']);
    final task = _map(json['task']);
    return ClaimPreview(
      claimId: json['claim_id'] as String? ?? '',
      state: json['state'] as String? ?? 'live',
      eventId: json['event_id'] as String? ?? '',
      eventPhase: json['event_phase'] as String? ?? '',
      teamName: team['name'] as String? ?? 'Team',
      teamColor: team['color'] as String? ?? '#F5A623',
      taskId: task['id'] as String? ?? '',
      zoneLabel: task['zone_label'] as String? ?? '—',
      basePoints: _int(task['base_points']),
      elapsedSeconds: _int(json['elapsed_seconds']),
      timeMult: _double(json['time_mult'], 1),
      rushMult: _double(json['rush_mult'], 1),
      projectedBaseTotal: _int(json['projected_total']),
    );
  }

  final String claimId;
  final String state;
  final String eventId;
  final String eventPhase;
  final String teamName;
  final String teamColor;
  final String taskId;
  final String zoneLabel;
  final int basePoints;
  final int elapsedSeconds;
  final double timeMult;
  final double rushMult;
  final int projectedBaseTotal;

  bool get isLive => state == 'live';

  String get stateLabel => switch (state) {
    'redeemed' => 'Already scored',
    'voided' => 'Claim cancelled',
    _ => 'Ready to score',
  };

  int estimatedTotal(int volunteerPoints) =>
      projectedBaseTotal + (volunteerPoints < 0 ? 0 : volunteerPoints);
}

/// The server's authoritative award after redemption.
class ClaimAward {
  const ClaimAward({
    required this.checkinId,
    required this.teamId,
    required this.taskId,
    required this.elapsedSeconds,
    required this.basePoints,
    required this.timeMult,
    required this.rushMult,
    required this.volunteerPoints,
    required this.total,
    required this.teamTotal,
    required this.energyAwarded,
    required this.energy,
  });

  factory ClaimAward.fromJson(Map<String, dynamic> json) {
    return ClaimAward(
      checkinId: json['checkin_id'] as String? ?? '',
      teamId: json['team_id'] as String? ?? '',
      taskId: json['task_id'] as String? ?? '',
      elapsedSeconds: _int(json['elapsed_seconds']),
      basePoints: _int(json['base_points']),
      timeMult: _double(json['time_mult'], 1),
      rushMult: _double(json['rush_mult'], 1),
      volunteerPoints: _int(json['volunteer_points']),
      total: _int(json['total']),
      teamTotal: _int(json['team_total']),
      energyAwarded: _int(json['energy_awarded']),
      energy: _int(json['energy']),
    );
  }

  final String checkinId;
  final String teamId;
  final String taskId;
  final int elapsedSeconds;
  final int basePoints;
  final double timeMult;
  final double rushMult;
  final int volunteerPoints;
  final int total;
  final int teamTotal;
  final int energyAwarded;
  final int energy;
}

/// A user-facing scoring failure. The repository maps server errors here so
/// the UI never depends on Postgres message text.
class ClaimFailure implements Exception {
  const ClaimFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

Map<String, dynamic> _map(Object? value) {
  if (value is Map) return value.cast<String, dynamic>();
  return const {};
}

int _int(Object? value) => switch (value) {
  int v => v,
  num v => v.round(),
  String v => int.tryParse(v) ?? 0,
  _ => 0,
};

double _double(Object? value, double fallback) => switch (value) {
  num v => v.toDouble(),
  String v => double.tryParse(v) ?? fallback,
  _ => fallback,
};
