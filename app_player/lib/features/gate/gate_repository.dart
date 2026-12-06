import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import 'gate_models.dart';

/// A gate pass could not be recorded. [message] is safe to show to the player.
class GateFailure implements Exception {
  const GateFailure(this.message, {this.code});

  final String message;

  /// The server error code, when one was returned.
  final String? code;

  @override
  String toString() => message;
}

/// Records a cleared gate on the server.
///
/// The puzzle itself is solved on the client. The server only stores that the
/// team passed, so a retry after a network error can safely call [pass] again.
abstract class GateRepository {
  Future<void> pass({
    required GateTargetType targetType,
    required String targetId,
    required int elapsedSeconds,
  });
}

class SupabaseGateRepository implements GateRepository {
  @override
  Future<void> pass({
    required GateTargetType targetType,
    required String targetId,
    required int elapsedSeconds,
  }) async {
    final params = <String, dynamic>{
      'p_elapsed_s': elapsedSeconds < 0 ? 0 : elapsedSeconds,
    };
    if (targetType == GateTargetType.task) {
      params['p_task_id'] = targetId;
    } else {
      params['p_lootbox_id'] = targetId;
    }

    try {
      final data = await supabaseClient.rpc(
        targetType == GateTargetType.task
            ? 'rpc_gate_passed'
            : 'rpc_lootbox_gate_passed',
        params: params,
      );

      // Both RPCs normally raise on failure, but tolerate a returned error
      // object for parity with the other player repositories.
      if (data is Map) {
        final map = data.cast<String, dynamic>();
        final error = map['error'] as String?;
        if (error != null) {
          throw GateFailure(gateFailureMessage(error), code: error);
        }
      }
    } on GateFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw GateFailure(gateFailureMessage(error.message), code: error.message);
    } catch (_) {
      throw const GateFailure('Could not record the gate pass. Try again.');
    }
  }
}

/// Turns a server gate error into a player-facing sentence.
String gateFailureMessage(String code) {
  return switch (code) {
    'gate_not_required' =>
      'This gate is no longer required. Close this screen.',
    'lootbox_gate_not_required' =>
      'This lootbox does not need a gate pass. Close this screen.',
    'task_not_revealed' => 'This task is not visible to your team yet.',
    'lootbox_not_found' => 'This lootbox no longer exists.',
    'not_authenticated' => 'Your session expired. Sign in again.',
    'team_not_found' => 'This account is not linked to a team.',
    'arrival_required' => 'Move to the lootbox to clear its gate.',
    'lootbox_too_far' => 'Move closer to the lootbox.',
    'config_not_configured' => 'Lootboxes are not configured for this event.',
    'invalid_elapsed' => 'Could not read the timer. Try again.',
    _ => 'Could not record the gate pass. Try again.',
  };
}
