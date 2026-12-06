import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import 'admin_console_models.dart';

abstract class AdminCorrectionsClient {
  Future<List<dynamic>> events();

  Future<List<dynamic>> teams(String eventId);

  Future<List<dynamic>> checkins(String eventId);

  Future<Map<String, dynamic>> correctPoints({
    required String teamId,
    required int delta,
    required String reason,
  });

  Future<Map<String, dynamic>> correctEnergy({
    required String teamId,
    required int delta,
    required String reason,
  });

  Future<Map<String, dynamic>> voidAward({
    required String checkinId,
    required String reason,
  });
}

class SupabaseAdminCorrectionsClient implements AdminCorrectionsClient {
  const SupabaseAdminCorrectionsClient();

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
  Future<List<dynamic>> checkins(String eventId) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_checkins',
      params: {'p_event_id': eventId},
    );
    if (data is! List) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected check-in list.',
      );
    }
    return data;
  }

  @override
  Future<Map<String, dynamic>> correctPoints({
    required String teamId,
    required int delta,
    required String reason,
  }) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_correct_points',
      params: {'p_team_id': teamId, 'p_delta': delta, 'p_reason': reason},
    );
    if (data is! Map) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected correction result.',
      );
    }
    return data.cast<String, dynamic>();
  }

  @override
  Future<Map<String, dynamic>> correctEnergy({
    required String teamId,
    required int delta,
    required String reason,
  }) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_correct_energy',
      params: {'p_team_id': teamId, 'p_delta': delta, 'p_reason': reason},
    );
    if (data is! Map) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected correction result.',
      );
    }
    return data.cast<String, dynamic>();
  }

  @override
  Future<Map<String, dynamic>> voidAward({
    required String checkinId,
    required String reason,
  }) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_void_award',
      params: {'p_checkin_id': checkinId, 'p_reason': reason},
    );
    if (data is! Map) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected void result.',
      );
    }
    return data.cast<String, dynamic>();
  }
}

class AdminCorrectionsRepository {
  AdminCorrectionsRepository({AdminCorrectionsClient? client})
    : _client = client ?? const SupabaseAdminCorrectionsClient();

  final AdminCorrectionsClient _client;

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

  Future<List<AdminCheckin>> checkins(String eventId) async {
    try {
      final rows = await _client.checkins(eventId);
      return rows
          .whereType<Map>()
          .map((row) => AdminCheckin.fromJson(row.cast<String, dynamic>()))
          .toList();
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<AdminCorrectionResult> correctPoints({
    required String teamId,
    required int delta,
    required String reason,
  }) async {
    try {
      final data = await _client.correctPoints(
        teamId: teamId,
        delta: delta,
        reason: reason,
      );
      return AdminCorrectionResult.fromJson(data);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<AdminEnergyCorrectionResult> correctEnergy({
    required String teamId,
    required int delta,
    required String reason,
  }) async {
    try {
      final data = await _client.correctEnergy(
        teamId: teamId,
        delta: delta,
        reason: reason,
      );
      return AdminEnergyCorrectionResult.fromJson(data);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<AdminCorrectionResult> voidAward({
    required String checkinId,
    required String reason,
  }) async {
    try {
      final data = await _client.voidAward(
        checkinId: checkinId,
        reason: reason,
      );
      return AdminCorrectionResult.fromJson(data);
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
      'Could not apply the correction. Check the connection and try again.',
    );
  }

  AdminConsoleFailure _friendly(String raw) {
    const messages = <String, String>{
      'not_admin': 'Only an admin can correct points or void awards.',
      'not_authenticated': 'Your session expired. Sign in again.',
      'event_not_found': 'That event no longer exists.',
      'team_not_found': 'That team no longer exists.',
      'checkin_not_found': 'That check-in no longer exists.',
      'reason_required': 'Enter a reason.',
      'invalid_delta': 'Enter a non-zero change.',
      'points_below_zero': 'That change would put the team below zero points.',
      'energy_below_zero': 'That change would put the team below zero energy.',
    };

    for (final entry in messages.entries) {
      if (raw == entry.key || raw.contains(entry.key)) {
        return AdminConsoleFailure(entry.value, code: entry.key);
      }
    }
    return const AdminConsoleFailure(
      'Could not apply the correction. Check the connection and try again.',
    );
  }
}
