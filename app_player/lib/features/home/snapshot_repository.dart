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

/// Optional snapshot-cache capability. The real repository implements it; test
/// fakes can stay fetch-only and the extension falls back to no cache.
abstract class SnapshotCacheSource {
  GameSnapshot? get latest;

  Future<GameSnapshot?> readCached();

  Future<void> clearCached();
}

extension SnapshotCacheAccess on SnapshotRepository {
  GameSnapshot? get latestCached {
    return this is SnapshotCacheSource
        ? (this as SnapshotCacheSource).latest
        : null;
  }

  Future<GameSnapshot?> readCachedSnapshot() async {
    return this is SnapshotCacheSource
        ? (this as SnapshotCacheSource).readCached()
        : null;
  }

  Future<void> clearSnapshotCache() async {
    if (this is SnapshotCacheSource) {
      await (this as SnapshotCacheSource).clearCached();
    }
  }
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
