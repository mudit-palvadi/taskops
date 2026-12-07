import 'dart:async';

import 'package:staff/features/admin/admin_audit_repository.dart';
import 'package:staff/features/admin/admin_corrections_repository.dart';
import 'package:staff/features/admin/admin_map_repository.dart';
import 'package:staff/features/admin/admin_sabotage_repository.dart';

class FakeAdminAuditClient implements AdminAuditClient {
  FakeAdminAuditClient({
    List<Map<String, dynamic>>? events,
    List<Map<String, dynamic>>? audit,
    List<Map<String, dynamic>>? standings,
  }) : eventsRows =
           events ??
           [
             {'id': 'event-1', 'name': 'Demo Event', 'phase': 'live'},
           ],
       auditRows =
           audit ??
           [
             {
               'id': 2,
               'actor_uid': 'uid-1',
               'action': 'admin.set_phase',
               'payload': {'event_id': 'event-1', 'to': 'live'},
               'created_at': '2026-12-05T10:00:00Z',
             },
           ],
       standingsRows =
           standings ??
           [
             {
               'rank': 1,
               'team_id': 'team-1',
               'name': 'Blue, "The" Best',
               'color': '#3FA9F5',
               'points': 120,
               'energy': 4,
               'is_imposter': false,
             },
             {
               'rank': 2,
               'team_id': 'team-2',
               'name': 'Red Team',
               'color': '#F5A623',
               'points': 90,
               'energy': 2,
               'is_imposter': true,
             },
           ];

  List<Map<String, dynamic>> eventsRows;
  List<Map<String, dynamic>> auditRows;
  List<Map<String, dynamic>> standingsRows;
  Object? eventsError;
  Object? auditError;
  Object? standingsError;
  int auditCalls = 0;

  @override
  Future<List<dynamic>> events() async {
    if (eventsError != null) throw eventsError!;
    return eventsRows;
  }

  @override
  Future<List<dynamic>> audit(int limit) async {
    auditCalls++;
    if (auditError != null) throw auditError!;
    return auditRows;
  }

  @override
  Future<List<dynamic>> standings(String eventId) async {
    if (standingsError != null) throw standingsError!;
    return standingsRows;
  }
}

class FakeAdminMapClient implements AdminMapClient {
  FakeAdminMapClient({
    List<Map<String, dynamic>>? events,
    List<Map<String, dynamic>>? teams,
    List<Map<String, dynamic>>? positions,
    Map<String, dynamic>? overlays,
  }) : eventsRows =
           events ??
           [
             {'id': 'event-1', 'name': 'Demo Event', 'phase': 'live'},
           ],
       teamRows =
           teams ??
           [
             {
               'id': 'team-1',
               'name': 'Blue Team',
               'login_name': 'blue team',
               'color': '#3FA9F5',
               'points': 120,
               'energy': 4,
               'is_imposter': false,
             },
             {
               'id': 'team-2',
               'name': 'Red Team',
               'login_name': 'red team',
               'color': '#F5A623',
               'points': 90,
               'energy': 2,
               'is_imposter': true,
             },
           ],
       positionRows =
           positions ??
           [
             {
               'team_id': 'team-1',
               'name': 'Blue Team',
               'color': '#3FA9F5',
               'is_imposter': false,
               'lat': 12.9716,
               'lng': 77.5946,
               'accuracy_m': 5,
               'heading_deg': 90,
               'speed_mps': 1.2,
               'updated_at': '2026-12-05T10:00:00Z',
             },
           ],
       overlayData =
           overlays ??
           const {'lootboxes': [], 'tasks': [], 'stations': [], 'zones': []};

  List<Map<String, dynamic>> eventsRows;
  List<Map<String, dynamic>> teamRows;
  List<Map<String, dynamic>> positionRows;
  Map<String, dynamic> overlayData;
  Object? eventsError;
  Object? teamsError;
  Object? positionsError;
  Object? overlayError;
  int positionCalls = 0;
  Completer<void>? gate;

  Future<void> _waitForGate() async {
    final pending = gate;
    if (pending != null) await pending.future;
  }

  @override
  Future<List<dynamic>> events() async {
    if (eventsError != null) throw eventsError!;
    return eventsRows;
  }

  @override
  Future<List<dynamic>> teams(String eventId) async {
    await _waitForGate();
    if (teamsError != null) throw teamsError!;
    return teamRows;
  }

  @override
  Future<List<dynamic>> positions(String eventId) async {
    positionCalls++;
    await _waitForGate();
    if (positionsError != null) throw positionsError!;
    return positionRows;
  }

