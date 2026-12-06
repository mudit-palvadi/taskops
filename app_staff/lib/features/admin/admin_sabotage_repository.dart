import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import 'admin_console_models.dart';

abstract class AdminSabotageClient {
  Future<List<dynamic>> events();

  Future<List<dynamic>> teams(String eventId);

  Future<List<dynamic>> zones(String eventId);

  Future<List<dynamic>> sabotages(String eventId);

  Future<Map<String, dynamic>?> meltdown(String eventId);

  Future<void> grantImposter(String teamId);

  Future<void> revokeImposter(String teamId, {String? reason});

  Future<void> inject({
    required String teamId,
    required String kind,
    required List<String> zoneIds,
    required String reason,
  });

  Future<void> cancel({required String sabotageId, required String reason});

  Future<void> resolve({required String meltdownId, required String outcome});
}

class SupabaseAdminSabotageClient implements AdminSabotageClient {
  const SupabaseAdminSabotageClient();

  @override
  Future<List<dynamic>> events() async {
    final data = await supabaseClient.rpc('rpc_admin_events');
    if (data is! List) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected event list.',
      );
    }
    return data;
  }

  @override
  Future<List<dynamic>> teams(String eventId) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_teams',
      params: {'p_event_id': eventId},
    );
    if (data is! List) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected team list.',
      );
    }
    return data;
  }

  @override
  Future<List<dynamic>> zones(String eventId) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_zones',
      params: {'p_event_id': eventId},
    );
    if (data is! List) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected zone list.',
      );
    }
    return data;
  }

  @override
  Future<List<dynamic>> sabotages(String eventId) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_sabotages',
      params: {'p_event_id': eventId},
    );
    if (data is! List) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected sabotage list.',
      );
    }
    return data;
  }

  @override
  Future<Map<String, dynamic>?> meltdown(String eventId) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_meltdown',
      params: {'p_event_id': eventId},
    );
    if (data == null) return null;
    if (data is! Map) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected meltdown.',
      );
    }
    final map = data.cast<String, dynamic>();
    return map.isEmpty ? null : map;
  }

  @override
  Future<void> grantImposter(String teamId) async {
    await supabaseClient.rpc(
      'rpc_admin_grant_imposter',
      params: {'p_team_id': teamId},
    );
  }

  @override
  Future<void> revokeImposter(String teamId, {String? reason}) async {
    await supabaseClient.rpc(
      'rpc_admin_revoke_imposter',
      params: {'p_team_id': teamId, 'p_reason': ?reason},
    );
  }

  @override
  Future<void> inject({
    required String teamId,
    required String kind,
    required List<String> zoneIds,
    required String reason,
  }) async {
    await supabaseClient.rpc(
      'rpc_admin_inject_sabotage',
      params: {
        'p_team_id': teamId,
        'p_kind': kind,
        'p_zone_ids': zoneIds,
        'p_reason': reason,
      },
    );
  }

  @override
  Future<void> cancel({
    required String sabotageId,
    required String reason,
  }) async {
    await supabaseClient.rpc(
      'rpc_admin_cancel_sabotage',
      params: {'p_sabotage_id': sabotageId, 'p_reason': reason},
    );
  }

  @override
  Future<void> resolve({
    required String meltdownId,
    required String outcome,
  }) async {
    await supabaseClient.rpc(
      'rpc_resolve_meltdown',
      params: {'p_meltdown_id': meltdownId, 'p_outcome': outcome},
    );
  }
}

class AdminSabotageRepository {
  AdminSabotageRepository({AdminSabotageClient? client})
    : _client = client ?? const SupabaseAdminSabotageClient();

  final AdminSabotageClient _client;

