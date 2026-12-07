import 'team_header.dart';

enum TaskState { unlocked, arrived, completed }

class EventInfo {
  const EventInfo({
    required this.id,
    required this.phase,
    this.startsAt,
    this.endsAt,
  });

  final String id;
  final String phase;
  final DateTime? startsAt;
  final DateTime? endsAt;

  factory EventInfo.fromJson(Map<String, dynamic> json) {
    return EventInfo(
      id: json['id'] as String,
      phase: json['phase'] as String? ?? 'lobby',
      startsAt: _date(json['starts_at']),
      endsAt: _date(json['ends_at']),
    );
  }
}

class SessionInfo {
  const SessionInfo({
    required this.sessionId,
    required this.taskId,
    required this.state,
    required this.elapsedSeconds,
  });

  final String sessionId;
  final String taskId;
  final String state;
  final int elapsedSeconds;

  factory SessionInfo.fromJson(Map<String, dynamic> json) {
    return SessionInfo(
      sessionId: json['session_id'] as String,
      taskId: json['task_id'] as String,
      state: json['state'] as String? ?? 'active',
      elapsedSeconds: _int(json['elapsed_seconds']),
    );
  }
}

class ZoneView {
  const ZoneView({
    required this.id,
    required this.q,
    required this.r,
    required this.label,
    required this.blackedOut,
    required this.hasUnreadRiddle,
    this.explored = false,
    this.geom,
  });

  final String id;
  final int q;
  final int r;
  final String label;
  final bool blackedOut;
  final bool hasUnreadRiddle;

  /// True after the team has reported a position inside this zone.
  final bool explored;
  final Map<String, dynamic>? geom;

  factory ZoneView.fromJson(Map<String, dynamic> json) {
    return ZoneView(
      id: json['id'] as String,
      q: _int(json['q']),
      r: _int(json['r']),
      label: json['label'] as String? ?? '',
      blackedOut: json['state'] == 'blacked_out',
      hasUnreadRiddle: json['has_unread_riddle'] as bool? ?? false,
      explored: json['explored'] as bool? ?? false,
      geom: (json['geom'] as Map?)?.cast<String, dynamic>(),
    );
  }
}

class TaskView {
  const TaskView({
    required this.id,
    required this.zoneId,
    required this.riddleMd,
    required this.state,
    required this.basePoints,
    required this.lat,
    required this.lng,
    required this.gateRequired,
    required this.gatePassed,
    this.name = '',
  });

  final String id;
  final String zoneId;
  final String riddleMd;

  /// The short riddle name (the station it belongs to). Lists show this; the
  /// full [riddleMd] stays on the riddle screen.
  final String name;

  String get displayName {
    final trimmed = name.trim();
    return trimmed.isEmpty ? 'Riddle' : trimmed;
  }

  final TaskState state;
  final int basePoints;
  final double? lat;
  final double? lng;
  final bool gateRequired;
  final bool gatePassed;

  factory TaskView.fromJson(Map<String, dynamic> json) {
    return TaskView(
      id: json['id'] as String,
      zoneId: json['zone_id'] as String,
      riddleMd: json['riddle_md'] as String? ?? '',
      name: json['name'] as String? ?? '',
      state: switch (json['state']) {
        'arrived' => TaskState.arrived,
        'completed' => TaskState.completed,
        _ => TaskState.unlocked,
      },
      basePoints: _int(json['base_points']),
      lat: _double(json['lat']),
      lng: _double(json['lng']),
      gateRequired: json['gate_required'] as bool? ?? false,
      gatePassed: json['gate_passed'] as bool? ?? false,
    );
  }
}

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rank,
    required this.name,
    required this.points,
  });

  final int rank;
  final String name;
  final int? points;

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return LeaderboardEntry(
      rank: _int(json['rank']),
      name: json['name'] as String? ?? '',
      points: json['points'] == null ? null : _int(json['points']),
    );
  }
}

class Leaderboard {
  const Leaderboard({
    required this.top,
    required this.selfRank,
    required this.selfPoints,
  });

  final List<LeaderboardEntry> top;
  final int selfRank;
  final int selfPoints;

  factory Leaderboard.fromJson(Map<String, dynamic> json) {
    final self = (json['self'] as Map?)?.cast<String, dynamic>() ?? {};
    return Leaderboard(
      top: ((json['top'] as List?) ?? [])
          .map(
            (entry) => LeaderboardEntry.fromJson(
              (entry as Map).cast<String, dynamic>(),
            ),
          )
          .toList(),
      selfRank: _int(self['rank']),
      selfPoints: _int(self['points']),
    );
  }
}