  @override
  Future<Map<String, dynamic>> mapFeatures(String eventId) async {
    await _waitForGate();
    if (overlayError != null) throw overlayError!;
    return overlayData;
  }
}

class FakeAdminCorrectionsClient implements AdminCorrectionsClient {
  FakeAdminCorrectionsClient({
    List<Map<String, dynamic>>? events,
    List<Map<String, dynamic>>? teams,
    List<Map<String, dynamic>>? checkins,
  }) : eventsRows =
           events ??
           [
             {'id': 'event-1', 'name': 'Demo Event', 'phase': 'live'},
           ],
       teamRows =
           teams ??
           [
             {
               'id': 'team-1',
               'name': 'Blue Team',
               'login_name': 'blue team',
               'color': '#3FA9F5',
               'points': 120,
               'energy': 4,
               'is_imposter': false,
             },
             {
               'id': 'team-2',
               'name': 'Red Team',
               'login_name': 'red team',
               'color': '#F5A623',
               'points': 90,
               'energy': 2,
               'is_imposter': false,
             },
           ],
       checkinRows =
           checkins ??
           [
             {
               'id': 'check-1',
               'team_id': 'team-1',
               'team_name': 'Blue Team',
               'task_id': 'task-1',
               'riddle_md': 'Find the tennis court',
               'station_id': 'station-1',
               'station_name': 'Tennis Court',
               'elapsed_seconds': 125,
               'quality': 2,
               'volunteer_points': 15,
               'base_awarded': 20,
               'time_mult': 1.0,
               'rush_mult': 1.0,
               'total': 35,
               'energy_awarded': 1,
               'created_at': '2026-12-05T10:00:00Z',
               'voided': false,
             },
           ];

  List<Map<String, dynamic>> eventsRows;
  List<Map<String, dynamic>> teamRows;
  List<Map<String, dynamic>> checkinRows;
  Object? eventsError;
  Object? teamsError;
  Object? checkinsError;
  Object? correctError;
  Object? correctEnergyError;
  Object? voidError;

  int correctCalls = 0;
  int energyCalls = 0;
  int voidCalls = 0;
  Completer<void>? gate;

  Future<void> _waitForGate() async {
    final pending = gate;
    if (pending != null) await pending.future;
  }

  String? lastTeamId;
  int? lastDelta;
  String? lastReason;
  String? lastEnergyTeamId;
  int? lastEnergyDelta;
  String? lastEnergyReason;
  String? lastCheckinId;

  @override
  Future<List<dynamic>> events() async {
    if (eventsError != null) throw eventsError!;
    return eventsRows;
  }

  @override
  Future<List<dynamic>> teams(String eventId) async {
    await _waitForGate();
    if (teamsError != null) throw teamsError!;
    return teamRows;
  }

  @override
  Future<List<dynamic>> checkins(String eventId) async {
    await _waitForGate();
    if (checkinsError != null) throw checkinsError!;
    return checkinRows;
  }

  @override
  Future<Map<String, dynamic>> correctPoints({
    required String teamId,
    required int delta,
    required String reason,
  }) async {
    correctCalls++;
    lastTeamId = teamId;
    lastDelta = delta;
    lastReason = reason;
    if (correctError != null) throw correctError!;
    return {'team_id': teamId, 'delta': delta, 'team_total': 120 + delta};
  }

  @override
  Future<Map<String, dynamic>> correctEnergy({
    required String teamId,
    required int delta,
    required String reason,
  }) async {
    energyCalls++;
    lastEnergyTeamId = teamId;
    lastEnergyDelta = delta;
    lastEnergyReason = reason;
    if (correctEnergyError != null) throw correctEnergyError!;
    return {'team_id': teamId, 'delta': delta, 'team_energy': 4 + delta};
  }

  @override
  Future<Map<String, dynamic>> voidAward({
    required String checkinId,
    required String reason,
  }) async {
    voidCalls++;
    lastCheckinId = checkinId;
    lastReason = reason;
    if (voidError != null) throw voidError!;
    return {
      'checkin_id': checkinId,
      'team_id': 'team-1',
      'delta': -35,
      'team_total': 85,
      'energy_delta': -1,
      'energy': 3,
      'changed': true,
    };
  }
}

