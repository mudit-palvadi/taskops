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
  });

  final String id;
  final int q;
  final int r;
  final String label;
  final bool blackedOut;
  final bool hasUnreadRiddle;

  factory ZoneView.fromJson(Map<String, dynamic> json) {
    return ZoneView(
      id: json['id'] as String,
      q: _int(json['q']),
      r: _int(json['r']),
      label: json['label'] as String? ?? '',
      blackedOut: json['state'] == 'blacked_out',
      hasUnreadRiddle: json['has_unread_riddle'] as bool? ?? false,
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
  });

  final String id;
  final String zoneId;
  final String riddleMd;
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

class GameSnapshot {
  const GameSnapshot({
    required this.event,
    required this.team,
    required this.session,
    required this.pausedSessions,
    required this.zones,
    required this.tasks,
    required this.leaderboard,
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