class BlackoutView {
  const BlackoutView({
    required this.zoneIds,
    required this.endsAt,
    required this.reason,
  });

  final List<String> zoneIds;
  final DateTime? endsAt;
  final String? reason;

  factory BlackoutView.fromJson(Map<String, dynamic> json) {
    return BlackoutView(
      zoneIds: ((json['zone_ids'] as List?) ?? [])
          .map((id) => id as String)
          .toList(),
      endsAt: _date(json['ends_at']),
      reason: json['reason'] as String?,
    );
  }
}

class MeltdownSiteView {
  const MeltdownSiteView({
    required this.id,
    required this.label,
    required this.state,
    required this.lat,
    required this.lng,
  });

  final String id;
  final String label;
  final String state;
  final double? lat;
  final double? lng;

  factory MeltdownSiteView.fromJson(Map<String, dynamic> json) {
    return MeltdownSiteView(
      id: json['id'] as String,
      label: json['label'] as String? ?? '',
      state: json['state'] as String? ?? 'red',
      lat: _double(json['lat']),
      lng: _double(json['lng']),
    );
  }
}

class MeltdownView {
  const MeltdownView({
    required this.id,
    required this.state,
    required this.expiresAt,
    required this.penaltyPct,
    required this.sites,
  });

  final String id;
  final String state;
  final DateTime? expiresAt;
  final int? penaltyPct;
  final List<MeltdownSiteView> sites;

  factory MeltdownView.fromJson(Map<String, dynamic> json) {
    return MeltdownView(
      id: json['id'] as String,
      state: json['state'] as String? ?? 'active',
      expiresAt: _date(json['expires_at']),
      penaltyPct: json['penalty_pct'] == null
          ? null
          : _int(json['penalty_pct']),
      sites: ((json['sites'] as List?) ?? [])
          .map(
            (site) => MeltdownSiteView.fromJson(
              (site as Map).cast<String, dynamic>(),
            ),
          )
          .toList(),
    );
  }
}

class LootboxView {
  const LootboxView({
    required this.id,
    required this.status,
    required this.lat,
    required this.lng,
    this.tier,
    this.distanceM,
    this.claimRadiusM,
    this.inRange = false,
    this.gateRequired = false,
    this.gatePassed = false,
    this.claimedByTeamId,
    this.claimedByName,
    this.claimedAt,
  });

  final String id;
  final String status;
  final double? lat;
  final double? lng;
  final String? tier;
  final double? distanceM;
  final double? claimRadiusM;
  final bool inRange;
  final bool gateRequired;
  final bool gatePassed;
  final String? claimedByTeamId;
  final String? claimedByName;
  final DateTime? claimedAt;

  /// The server has already checked the radius, gate, and claim. The client
  /// only uses this to decide whether to offer the open action.
  bool get canOpen =>
      status == 'available' &&
      inRange &&
      (!gateRequired || gatePassed) &&
      claimedByTeamId == null;

  factory LootboxView.fromJson(Map<String, dynamic> json) {
    return LootboxView(
      id: json['id'] as String,
      status: json['status'] as String? ?? 'available',
      lat: _double(json['lat']),
      lng: _double(json['lng']),
      tier: json['tier'] as String?,
      distanceM: _double(json['distance_m']),
      claimRadiusM: _double(json['claim_radius_m']),
      inRange: json['in_range'] as bool? ?? false,
      gateRequired: json['gate_required'] as bool? ?? false,
      gatePassed: json['gate_passed'] as bool? ?? false,
      claimedByTeamId: json['claimed_by_team_id'] as String?,
      claimedByName: json['claimed_by_name'] as String?,
      claimedAt: _date(json['claimed_at']),
    );
  }
}

class ShopItemView {
  const ShopItemView({
    required this.code,
    required this.name,
    required this.cost,
    this.purchaseLimit,
  });

  final String code;
  final String name;
  final int? cost;

  /// How many a team may buy in total; `null` means unlimited.
  final int? purchaseLimit;

  factory ShopItemView.fromJson(Map<String, dynamic> json) {
    return ShopItemView(
      code: json['code'] as String,
      name: json['name'] as String? ?? '',
      cost: json['cost'] == null ? null : _int(json['cost']),
      purchaseLimit: json['purchase_limit'] == null
          ? null
          : _int(json['purchase_limit']),
    );
  }
}

class OwnedItemView {
  const OwnedItemView({required this.code, required this.qty});

  final String code;
  final int qty;

  factory OwnedItemView.fromJson(Map<String, dynamic> json) {
    return OwnedItemView(code: json['code'] as String, qty: _int(json['qty']));
  }
}

class ShopView {
  const ShopView({required this.items, required this.owned});