  Future<List<AdminEventSummary>> events() async {
    try {
      final rows = await _client.events();
      return rows
          .whereType<Map>()
          .map((row) => AdminEventSummary.fromJson(row.cast<String, dynamic>()))
          .toList();
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<List<AdminTeamSummary>> teams(String eventId) async {
    try {
      final rows = await _client.teams(eventId);
      return rows
          .whereType<Map>()
          .map((row) => AdminTeamSummary.fromJson(row.cast<String, dynamic>()))
          .toList();
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<List<AdminZone>> zones(String eventId) async {
    try {
      final rows = await _client.zones(eventId);
      return rows
          .whereType<Map>()
          .map((row) => AdminZone.fromJson(row.cast<String, dynamic>()))
          .toList();
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<List<AdminSabotageRow>> sabotages(String eventId) async {
    try {
      final rows = await _client.sabotages(eventId);
      return rows
          .whereType<Map>()
          .map((row) => AdminSabotageRow.fromJson(row.cast<String, dynamic>()))
          .toList();
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<AdminMeltdown?> meltdown(String eventId) async {
    try {
      final map = await _client.meltdown(eventId);
      return map == null ? null : AdminMeltdown.fromJson(map);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<void> grantImposter(String teamId) async {
    try {
      await _client.grantImposter(teamId);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<void> revokeImposter(String teamId, {String? reason}) async {
    try {
      await _client.revokeImposter(teamId, reason: reason);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<void> inject({
    required String teamId,
    required String kind,
    required List<String> zoneIds,
    required String reason,
  }) async {
    try {
      await _client.inject(
        teamId: teamId,
        kind: kind,
        zoneIds: zoneIds,
        reason: reason,
      );
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<void> cancel({
    required String sabotageId,
    required String reason,
  }) async {
    try {
      await _client.cancel(sabotageId: sabotageId, reason: reason);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<void> resolve({
    required String meltdownId,
    required String outcome,
  }) async {
    try {
      await _client.resolve(meltdownId: meltdownId, outcome: outcome);
    } catch (error) {
      throw _failure(error);
    }
  }

  AdminConsoleFailure _failure(Object error) {
    if (error is AdminConsoleFailure) {
      return _friendly(error.code ?? error.message);
    }
    if (error is PostgrestException) {
      return _friendly(error.message);
    }
    return const AdminConsoleFailure(
      'Could not update sabotage. Check the connection and try again.',
    );
  }

  AdminConsoleFailure _friendly(String raw) {
    const messages = <String, String>{
      'not_admin': 'Only an admin can control sabotage.',
      'not_authenticated': 'Your session expired. Sign in again.',
      'event_not_found': 'That event no longer exists.',
      'team_not_found': 'That team no longer exists.',
      'not_imposter': 'Grant the imposter power before injecting.',
      'event_not_live': 'Sabotage is only available while the event is live.',
      'sabotage_active': 'That team has an active sabotage. Cancel it first.',
      'sabotage_not_found': 'That sabotage no longer exists.',
      'sabotage_not_active': 'That sabotage is no longer active.',
      'reason_required': 'Enter a reason.',
      'zone_required': 'Select at least one zone.',
      'zone_not_found': 'A selected zone is not part of this event.',
      'too_many_zones': 'Select at most three zones.',
      'meltdown_not_implemented': 'The reactor is not available.',
      'meltdown_config': 'The meltdown configuration is incomplete.',
      'meltdown_active': 'A meltdown is already active.',
      'meltdown_not_found': 'That meltdown no longer exists.',
      'meltdown_not_active': 'That meltdown is no longer active.',
      'config_not_configured': 'The sabotage configuration is incomplete.',
      'invalid_sabotage': 'That sabotage kind is not supported.',
      'invalid_outcome': 'Pick resolved or failed.',
      'imposter_locked': 'The imposter power is not unlocked yet.',
    };

    for (final entry in messages.entries) {
      if (raw == entry.key || raw.contains(entry.key)) {
        return AdminConsoleFailure(entry.value, code: entry.key);
      }
    }
    return const AdminConsoleFailure(
      'Could not update sabotage. Check the connection and try again.',
    );
  }
}
