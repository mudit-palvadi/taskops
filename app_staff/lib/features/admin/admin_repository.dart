import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';

class AdminEvent {
  const AdminEvent({required this.id, required this.name, required this.phase});

  factory AdminEvent.fromJson(Map<String, dynamic> json) {
    return AdminEvent(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Event',
      phase: json['phase'] as String? ?? 'lobby',
    );
  }

  final String id;
  final String name;
  final String phase;
}

/// Phase transitions the console exposes. The server accepts any phase; the
/// documented flow is enforced here so a stray tap cannot skip a stage.
const phaseTransitions = <String, List<String>>{
  'lobby': ['live'],
  'live': ['paused', 'rush'],
  'paused': ['live'],
  'rush': ['frozen'],
  'frozen': ['published'],
  'published': [],
};

const phaseLabels = <String, String>{
  'lobby': 'Lobby',
  'live': 'Live',
  'rush': 'Rush',
  'paused': 'Paused',
  'frozen': 'Frozen',
  'published': 'Published',
};

const phaseActionLabels = <String, String>{
  'live': 'Start / resume event',
  'paused': 'Pause event',
  'rush': 'Force rush',
  'frozen': 'Freeze event',
  'published': 'Publish results',
};

abstract class AdminRepository {
  Future<List<AdminEvent>> events();

  Future<void> setPhase(String eventId, String phase, {String? expectedPhase});
}

class SupabaseAdminRepository implements AdminRepository {
  const SupabaseAdminRepository();

  @override
  Future<List<AdminEvent>> events() async {
    try {
      final data = await supabaseClient.rpc('rpc_admin_events');
      if (data is! List) {
        throw const AdminFailure(
          'The server returned an unexpected event list.',
        );
      }
      return data
          .whereType<Map>()
          .map((row) => AdminEvent.fromJson(row.cast<String, dynamic>()))
          .toList();
    } on AdminFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _failureFor(error.message);
    } catch (_) {
      throw const AdminFailure(
        'Could not load events. Check the connection and try again.',
      );
    }
  }

  @override
  Future<void> setPhase(
    String eventId,
    String phase, {
    String? expectedPhase,
  }) async {
    try {
      await supabaseClient.rpc(
        'rpc_admin_set_phase',
        params: {
          'p_event_id': eventId,
          'p_phase': phase,
          'p_expected_phase': ?expectedPhase,
        },
      );
    } on PostgrestException catch (error) {
      throw _failureFor(error.message);
    } catch (_) {
      throw const AdminFailure(
        'Could not change the phase. Check the connection and try again.',
      );
    }
  }

  AdminFailure _failureFor(String raw) {
    if (raw.contains('not_admin')) {
      return const AdminFailure(
        'Only an admin can change the phase.',
        code: 'not_admin',
      );
    }
    if (raw.contains('not_authenticated')) {
      return const AdminFailure(
        'Your session expired. Sign in again.',
        code: 'not_authenticated',
      );
    }
    if (raw.contains('event_not_found')) {
      return const AdminFailure(
        'That event no longer exists.',
        code: 'event_not_found',
      );
    }
    if (raw.contains('phase_changed')) {
      return const AdminFailure(
        'The event phase changed. Refresh and try again.',
        code: 'phase_changed',
      );
    }
    return const AdminFailure(
      'Could not change the phase. Check the connection and try again.',
    );
  }
}

class AdminFailure implements Exception {
  const AdminFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}
