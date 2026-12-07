/// Shared admin console payload models.
///
/// The console screens all speak these small value types. Each repository
/// parses the JSON returned by its RPC or Edge Function once so the widgets
/// never depend on raw maps.
library;

class AdminConsoleFailure implements Exception {
  const AdminConsoleFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

String _string(dynamic value) => value?.toString() ?? '';

int _integer(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? 0;
}

bool _boolean(dynamic value) => value == true || value == 'true';

DateTime? _dateTime(dynamic value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value);
}

List<String> _stringList(dynamic value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item != null && item.toString().isNotEmpty) item.toString(),
  ];
}

Map<String, dynamic> _map(dynamic value) {
  if (value is Map) return value.cast<String, dynamic>();
  return const {};
}

class AdminEventSummary {
  const AdminEventSummary({
    required this.id,
    required this.name,
    required this.phase,
  });

  factory AdminEventSummary.fromJson(Map<String, dynamic> json) {
    return AdminEventSummary(
      id: _string(json['id']),
      name: _string(json['name']).isEmpty ? 'Event' : _string(json['name']),
      phase: _string(json['phase']).isEmpty ? 'lobby' : _string(json['phase']),
    );
  }

  final String id;
  final String name;
  final String phase;
}

class AdminTeamSummary {
  const AdminTeamSummary({
    required this.id,
    required this.name,
    required this.loginName,
    required this.color,
    required this.points,
    required this.energy,
    required this.isImposter,
  });

  factory AdminTeamSummary.fromJson(Map<String, dynamic> json) {
    return AdminTeamSummary(
      id: _string(json['id']),
      name: _string(json['name']),
      loginName: _string(json['login_name']),
      color: _string(json['color']).isEmpty
          ? '#3FA9F5'
          : _string(json['color']),
      points: _integer(json['points']),
      energy: _integer(json['energy']),
      isImposter: _boolean(json['is_imposter']),
    );
  }

  final String id;
  final String name;
  final String loginName;
  final String color;
  final int points;
  final int energy;
  final bool isImposter;
}

class AdminStation {
  const AdminStation({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    this.taskId,
    this.riddleMd,
    this.zoneLabel,
    this.volunteerCount = 0,
  });

  factory AdminStation.fromJson(Map<String, dynamic> json) {
    return AdminStation(
      id: _string(json['id']),
      name: _string(json['name']),
      lat: _double(json['lat']),
      lng: _double(json['lng']),
      taskId: _nullableString(json['task_id']),
      riddleMd: _nullableString(json['riddle_md']),
      zoneLabel: _nullableString(json['zone_label']),
      volunteerCount: _integer(json['volunteer_count']),
    );
  }

  final String id;
  final String name;
  final double lat;
  final double lng;
  final String? taskId;
  final String? riddleMd;
  final String? zoneLabel;
  final int volunteerCount;

  String get taskSummary {
    if (riddleMd == null || riddleMd!.trim().isEmpty) return 'No task linked';
    final flat = riddleMd!.replaceAll(RegExp(r'\s+'), ' ').trim();
    return flat.length > 60 ? '${flat.substring(0, 60)}…' : flat;
  }
}

class AdminStaffRow {
  const AdminStaffRow({
    required this.id,
    required this.authUid,
    required this.email,
    required this.displayName,
    required this.role,
    required this.active,
    this.stationId,
    this.stationName,
    this.createdAt,
  });

  factory AdminStaffRow.fromJson(Map<String, dynamic> json) {
    return AdminStaffRow(
      id: _string(json['id']),
      authUid: _string(json['auth_uid']),
      email: _string(json['email']),
      displayName: _string(json['display_name']),
      role: _string(json['role']).isEmpty ? 'volunteer' : _string(json['role']),
      active: _boolean(json['active']),
      stationId: _nullableString(json['station_id']),
      stationName: _nullableString(json['station_name']),
      createdAt: _dateTime(json['created_at']),
    );
  }

  final String id;
  final String authUid;
  final String email;
  final String displayName;
  final String role;
  final bool active;
  final String? stationId;
  final String? stationName;
  final DateTime? createdAt;

  bool get isAdmin => role == 'admin';
}

class AdminZone {
  const AdminZone({
    required this.id,
    required this.label,
    required this.q,
    required this.r,
    this.blackoutUntil,
  });

