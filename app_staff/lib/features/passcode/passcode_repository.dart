import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import 'passcode_models.dart';

abstract class PasscodeRepository {
  Future<StaffPasscode> current();

  Future<void> rotate();
}

class SupabasePasscodeRepository implements PasscodeRepository {
  const SupabasePasscodeRepository();

  @override
  Future<StaffPasscode> current() async {
    try {
      final data = await supabaseClient.rpc('rpc_staff_passcode');
      if (data is Map) {
        return StaffPasscode.fromJson(data.cast<String, dynamic>());
      }
      throw const PasscodeFailure('The server returned an unexpected code.');
    } on PostgrestException catch (error) {
      throw PasscodeFailure(_messageFor(error.message));
    } on PasscodeFailure {
      rethrow;
    } catch (_) {
      throw const PasscodeFailure(
        'Passcode unavailable. Check the connection and try again.',
      );
    }
  }

  @override
  Future<void> rotate() async {
    try {
      await supabaseClient.rpc('rpc_admin_rotate_passcode');
    } on PostgrestException catch (error) {
      throw PasscodeFailure(_messageFor(error.message));
    } catch (_) {
      throw const PasscodeFailure(
        'Could not rotate the passcode. Check the connection and try again.',
      );
    }
  }

  String _messageFor(String raw) {
    if (raw.contains('not_admin')) {
      return 'Only an admin can rotate the passcode.';
    }
    if (raw.contains('event_not_found')) {
      return 'No live event is available for a passcode.';
    }
    if (raw.contains('passcode_not_configured')) {
      return 'Passcodes are not configured for this event.';
    }
    if (raw.contains('not_authenticated')) {
      return 'Your session expired. Sign in again.';
    }
    return 'Passcode unavailable. Check the connection and try again.';
  }
}

class PasscodeFailure implements Exception {
  const PasscodeFailure(this.message);

  final String message;

  @override
  String toString() => message;
}