class FakeAdminSabotageClient implements AdminSabotageClient {
  FakeAdminSabotageClient({
    List<Map<String, dynamic>>? events,
    List<Map<String, dynamic>>? teams,
    List<Map<String, dynamic>>? zones,
    List<Map<String, dynamic>>? sabotages,
    Map<String, dynamic>? meltdown,
  }) : eventsRows =
           events ??
           [
             {'id': 'event-1', 'name': 'Demo Event', 'phase': 'live'},
           ],
       teamRows =
           teams ??
           [
             {
               'id': 'team-1',
               'name': 'Blue Team',
               'login_name': 'blue team',
               'color': '#3FA9F5',
               'points': 120,
               'energy': 4,
               'is_imposter': true,
             },
             {
               'id': 'team-2',
               'name': 'Red Team',
               'login_name': 'red team',
               'color': '#F5A623',
               'points': 90,
               'energy': 2,
               'is_imposter': false,
             },
           ],
       zoneRows =
           zones ??
           [
             {'id': 'zone-1', 'label': 'Z01', 'q': 0, 'r': 0},
             {'id': 'zone-2', 'label': 'Z02', 'q': 1, 'r': 0},
             {'id': 'zone-3', 'label': 'Z03', 'q': 2, 'r': 0},
             {'id': 'zone-4', 'label': 'Z04', 'q': 3, 'r': 0},
           ],
       sabotageRows =
           sabotages ??
           [
             {
               'id': 'sab-1',
               'imposter_team_id': 'team-1',
               'team_name': 'Blue Team',
               'kind': 'zone_lockout',
               'state': 'active',
               'started_at': '2026-12-05T10:00:00Z',
               'ends_at': '2026-12-05T10:10:00Z',
               'resolved_at': null,
               'target_zone_ids': ['zone-1'],
               'meltdown_id': null,
               'meltdown_state': null,
             },
           ],
       meltdownRow = meltdown;

  List<Map<String, dynamic>> eventsRows;
  List<Map<String, dynamic>> teamRows;
  List<Map<String, dynamic>> zoneRows;
  List<Map<String, dynamic>> sabotageRows;
  Map<String, dynamic>? meltdownRow;
  Object? eventsError;
  Object? teamsError;
  Object? zonesError;
  Object? sabotagesError;
  Object? meltdownError;
  Object? grantError;
  Object? revokeError;
  Object? injectError;
  Object? cancelError;
  Object? resolveError;

  int grantCalls = 0;
  int revokeCalls = 0;
  int injectCalls = 0;
  int cancelCalls = 0;
  int resolveCalls = 0;
  String? lastTeamId;
  String? lastRevokeTeamId;
  String? lastRevokeReason;
  String? lastKind;
  List<String>? lastZoneIds;
  String? lastReason;
  String? lastSabotageId;
  String? lastMeltdownId;
  String? lastOutcome;

  @override
  Future<List<dynamic>> events() async {
    if (eventsError != null) throw eventsError!;
    return eventsRows;
  }

  @override
  Future<List<dynamic>> teams(String eventId) async {
    if (teamsError != null) throw teamsError!;
    return teamRows;
  }

  @override
  Future<List<dynamic>> zones(String eventId) async {
    if (zonesError != null) throw zonesError!;
    return zoneRows;
  }

  @override
  Future<List<dynamic>> sabotages(String eventId) async {
    if (sabotagesError != null) throw sabotagesError!;
    return sabotageRows;
  }

  @override
  Future<Map<String, dynamic>?> meltdown(String eventId) async {
    if (meltdownError != null) throw meltdownError!;
    return meltdownRow;
  }

  @override
  Future<void> grantImposter(String teamId) async {
    grantCalls++;
    lastTeamId = teamId;
    if (grantError != null) throw grantError!;
  }

  @override
  Future<void> revokeImposter(String teamId, {String? reason}) async {
    revokeCalls++;
    lastRevokeTeamId = teamId;
    lastRevokeReason = reason;
    if (revokeError != null) throw revokeError!;
  }

  @override
  Future<void> inject({
    required String teamId,
    required String kind,
    required List<String> zoneIds,
    required String reason,
  }) async {
    injectCalls++;
    lastTeamId = teamId;
    lastKind = kind;
    lastZoneIds = zoneIds;
    lastReason = reason;
    if (injectError != null) throw injectError!;
  }

  @override
  Future<void> cancel({
    required String sabotageId,
    required String reason,
  }) async {
    cancelCalls++;
    lastSabotageId = sabotageId;
    lastReason = reason;
    if (cancelError != null) throw cancelError!;
  }

  @override
  Future<void> resolve({
    required String meltdownId,
    required String outcome,
  }) async {
    resolveCalls++;
    lastMeltdownId = meltdownId;
    lastOutcome = outcome;
    if (resolveError != null) throw resolveError!;
  }
}
