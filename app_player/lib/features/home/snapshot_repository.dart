import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import '../../domain/game_snapshot.dart';

class SnapshotFailure implements Exception {
  const SnapshotFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class SnapshotRepository {
  Future<GameSnapshot> fetch();
}

class SupabaseSnapshotRepository implements SnapshotRepository {
  @override
  Future<GameSnapshot> fetch() async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_event_snapshot',
        params: {'p_seq': 0},
      );
      return GameSnapshot.fromJson((data as Map).cast<String, dynamic>());
    } on PostgrestException catch (error) {
      if (error.message == 'team_not_found') {
        throw const SnapshotFailure(
          'This account is not linked to a team. Ask an organiser.',
        );
      }
      if (error.message == 'not_authenticated') {
        throw const SnapshotFailure('Your session expired. Sign in again.');
      }
      throw const SnapshotFailure('Could not load the game. Try again.');
    } catch (_) {
      throw const SnapshotFailure('Could not load the game. Try again.');
    }
  }
}
