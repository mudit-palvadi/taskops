import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import '../../domain/game_snapshot.dart';

class SnapshotFailure implements Exception {
  const SnapshotFailure(this.message, {this.offline = false});

  final String message;

  /// True only for transport failures. The cache may answer these; a server
  /// rejection (missing team, expired session) must reach the user.
  final bool offline;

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
  static const _offlineMessage =
      'You are offline. Showing the last known game.';
  static const _failedMessage = 'Could not load the game. Try again.';

  @override
  Future<GameSnapshot> fetch() async {
    final dynamic data;
    try {
      data = await supabaseClient.rpc(
        'rpc_event_snapshot',
        params: {'p_seq': 0},
      );
    } on PostgrestException catch (error) {
      if (error.message == 'team_not_found') {
        throw const SnapshotFailure(
          'This account is not linked to a team. Ask an organiser.',
        );
      }
      if (error.message == 'not_authenticated') {
        throw const SnapshotFailure('Your session expired. Sign in again.');
      }
      throw const SnapshotFailure(_failedMessage);
    } on SocketException catch (_) {
      throw const SnapshotFailure(_offlineMessage, offline: true);
    } on TimeoutException catch (_) {
      throw const SnapshotFailure(_offlineMessage, offline: true);
    } on Exception catch (_) {
      // The RPC layer only throws transport exceptions outside Postgrest.
      throw const SnapshotFailure(_offlineMessage, offline: true);
    }

    try {
      return GameSnapshot.fromJson((data as Map).cast<String, dynamic>());
    } catch (_) {
      throw const SnapshotFailure(_failedMessage);
    }
  }
}