  final List<ShopItemView> items;
  final List<OwnedItemView> owned;

  factory ShopView.fromJson(Map<String, dynamic> json) {
    return ShopView(
      items: ((json['items'] as List?) ?? [])
          .map(
            (item) =>
                ShopItemView.fromJson((item as Map).cast<String, dynamic>()),
          )
          .toList(),
      owned: ((json['owned'] as List?) ?? [])
          .map(
            (item) =>
                OwnedItemView.fromJson((item as Map).cast<String, dynamic>()),
          )
          .toList(),
    );
  }
}

class GameSnapshot {
  const GameSnapshot({
    required this.event,
    required this.team,
    required this.session,
    required this.pausedSessions,
    required this.zones,
    required this.tasks,
    required this.leaderboard,
    required this.blackouts,
    required this.meltdown,
    required this.lootboxes,
    required this.shop,
    this.raw,
    this.stale = false,
  });

  final EventInfo event;
  final TeamHeader team;
  final SessionInfo? session;
  final List<SessionInfo> pausedSessions;
  final List<ZoneView> zones;
  final List<TaskView> tasks;
  final Leaderboard leaderboard;
  final List<BlackoutView> blackouts;
  final MeltdownView? meltdown;
  final List<LootboxView> lootboxes;
  final ShopView shop;

  /// The server JSON, kept so the last snapshot can be cached locally.
  final Map<String, dynamic>? raw;

  /// True when this snapshot came from the local cache instead of the server.
  final bool stale;

  GameSnapshot copyWith({bool? stale}) {
    return GameSnapshot(
      event: event,
      team: team,
      session: session,
      pausedSessions: pausedSessions,
      zones: zones,
      tasks: tasks,
      leaderboard: leaderboard,
      blackouts: blackouts,
      meltdown: meltdown,
      lootboxes: lootboxes,
      shop: shop,
      raw: raw,
      stale: stale ?? this.stale,
    );
  }

  factory GameSnapshot.fromJson(Map<String, dynamic> json) {
    final sessionJson = json['session'];
    return GameSnapshot(
      event: EventInfo.fromJson((json['event'] as Map).cast<String, dynamic>()),
      team: TeamHeader.fromJson((json['team'] as Map).cast<String, dynamic>()),
      session: sessionJson == null
          ? null
          : SessionInfo.fromJson((sessionJson as Map).cast<String, dynamic>()),
      pausedSessions: ((json['paused_sessions'] as List?) ?? [])
          .map(
            (entry) =>
                SessionInfo.fromJson((entry as Map).cast<String, dynamic>()),
          )
          .toList(),
      zones: ((json['zones'] as List?) ?? [])
          .map(
            (entry) =>
                ZoneView.fromJson((entry as Map).cast<String, dynamic>()),
          )
          .toList(),
      tasks: ((json['tasks'] as List?) ?? [])
          .map(
            (entry) =>
                TaskView.fromJson((entry as Map).cast<String, dynamic>()),
          )
          .toList(),
      leaderboard: Leaderboard.fromJson(
        (json['leaderboard'] as Map).cast<String, dynamic>(),
      ),
      blackouts: ((json['blackouts'] as List?) ?? [])
          .map(
            (entry) =>
                BlackoutView.fromJson((entry as Map).cast<String, dynamic>()),
          )
          .toList(),
      meltdown: json['meltdown'] == null
          ? null
          : MeltdownView.fromJson(
              (json['meltdown'] as Map).cast<String, dynamic>(),
            ),
      lootboxes: ((json['lootboxes'] as List?) ?? [])
          .map(
            (entry) =>
                LootboxView.fromJson((entry as Map).cast<String, dynamic>()),
          )
          .toList(),
      shop: ShopView.fromJson(
        (json['shop'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      raw: json,
    );
  }

  List<TaskView> tasksForZone(String zoneId) {
    return tasks.where((task) => task.zoneId == zoneId).toList();
  }

  TaskView? taskById(String id) {
    for (final task in tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  ZoneView? zoneById(String id) {
    for (final zone in zones) {
      if (zone.id == id) return zone;
    }
    return null;
  }

  LootboxView? lootboxById(String id) {
    for (final lootbox in lootboxes) {
      if (lootbox.id == id) return lootbox;
    }
    return null;
  }

  bool get meltdownActive => meltdown?.state == 'active';

  int get meltdownSitesFixed =>
      meltdown?.sites.where((site) => site.state == 'green').length ?? 0;

  MeltdownSiteView? meltdownSiteById(String id) {
    for (final site in meltdown?.sites ?? const <MeltdownSiteView>[]) {
      if (site.id == id) return site;
    }
    return null;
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

double? _double(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}
