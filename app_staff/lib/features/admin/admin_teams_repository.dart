import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import 'admin_console_models.dart';

/// The narrow slice of Supabase the teams screen uses.
///
/// Tests inject a fake client so the list/create/reset rules and error mapping
/// run without a project. The real client talks to `rpc_admin_teams` and the
/// `admin-teams` Edge Function, which owns auth user creation and password
/// resets.
abstract class AdminTeamsClient {
  Future<List<dynamic>> events();

  Future<List<dynamic>> teams(String eventId);

  Future<Map<String, dynamic>> createTeam({
    required String eventId,
    required String name,
    required String password,
    required String color,
  });

  Future<void> resetTeamPassword({
    required String teamId,
    required String password,
  });

  Future<Map<String, dynamic>> resetTeamState({
    required String teamId,
    required int startingEnergy,
    required String confirm,
  });

  Future<Map<String, dynamic>> updateTeam({
    required String teamId,
    required String name,
    required String color,
  });

  Future<void> deleteTeam({required String teamId, required String confirm});
}

class SupabaseAdminTeamsClient implements AdminTeamsClient {
  const SupabaseAdminTeamsClient();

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
  Future<Map<String, dynamic>> createTeam({
    required String eventId,
    required String name,
    required String password,
    required String color,
  }) async {
    final response = await supabaseClient.functions.invoke(
      'admin-teams',
      body: {
        'action': 'create_team',
        'event_id': eventId,
        'name': name,
        'password': password,
        'color': color,
      },
    );
    return _unwrap(response.data);
  }

  @override
  Future<void> resetTeamPassword({
    required String teamId,
    required String password,
  }) async {
    final response = await supabaseClient.functions.invoke(
      'admin-teams',
      body: {
        'action': 'reset_team_password',
        'team_id': teamId,
        'password': password,
      },
    );
    _unwrap(response.data);
  }

  @override
  Future<Map<String, dynamic>> resetTeamState({
    required String teamId,
    required int startingEnergy,
    required String confirm,
  }) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_reset_team',
      params: {
        'p_team_id': teamId,
        'p_starting_energy': startingEnergy,
        'p_confirm': confirm,
      },
    );
    if (data is! Map) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected reset result.',
      );
    }
    return data.cast<String, dynamic>();
  }

  @override
  Future<Map<String, dynamic>> updateTeam({
    required String teamId,
    required String name,
    required String color,
  }) async {
    final response = await supabaseClient.functions.invoke(
      'admin-teams',
      body: {
        'action': 'update_team',
        'team_id': teamId,
        'name': name,
        'color': color,
      },
    );
    return _unwrap(response.data);
  }

  @override
  Future<void> deleteTeam({
    required String teamId,
    required String confirm,
  }) async {
    final response = await supabaseClient.functions.invoke(
      'admin-teams',
      body: {'action': 'delete_team', 'team_id': teamId, 'confirm': confirm},
    );
    _unwrap(response.data);
  }

  Map<String, dynamic> _unwrap(dynamic data) {
    if (data is! Map) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected response.',
      );
    }
    final map = data.cast<String, dynamic>();
    final error = map['error'];
    if (error != null) {
      throw AdminConsoleFailure(error.toString(), code: error.toString());
    }
    final team = map['team'];
    if (team is Map) return team.cast<String, dynamic>();
    return map;
  }
}

class AdminTeamsRepository {
  AdminTeamsRepository({AdminTeamsClient? client})
    : _client = client ?? const SupabaseAdminTeamsClient();

  final AdminTeamsClient _client;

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

  Future<AdminTeamSummary> createTeam({
    required String eventId,
    required String name,
    required String password,
    required String color,
  }) async {
    try {
      final row = await _client.createTeam(
        eventId: eventId,
        name: name,
        password: password,
        color: color,
      );
      return AdminTeamSummary.fromJson(row);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<void> resetTeamPassword({
    required String teamId,
    required String password,
  }) async {
    try {
      await _client.resetTeamPassword(teamId: teamId, password: password);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<Map<String, dynamic>> resetTeamState({
    required String teamId,
    required int startingEnergy,
    required String confirm,
  }) async {
    try {
      return await _client.resetTeamState(
        teamId: teamId,
        startingEnergy: startingEnergy,
        confirm: confirm,
      );
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<AdminTeamSummary> updateTeam({
    required String teamId,
    required String name,
    required String color,
  }) async {
    try {
      final row = await _client.updateTeam(
        teamId: teamId,
        name: name,
        color: color,
      );
      return AdminTeamSummary.fromJson(row);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<void> deleteTeam({
    required String teamId,
    required String confirm,
  }) async {
    try {
      await _client.deleteTeam(teamId: teamId, confirm: confirm);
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
    if (error is FunctionException) {
      return _friendly(_functionText(error));
    }
    return const AdminConsoleFailure(
      'Could not reach the server. Check the connection and try again.',
    );
  }

  AdminConsoleFailure _friendly(String raw) {
    const messages = <String, String>{
      'not_admin': 'Only an admin can manage teams.',
      'not_authenticated': 'Your session expired. Sign in again.',
      'event_not_found': 'That event no longer exists.',
      'team_exists': 'A team with that name already exists.',
      'team_not_found': 'That team no longer exists.',
      'invalid_input':
          'Enter a name, a password of at least six characters, and a valid '
          'colour.',
      'auth_user_failed': 'Could not create the team login. Try again.',
      'team_insert_failed': 'Could not save the team. Try again.',
      'team_update_failed': 'Could not update the team. Try again.',
      'team_delete_failed': 'Could not delete the team. Try again.',
      'password_update_failed': 'Could not reset the password. Try again.',
      'sabotage_active':
          'Cancel that team\'s active sabotage before resetting it.',
      'starting_energy_required': 'Enter a valid starting energy.',
      'confirm_mismatch': 'Type the team name exactly to confirm.',
      'email_exists': 'That team login is already in use.',
      'unknown_action': 'The server did not understand that action.',
    };

    for (final entry in messages.entries) {
      if (raw == entry.key || raw.contains(entry.key)) {
        return AdminConsoleFailure(entry.value, code: entry.key);
      }
    }
    return const AdminConsoleFailure(
      'Could not reach the server. Check the connection and try again.',
    );
  }

  String _functionText(FunctionException error) {
    final details = error.details;
    if (details is Map) {
      final map = details.cast<String, dynamic>();
      final code = map['error'] ?? map['message'];
      if (code != null) return code.toString();
    }
    if (details != null) return details.toString();
    return error.toString();
  }
}
