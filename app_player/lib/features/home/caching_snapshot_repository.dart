import '../../core/cache/snapshot_cache.dart';
import '../../domain/game_snapshot.dart';
import 'snapshot_repository.dart';

/// Wraps the remote snapshot with a local fallback.
///
/// A successful fetch replaces the cache atomically; a failed fetch returns the
/// last snapshot marked stale, or rethrows when there is nothing cached.
class CachingSnapshotRepository implements SnapshotRepository {
  CachingSnapshotRepository(this._remote, this._cache);

  final SnapshotRepository _remote;
  final SnapshotCache _cache;

  @override
  Future<GameSnapshot> fetch() async {
    try {
      final snapshot = await _remote.fetch();
      final raw = snapshot.raw;
      if (raw != null) {
        try {
          await _cache.write(raw);
        } catch (_) {
          // A broken cache must not hide a fresh snapshot.
        }
      }
      return snapshot;
    } on SnapshotFailure {
      Map<String, dynamic>? raw;
      try {
        raw = await _cache.read();
      } catch (_) {
        // Fall through to the original failure.
      }
      if (raw != null) {
        return GameSnapshot.fromJson(raw).copyWith(stale: true);
      }
      rethrow;
    }
  }
}
