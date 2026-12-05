import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import '../../domain/finish_claim.dart';
import '../../domain/riddle_session.dart';

class RiddleFailure implements Exception {
  const RiddleFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class RiddleRepository {
  Future<RiddleSession> open(String taskId);

  Future<FinishClaim> complete(String sessionId);

  /// Returns `voided` or `redeemed`.
  Future<String> cancelClaim(String claimId);

  Future<void> unlock(String sessionId, String passcode);

  /// Any active volunteer can stop the clock so the team can try another
  /// riddle. The session is paused, not abandoned, so it can be resumed.
  Future<void> exit(String sessionId, String passcode);
}

class SupabaseRiddleRepository implements RiddleRepository {
  @override
  Future<RiddleSession> open(String taskId) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_open_riddle',
        params: {'p_task_id': taskId},
      );
      return RiddleSession.fromJson((data as Map).cast<String, dynamic>());
    } on PostgrestException catch (error) {
      _throwFor(error);
    } catch (_) {
      throw const RiddleFailure('Could not open the riddle. Try again.');
    }
  }

  @override
  Future<FinishClaim> complete(String sessionId) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_complete_task',
        params: {'p_session_id': sessionId},
      );
      return FinishClaim.fromJson((data as Map).cast<String, dynamic>());
    } on PostgrestException catch (error) {
      _throwFor(error);
    } catch (_) {
      throw const RiddleFailure('Could not prepare the claim. Try again.');
    }
  }

  @override
  Future<String> cancelClaim(String claimId) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_cancel_claim',
        params: {'p_claim_id': claimId},
      );
      final map = (data as Map).cast<String, dynamic>();
      return map['state'] as String? ?? 'voided';
    } on PostgrestException catch (error) {
      _throwFor(error);
    } catch (_) {
      throw const RiddleFailure('Could not cancel the claim. Try again.');
    }
  }

  @override
  Future<void> unlock(String sessionId, String passcode) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_unlock_riddle',
        params: {'p_session_id': sessionId, 'p_passcode': passcode},
      );
      final map = (data as Map).cast<String, dynamic>();
      final error = map['error'] as String?;
      if (error != null) {
        throw RiddleFailure(riddleFailureMessage(error));
      }
    } on RiddleFailure {
      rethrow;
    } on PostgrestException catch (error) {
      _throwFor(error);
    } catch (_) {
      throw const RiddleFailure('Could not verify the passcode.');
    }
  }

  @override
  Future<void> exit(String sessionId, String passcode) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_exit_riddle',
        params: {'p_session_id': sessionId, 'p_passcode': passcode},
      );
      final map = (data as Map).cast<String, dynamic>();
      final error = map['error'] as String?;
      if (error != null) {
        throw RiddleFailure(riddleFailureMessage(error));
      }
    } on RiddleFailure {
      rethrow;
    } on PostgrestException catch (error) {
      _throwFor(error);
    } catch (_) {
      throw const RiddleFailure('Could not leave the riddle.');
    }
  }
}

String riddleFailureMessage(String code) {
  return switch (code) {
    'another_session_active' => 'Finish or pause your current riddle first.',
    'task_not_revealed' => 'This riddle is not unlocked yet.',
    'gate_required' => 'Clear the gate before opening this riddle.',
    'task_already_completed' => 'This task is already completed.',
    'session_not_active' => 'This riddle is no longer active.',
    'invalid_passcode' => 'Wrong passcode.',
    'station_mismatch' => 'That passcode is for another station.',
    'rate_limited' => 'Too many attempts. Wait a minute and try again.',
    'passcode_not_configured' => 'Staff passcodes are not configured.',
    'claim_not_found' => 'This claim no longer exists.',
    'claim_voided' => 'This claim was cancelled.',
    'event_not_live' => 'The event is not open for play right now.',
    'not_authenticated' => 'Your session expired. Sign in again.',
    'team_not_found' => 'This account is not linked to a team.',
    _ => 'Something went wrong. Try again.',
  };
}

Never _throwFor(PostgrestException error) {
  throw RiddleFailure(riddleFailureMessage(error.message));
}
