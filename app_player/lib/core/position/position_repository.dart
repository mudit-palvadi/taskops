import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import '../../domain/position_fix.dart';
import '../../domain/position_report.dart';

class PositionFailure implements Exception {
  const PositionFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class PositionRepository {
  Future<PositionReport> report(List<PositionFix> fixes);
}

class SupabasePositionRepository implements PositionRepository {
  @override
  Future<PositionReport> report(List<PositionFix> fixes) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_report_positions',
        params: {'p_fixes': fixes.map((fix) => fix.toJson()).toList()},
      );
      return PositionReport.fromJson((data as Map).cast<String, dynamic>());
    } on PostgrestException catch (error) {
      if (error.message == 'not_authenticated') {
        throw const PositionFailure('Your session expired. Sign in again.');
      }
      if (error.message == 'team_not_found') {
        throw const PositionFailure('This account is not linked to a team.');
      }
      throw const PositionFailure('Could not report your position.');
    } catch (_) {
      throw const PositionFailure('Could not report your position.');
    }
  }
}