  factory AdminZone.fromJson(Map<String, dynamic> json) {
    return AdminZone(
      id: _string(json['id']),
      label: _string(json['label']),
      q: _integer(json['q']),
      r: _integer(json['r']),
      blackoutUntil: _dateTime(json['blackout_until']),
    );
  }

  final String id;
  final String label;
  final int q;
  final int r;
  final DateTime? blackoutUntil;

  bool get blackedOut {
    final until = blackoutUntil;
    return until != null && until.toUtc().isAfter(DateTime.now().toUtc());
  }
}

class AdminSabotageRow {
  const AdminSabotageRow({
    required this.id,
    required this.teamId,
    required this.teamName,
    required this.kind,
    required this.state,
    required this.targetZoneIds,
    this.startedAt,
    this.endsAt,
    this.resolvedAt,
    this.meltdownId,
    this.meltdownState,
  });

  factory AdminSabotageRow.fromJson(Map<String, dynamic> json) {
    return AdminSabotageRow(
      id: _string(json['id']),
      teamId: _string(json['imposter_team_id']),
      teamName: _string(json['team_name']),
      kind: _string(json['kind']),
      state: _string(json['state']),
      targetZoneIds: _stringList(json['target_zone_ids']),
      startedAt: _dateTime(json['started_at']),
      endsAt: _dateTime(json['ends_at']),
      resolvedAt: _dateTime(json['resolved_at']),
      meltdownId: _nullableString(json['meltdown_id']),
      meltdownState: _nullableString(json['meltdown_state']),
    );
  }

  final String id;
  final String teamId;
  final String teamName;
  final String kind;
  final String state;
  final List<String> targetZoneIds;
  final DateTime? startedAt;
  final DateTime? endsAt;
  final DateTime? resolvedAt;
  final String? meltdownId;
  final String? meltdownState;

  bool get active => state == 'active';
}

class AdminStanding {
  const AdminStanding({
    required this.rank,
    required this.teamId,
    required this.name,
    required this.color,
    required this.points,
    required this.energy,
    required this.isImposter,
  });

  factory AdminStanding.fromJson(Map<String, dynamic> json) {
    return AdminStanding(
      rank: _integer(json['rank']),
      teamId: _string(json['team_id']),
      name: _string(json['name']),
      color: _string(json['color']).isEmpty
          ? '#3FA9F5'
          : _string(json['color']),
      points: _integer(json['points']),
      energy: _integer(json['energy']),
      isImposter: _boolean(json['is_imposter']),
    );
  }

  final int rank;
  final String teamId;
  final String name;
  final String color;
  final int points;
  final int energy;
  final bool isImposter;
}

class AdminAuditEntry {
  const AdminAuditEntry({
    required this.id,
    required this.actorUid,
    required this.action,
    required this.payload,
    this.actorName,
    this.actorRole,
    this.createdAt,
  });

  factory AdminAuditEntry.fromJson(Map<String, dynamic> json) {
    return AdminAuditEntry(
      id: _integer(json['id']),
      actorUid: _nullableString(json['actor_uid']),
      actorName: _nullableString(json['actor_name']),
      actorRole: _nullableString(json['actor_role']),
      action: _string(json['action']),
      payload: _map(json['payload']),
      createdAt: _dateTime(json['created_at']),
    );
  }

  final int id;
  final String? actorUid;
  final String? actorName;
  final String? actorRole;
  final String action;
  final Map<String, dynamic> payload;
  final DateTime? createdAt;

  String get actorLabel {
    if (actorName != null && actorName!.isNotEmpty) return actorName!;
    if (actorUid != null && actorUid!.isNotEmpty) return actorUid!;
    return 'system';
  }

  String get payloadSummary {
    if (payload.isEmpty) return 'No payload';
    return payload.entries
        .map((entry) => '${entry.key}: ${entry.value}')
        .join(' · ');
  }
}

class AdminCheckin {
  const AdminCheckin({
    required this.id,
    required this.teamId,
    required this.teamName,
    required this.taskId,
    required this.stationName,
    required this.elapsedSeconds,
    required this.quality,
    required this.volunteerPoints,
    required this.total,
    required this.energyAwarded,
    required this.voided,
    this.riddleMd,
    this.createdAt,
  });

