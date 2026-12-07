import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import 'admin_console_models.dart';

abstract class AdminMapClient {
  Future<List<dynamic>> events();

  Future<List<dynamic>> teams(String eventId);

  Future<List<dynamic>> positions(String eventId);

  Future<Map<String, dynamic>> mapFeatures(String eventId);
}

class SupabaseAdminMapClient implements AdminMapClient {
  const SupabaseAdminMapClient();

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
  Future<List<dynamic>> positions(String eventId) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_positions',
      params: {'p_event_id': eventId},
    );
    if (data is! List) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected position list.',
      );
    }
    return data;
  }

  @override
  Future<Map<String, dynamic>> mapFeatures(String eventId) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_map_features',
      params: {'p_event_id': eventId},
    );
    if (data is! Map) {
      throw const AdminConsoleFailure(
        'The server returned unexpected map features.',
      );
    }
    return data.cast<String, dynamic>();
  }
}

class AdminMapRepository {
  AdminMapRepository({AdminMapClient? client})
    : _client = client ?? const SupabaseAdminMapClient();

  final AdminMapClient _client;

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

  Future<List<AdminPosition>> positions(String eventId) async {
    try {
      final rows = await _client.positions(eventId);
      return rows
          .whereType<Map>()
          .map((row) => AdminPosition.fromJson(row.cast<String, dynamic>()))
          .toList();
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<AdminMapOverlay> overlays(String eventId) async {
    try {
      final data = await _client.mapFeatures(eventId);
      return AdminMapOverlay.fromJson(data);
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
      'Could not load the live map. Check the connection and try again.',
    );
  }

  AdminConsoleFailure _friendly(String raw) {
    const messages = <String, String>{
      'not_admin': 'Only an admin can see every team position.',
      'not_authenticated': 'Your session expired. Sign in again.',
      'event_not_found': 'That event no longer exists.',
    };

    for (final entry in messages.entries) {
      if (raw == entry.key || raw.contains(entry.key)) {
        return AdminConsoleFailure(entry.value, code: entry.key);
      }
    }
    return const AdminConsoleFailure(
      'Could not load the live map. Check the connection and try again.',
    );
  }
}
