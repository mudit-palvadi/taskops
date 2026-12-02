import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase_bootstrap.dart';

class ClockFailure implements Exception {
  const ClockFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class ClockRepository {
  Future<DateTime> serverTime();
}

class SupabaseClockRepository implements ClockRepository {
  @override
  Future<DateTime> serverTime() async {
    try {
      final data = await supabaseClient.rpc('rpc_server_time');
      final value = switch (data) {
        String text => text,
        DateTime time => time.toIso8601String(),
        _ => null,
      };
      if (value == null) {
        throw const ClockFailure('The server did not return a time.');
      }
      return DateTime.parse(value);
    } on ClockFailure {
      rethrow;
    } on PostgrestException {
      throw const ClockFailure('Could not sync the clock.');
    } catch (_) {
      throw const ClockFailure('Could not sync the clock.');
    }
  }
}