  factory AdminCheckin.fromJson(Map<String, dynamic> json) {
    return AdminCheckin(
      id: _string(json['id']),
      teamId: _string(json['team_id']),
      teamName: _string(json['team_name']),
      taskId: _string(json['task_id']),
      riddleMd: _nullableString(json['riddle_md']),
      stationName: _string(json['station_name']),
      elapsedSeconds: _integer(json['elapsed_seconds']),
      quality: _integer(json['quality']),
      volunteerPoints: _integer(json['volunteer_points']),
      total: _integer(json['total']),
      energyAwarded: _integer(json['energy_awarded']),
      createdAt: _dateTime(json['created_at']),
      voided: _boolean(json['voided']),
    );
  }

  final String id;
  final String teamId;
  final String teamName;
  final String taskId;
  final String? riddleMd;
  final String stationName;
  final int elapsedSeconds;
  final int quality;
  final int volunteerPoints;
  final int total;
  final int energyAwarded;
  final DateTime? createdAt;
  final bool voided;

  String get taskSummary {
    final riddle = riddleMd?.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (riddle == null || riddle.isEmpty) return taskId;
    return riddle.length > 70 ? '${riddle.substring(0, 70)}…' : riddle;
  }
}

class AdminCorrectionResult {
  const AdminCorrectionResult({
    required this.delta,
    required this.teamTotal,
    this.energyDelta = 0,
    this.energy,
    this.changed = true,
  });

  factory AdminCorrectionResult.fromJson(Map<String, dynamic> json) {
    return AdminCorrectionResult(
      delta: _integer(json['delta']),
      teamTotal: _integer(json['team_total']),
      energyDelta: _integer(json['energy_delta']),
      energy: json['energy'] == null ? null : _integer(json['energy']),
      changed: _boolean(json['changed']),
    );
  }

  final int delta;
  final int teamTotal;
  final int energyDelta;
  final int? energy;
  final bool changed;
}

class AdminEnergyCorrectionResult {
  const AdminEnergyCorrectionResult({
    required this.delta,
    required this.teamEnergy,
  });

  factory AdminEnergyCorrectionResult.fromJson(Map<String, dynamic> json) {
    return AdminEnergyCorrectionResult(
      delta: _integer(json['delta']),
      teamEnergy: _integer(json['team_energy']),
    );
  }

  final int delta;
  final int teamEnergy;
}

class AdminPosition {
  const AdminPosition({
    required this.teamId,
    required this.name,
    required this.color,
    required this.isImposter,
    required this.lat,
    required this.lng,
    this.accuracyM,
    this.headingDeg,
    this.speedMps,
    this.updatedAt,
  });

  factory AdminPosition.fromJson(Map<String, dynamic> json) {
    return AdminPosition(
      teamId: _string(json['team_id']),
      name: _string(json['name']),
      color: _string(json['color']).isEmpty
          ? '#3FA9F5'
          : _string(json['color']),
      isImposter: _boolean(json['is_imposter']),
      lat: _double(json['lat']),
      lng: _double(json['lng']),
      accuracyM: _nullableDouble(json['accuracy_m']),
      headingDeg: _nullableDouble(json['heading_deg']),
      speedMps: _nullableDouble(json['speed_mps']),
      updatedAt: _dateTime(json['updated_at']),
    );
  }

  final String teamId;
  final String name;
  final String color;
  final bool isImposter;
  final double lat;
  final double lng;
  final double? accuracyM;
  final double? headingDeg;
  final double? speedMps;
  final DateTime? updatedAt;
}

class AdminMapPoint {
  const AdminMapPoint({required this.lat, required this.lng});

  final double lat;
  final double lng;
}

class AdminMapLootbox {
  const AdminMapLootbox({
    required this.id,
    required this.zoneId,
    required this.zoneLabel,
    required this.tier,
    required this.status,
    required this.gateRequired,
    required this.lat,
    required this.lng,
    this.claimedBy,
    this.claimedAt,
  });

  factory AdminMapLootbox.fromJson(Map<String, dynamic> json) {
    return AdminMapLootbox(
      id: _string(json['id']),
      zoneId: _string(json['zone_id']),
      zoneLabel: _string(json['zone_label']),
      tier: _string(json['tier']).isEmpty ? 'common' : _string(json['tier']),
      status: _string(json['status']).isEmpty
          ? 'available'
          : _string(json['status']),
      gateRequired: _boolean(json['gate_required']),
      lat: _double(json['lat']),
      lng: _double(json['lng']),
      claimedBy: _nullableString(json['claimed_by']),
      claimedAt: _dateTime(json['claimed_at']),
    );
  }

