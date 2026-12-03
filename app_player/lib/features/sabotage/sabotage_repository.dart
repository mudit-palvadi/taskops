import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';

class SabotageFailure implements Exception {
  const SabotageFailure(this.message, {this.code});

  final String message;

  /// The server error code, when one was returned.
  final String? code;

  @override
  String toString() => message;
}

class SabotageResult {
  const SabotageResult({
    required this.sabotageId,
    required this.kind,
    this.endsAt,
  });

  final String sabotageId;
  final String kind;
  final DateTime? endsAt;

  factory SabotageResult.fromJson(Map<String, dynamic> json) {
    return SabotageResult(
      sabotageId: json['sabotage_id'] as String? ?? '',
      kind: json['kind'] as String? ?? 'zone_lockout',
      endsAt: _date(json['ends_at']),
    );
  }
}

abstract class SabotageRepository {
  /// Triggers the imposter's one power for the event. A retry is safe: the
  /// server returns the existing active sabotage instead of starting another.
  Future<SabotageResult> useImposter({
    required String kind,
    required List<String> zoneIds,
  });
}

class SupabaseSabotageRepository implements SabotageRepository {
  @override
  Future<SabotageResult> useImposter({
    required String kind,
    required List<String> zoneIds,
  }) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_use_imposter',
        params: {'p_kind': kind, 'p_zone_ids': zoneIds},
      );
      final map = (data as Map).cast<String, dynamic>();
      final error = map['error'] as String?;
      if (error != null) {
        throw SabotageFailure(sabotageFailureMessage(error), code: error);
      }
      return SabotageResult.fromJson(map);
    } on SabotageFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw SabotageFailure(
        sabotageFailureMessage(error.message),
        code: error.message,
      );
    } catch (_) {
      throw const SabotageFailure(
        'Could not use the imposter power. Try again.',
      );
    }
  }
}

String sabotageFailureMessage(String code) {
  return switch (code) {
    'not_imposter' => 'Only the imposter team can use sabotage.',
    'imposter_locked' => 'Sabotage unlocks later in the event.',
    'no_imposter_power' => 'Your imposter power has already been used.',
    'event_not_live' => 'The event is not open right now.',
    'meltdown_active' => 'A meltdown is already active.',
    'meltdown_config' => 'The meltdown is not available right now.',
    'config_not_configured' => 'This feature is not configured for the event.',
    'zone_required' => 'Choose at least one zone.',
    'too_many_zones' => 'Choose at most three zones.',
    'zone_not_found' => 'One of those zones is no longer available.',
    'team_not_found' => 'This account is not linked to a team.',
    'not_authenticated' => 'Your session expired. Sign in again.',
    _ => 'Something went wrong. Try again.',
  };
}

DateTime? _date(Object? value) {
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}
