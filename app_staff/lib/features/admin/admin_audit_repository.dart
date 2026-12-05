import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import 'admin_console_models.dart';

abstract class AdminAuditClient {
  Future<List<dynamic>> events();

  Future<List<dynamic>> audit(int limit);

  Future<List<dynamic>> standings(String eventId);
}

class SupabaseAdminAuditClient implements AdminAuditClient {
  const SupabaseAdminAuditClient();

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
  Future<List<dynamic>> audit(int limit) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_audit',
      params: {'p_limit': limit},
    );
    if (data is! List) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected audit list.',
      );
    }
    return data;
  }

  @override
  Future<List<dynamic>> standings(String eventId) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_standings',
      params: {'p_event_id': eventId},
    );
    if (data is! List) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected standings list.',
      );
    }
    return data;
  }
}

class AdminAuditRepository {
  AdminAuditRepository({AdminAuditClient? client})
    : _client = client ?? const SupabaseAdminAuditClient();

  final AdminAuditClient _client;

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

  Future<List<AdminAuditEntry>> audit({int limit = 100}) async {
    try {
      final rows = await _client.audit(limit);
      return rows
          .whereType<Map>()
          .map((row) => AdminAuditEntry.fromJson(row.cast<String, dynamic>()))
          .toList();
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<List<AdminStanding>> standings(String eventId) async {
    try {
      final rows = await _client.standings(eventId);
      return rows
          .whereType<Map>()
          .map((row) => AdminStanding.fromJson(row.cast<String, dynamic>()))
          .toList();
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
      'Could not load the audit. Check the connection and try again.',
    );
  }

  AdminConsoleFailure _friendly(String raw) {
    const messages = <String, String>{
      'not_admin': 'Only an admin can read the audit and standings.',
      'not_authenticated': 'Your session expired. Sign in again.',
      'event_not_found': 'That event no longer exists.',
      'invalid_limit': 'The audit limit is out of range.',
    };

    for (final entry in messages.entries) {
      if (raw == entry.key || raw.contains(entry.key)) {
        return AdminConsoleFailure(entry.value, code: entry.key);
      }
    }
    return const AdminConsoleFailure(
      'Could not load the audit. Check the connection and try again.',
    );
  }
}