  final String id;
  final String zoneId;
  final String zoneLabel;
  final String tier;
  final String status;
  final bool gateRequired;
  final double lat;
  final double lng;
  final String? claimedBy;
  final DateTime? claimedAt;

  bool get isClaimed => status == 'claimed';
  bool get isRare => tier == 'rare';

  String get statusLabel {
    if (!isClaimed) return 'Available';
    final team = claimedBy;
    return team == null || team.isEmpty ? 'Looted' : 'Looted by $team';
  }

  String get mapLabel => '$zoneLabel · ${isRare ? 'rare' : 'common'}';
}

class AdminMapTask {
  const AdminMapTask({
    required this.id,
    required this.zoneLabel,
    required this.riddleMd,
    required this.gateRequired,
    required this.lat,
    required this.lng,
    this.stationName,
  });

  factory AdminMapTask.fromJson(Map<String, dynamic> json) {
    return AdminMapTask(
      id: _string(json['id']),
      zoneLabel: _string(json['zone_label']),
      riddleMd: _string(json['riddle_md']),
      gateRequired: _boolean(json['gate_required']),
      lat: _double(json['lat']),
      lng: _double(json['lng']),
      stationName: _nullableString(json['station_name']),
    );
  }

  final String id;
  final String zoneLabel;
  final String riddleMd;
  final bool gateRequired;
  final double lat;
  final double lng;
  final String? stationName;

  String get mapLabel =>
      'Riddle · ${zoneLabel.isEmpty ? 'no zone' : zoneLabel}${gateRequired ? ' · gate' : ''}';

  String get summary {
    final flat = riddleMd.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isEmpty) return 'No riddle text';
    return flat.length > 60 ? '${flat.substring(0, 60)}…' : flat;
  }
}

class AdminMapStation {
  const AdminMapStation({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    this.volunteerCount = 0,
  });

  factory AdminMapStation.fromJson(Map<String, dynamic> json) {
    return AdminMapStation(
      id: _string(json['id']),
      name: _string(json['name']).isEmpty ? 'Station' : _string(json['name']),
      lat: _double(json['lat']),
      lng: _double(json['lng']),
      volunteerCount: _integer(json['volunteer_count']),
    );
  }

  final String id;
  final String name;
  final double lat;
  final double lng;
  final int volunteerCount;

  String get mapLabel =>
      volunteerCount > 0 ? '$name · $volunteerCount volunteer(s)' : name;
}

class AdminMapZone {
  const AdminMapZone({
    required this.id,
    required this.label,
    required this.q,
    required this.r,
    required this.geometry,
    required this.rings,
    this.blackoutUntil,
  });

  factory AdminMapZone.fromJson(Map<String, dynamic> json) {
    final geometry = _map(json['geometry']);
    return AdminMapZone(
      id: _string(json['id']),
      label: _string(json['label']),
      q: _integer(json['q']),
      r: _integer(json['r']),
      blackoutUntil: _dateTime(json['blackout_until']),
      geometry: geometry,
      rings: _polygonRings(geometry),
    );
  }

  final String id;
  final String label;
  final int q;
  final int r;
  final DateTime? blackoutUntil;

  /// The original GeoJSON geometry, kept for the Mapbox source.
  final Map<String, dynamic> geometry;

  /// The outer ring and any holes, used by the canvas fallback.
  final List<List<AdminMapPoint>> rings;

  bool isBlackedOut(DateTime now) {
    final until = blackoutUntil;
    return until != null && until.toUtc().isAfter(now.toUtc());
  }
}

List<List<AdminMapPoint>> _polygonRings(Map<String, dynamic> geometry) {
  final coordinates = geometry['coordinates'];
  if (coordinates is! List) return const [];
  final rings = <List<AdminMapPoint>>[];
  for (final rawRing in coordinates) {
    if (rawRing is! List) continue;
    final ring = <AdminMapPoint>[];
    for (final rawPoint in rawRing) {
      if (rawPoint is! List || rawPoint.length < 2) continue;
      ring.add(
        AdminMapPoint(lat: _double(rawPoint[1]), lng: _double(rawPoint[0])),
      );
    }
    if (ring.isNotEmpty) rings.add(ring);
  }
  return rings;
}

