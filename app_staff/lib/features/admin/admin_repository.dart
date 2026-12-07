import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';

class AdminEvent {
  const AdminEvent({
    required this.id,
    required this.name,
    required this.phase,
    this.currentSlot = 1,
  });

  factory AdminEvent.fromJson(Map<String, dynamic> json) {
    return AdminEvent(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Event',
      phase: json['phase'] as String? ?? 'lobby',
      currentSlot: (json['current_slot'] as num?)?.toInt() ?? 1,
    );
  }

  final String id;
  final String name;
  final String phase;
  final int currentSlot;
}

class AdminSlotArchive {
  const AdminSlotArchive({
    required this.slotNo,
    this.createdAt,
    this.startsAt,
    this.startingEnergy,
    this.payloadBytes,
  });

  factory AdminSlotArchive.fromJson(Map<String, dynamic> json) {
    return AdminSlotArchive(
      slotNo: (json['slot_no'] as num?)?.toInt() ?? 0,
      createdAt: _date(json['created_at']),
      startsAt: _date(json['starts_at']),
      startingEnergy: (json['starting_energy'] as num?)?.toInt(),
      payloadBytes: (json['payload_bytes'] as num?)?.toInt(),
    );
  }

  final int slotNo;
  final DateTime? createdAt;
  final DateTime? startsAt;
  final int? startingEnergy;
  final int? payloadBytes;
}

DateTime? _date(Object? value) {
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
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

  Future<Map<String, dynamic>> resetSlot({
    required String eventId,
    required DateTime startsAt,
    required int startingEnergy,
    required String confirm,
  });

  Future<List<AdminSlotArchive>> slotArchives(String eventId);

  Future<Map<String, dynamic>> slotArchive(String eventId, int slotNo);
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

  @override
  Future<Map<String, dynamic>> resetSlot({
    required String eventId,
    required DateTime startsAt,
    required int startingEnergy,
    required String confirm,
  }) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_admin_reset_slot',
        params: {
          'p_event_id': eventId,
          'p_starts_at': startsAt.toUtc().toIso8601String(),
          'p_starting_energy': startingEnergy,
          'p_confirm': confirm,
        },
      );
      if (data is! Map) {
        throw const AdminFailure(
          'The server returned an unexpected reset result.',
        );
      }
      return data.cast<String, dynamic>();
    } on AdminFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _failureFor(error.message);
    } catch (_) {
      throw const AdminFailure(
        'Could not reset the slot. Check the connection and try again.',
      );
    }
  }

  @override
  Future<List<AdminSlotArchive>> slotArchives(String eventId) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_admin_slot_archives',
        params: {'p_event_id': eventId},
      );
      if (data is! List) {
        throw const AdminFailure(
          'The server returned an unexpected archive list.',
        );
      }
      return data
          .whereType<Map>()
          .map((row) => AdminSlotArchive.fromJson(row.cast<String, dynamic>()))
          .toList();
    } on AdminFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _failureFor(error.message);
    } catch (_) {
      throw const AdminFailure('Could not load the slot archives. Try again.');
    }
  }

  @override
  Future<Map<String, dynamic>> slotArchive(String eventId, int slotNo) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_admin_slot_archive',
        params: {'p_event_id': eventId, 'p_slot_no': slotNo},
      );
      if (data is! Map) {
        throw const AdminFailure('The server returned an unexpected archive.');
      }
      return data.cast<String, dynamic>();
    } on AdminFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _failureFor(error.message);
    } catch (_) {
      throw const AdminFailure('Could not load that slot archive. Try again.');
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
    if (raw.contains('slot_not_started')) {
      return const AdminFailure(
        'Start the current slot before resetting.',
        code: 'slot_not_started',
      );
    }
    if (raw.contains('slot_already_archived')) {
      return const AdminFailure(
        'This slot has already been archived.',
        code: 'slot_already_archived',
      );
    }
    if (raw.contains('starts_at_required')) {
      return const AdminFailure(
        'Choose the next slot start time.',
        code: 'starts_at_required',
      );
    }
    if (raw.contains('starting_energy_required')) {
      return const AdminFailure(
        'Enter a valid starting energy.',
        code: 'starting_energy_required',
      );
    }
    if (raw.contains('confirm_mismatch')) {
      return const AdminFailure(
        'Type the event name exactly to confirm.',
        code: 'confirm_mismatch',
      );
    }
    if (raw.contains('archive_not_found')) {
      return const AdminFailure(
        'That slot archive no longer exists.',
        code: 'archive_not_found',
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
