import 'package:player/domain/game_snapshot.dart';

Map<String, dynamic> snapshotJson() {
  return {
    'seq': 0,
    'server_time': '2026-12-02T09:00:00Z',
    'event': {
      'id': 'e1',
      'phase': 'live',
      'starts_at': '2026-12-02T09:00:00Z',
      'ends_at': null,
    },
    'team': {
      'team_id': 'team1',
      'name': 'Blue Falcons',
      'color': '#3FA9F5',
      'points': 430,
      'energy': 120,
      'is_imposter': false,
      'shield_until': null,
      'sabotage': null,
    },
    'session': {
      'session_id': 's1',
      'task_id': 't1',
      'state': 'active',
      'elapsed_seconds': 93,
    },
    'paused_sessions': [
      {
        'session_id': 's2',
        'task_id': 't2',
        'state': 'paused',
        'elapsed_seconds': 240,
      },
    ],
    'zones': [
      {
        'id': 'z1',
        'q': 0,
        'r': 0,
        'label': 'A1',
        'state': 'normal',
        'has_unread_riddle': true,
        'explored': true,
        'geom': <String, dynamic>{},
      },
      {
        'id': 'z2',
        'q': 1,
        'r': 0,
        'label': 'A2',
        'state': 'normal',
        'has_unread_riddle': true,
        'explored': true,
        'geom': <String, dynamic>{},
      },
    ],
    'tasks': [
      {
        'id': 't1',
        'zone_id': 'z1',
        'state': 'arrived',
        'riddle_md': 'Find the red door.',
        'name': 'Red Door',
        'base_points': 100,
        'lat': 12.9716,
        'lng': 77.5946,
        'gate_required': false,
        'gate_passed': false,
      },
      {
        'id': 't2',
        'zone_id': 'z2',
        'state': 'unlocked',
        'riddle_md': 'Find the blue door.',
        'name': 'Blue Door',
        'base_points': 120,
        'lat': null,
        'lng': null,
        'gate_required': true,
        'gate_passed': false,
      },
    ],
    'blackouts': <dynamic>[],
    'meltdown': null,
    'lootboxes': <dynamic>[],
    'shop': {'items': <dynamic>[], 'owned': <dynamic>[]},
    'leaderboard': {
      'top': [
        {'rank': 1, 'name': 'Blue Falcons', 'points': 430},
      ],
      'self': {'rank': 1, 'points': 430},
    },
  };
}

GameSnapshot buildSnapshot() => GameSnapshot.fromJson(snapshotJson());

Map<String, dynamic> lootboxJson({
  String id = 'l1',
  String status = 'available',
  String tier = 'common',
  double lat = 12.9716,
  double lng = 77.5946,
  double? distanceM = 10,
  double claimRadiusM = 40,
  bool inRange = true,
  bool gateRequired = false,
  bool gatePassed = false,
  String? claimedByTeamId,
  String? claimedByName,
  String? claimedAt,
}) {
  return {
    'id': id,
    'status': status,
    'tier': tier,
    'lat': lat,
    'lng': lng,
    'distance_m': distanceM,
    'claim_radius_m': claimRadiusM,
    'in_range': inRange,
    'gate_required': gateRequired,
    'gate_passed': gatePassed,
    'claimed_by_team_id': claimedByTeamId,
    'claimed_by_name': claimedByName,
    'claimed_at': claimedAt,
  };
}