class AdminMapOverlay {
  const AdminMapOverlay({
    this.lootboxes = const [],
    this.tasks = const [],
    this.stations = const [],
    this.zones = const [],
  });

  factory AdminMapOverlay.fromJson(Map<String, dynamic> json) {
    return AdminMapOverlay(
      lootboxes: _modelList(json['lootboxes'], AdminMapLootbox.fromJson),
      tasks: _modelList(json['tasks'], AdminMapTask.fromJson),
      stations: _modelList(json['stations'], AdminMapStation.fromJson),
      zones: _modelList(json['zones'], AdminMapZone.fromJson),
    );
  }

  static const empty = AdminMapOverlay();

  final List<AdminMapLootbox> lootboxes;
  final List<AdminMapTask> tasks;
  final List<AdminMapStation> stations;
  final List<AdminMapZone> zones;

  bool get isEmpty =>
      lootboxes.isEmpty && tasks.isEmpty && stations.isEmpty && zones.isEmpty;
}

class AdminMapScene {
  const AdminMapScene({
    this.positions = const [],
    this.lootboxes = const [],
    this.tasks = const [],
    this.stations = const [],
    this.zones = const [],
  });

  final List<AdminPosition> positions;
  final List<AdminMapLootbox> lootboxes;
  final List<AdminMapTask> tasks;
  final List<AdminMapStation> stations;
  final List<AdminMapZone> zones;

  bool get isEmpty =>
      positions.isEmpty &&
      lootboxes.isEmpty &&
      tasks.isEmpty &&
      stations.isEmpty &&
      zones.isEmpty;

  int get markerCount =>
      positions.length + lootboxes.length + tasks.length + stations.length;
}

List<T> _modelList<T>(dynamic value, T Function(Map<String, dynamic>) build) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item is Map) build(item.cast<String, dynamic>()),
  ];
}

class AdminMeltdown {
  const AdminMeltdown({
    required this.id,
    required this.sabotageId,
    required this.state,
    this.startedAt,
    this.expiresAt,
    this.penaltyPct = 0,
    this.sites = const [],
  });

  factory AdminMeltdown.fromJson(Map<String, dynamic> json) {
    final sites = json['sites'];
    return AdminMeltdown(
      id: _string(json['meltdown_id']),
      sabotageId: _string(json['sabotage_id']),
      state: _string(json['state']),
      startedAt: _dateTime(json['started_at']),
      expiresAt: _dateTime(json['expires_at']),
      penaltyPct: _integer(json['penalty_pct']),
      sites: sites is List
          ? [
              for (final site in sites)
                if (site is Map)
                  AdminMeltdownSite.fromJson(site.cast<String, dynamic>()),
            ]
          : const [],
    );
  }

  final String id;
  final String sabotageId;
  final String state;
  final DateTime? startedAt;
  final DateTime? expiresAt;
  final int penaltyPct;
  final List<AdminMeltdownSite> sites;
}

class AdminMeltdownSite {
  const AdminMeltdownSite({
    required this.id,
    required this.label,
    required this.state,
    this.qrCode,
    this.clearedAt,
  });

  factory AdminMeltdownSite.fromJson(Map<String, dynamic> json) {
    return AdminMeltdownSite(
      id: _string(json['site_id']).isEmpty
          ? _string(json['id'])
          : _string(json['site_id']),
      label: _string(json['label']),
      state: _string(json['state']),
      qrCode: _nullableString(json['qr_code']),
      clearedAt: _dateTime(json['cleared_at']),
    );
  }

  final String id;
  final String label;
  final String state;
  final String? qrCode;
  final DateTime? clearedAt;
}

class CreatedVolunteer {
  const CreatedVolunteer({
    required this.email,
    required this.password,
    this.staff,
  });

  final String email;
  final String password;
  final AdminStaffRow? staff;
}

class ResetVolunteerPassword {
  const ResetVolunteerPassword({
    required this.staffId,
    required this.password,
    this.displayName,
  });

  final String staffId;
  final String password;
  final String? displayName;
}

double _double(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}') ?? 0;
}

double? _nullableDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

String? _nullableString(dynamic value) {
  if (value == null) return null;
  final text = value.toString();
  return text.isEmpty ? null : text;
}
