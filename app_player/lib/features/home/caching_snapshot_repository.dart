import '../../core/cache/snapshot_cache.dart';
import '../../domain/game_snapshot.dart';
import 'snapshot_repository.dart';

/// Wraps the remote snapshot with an in-memory and persisted fallback.
///
/// A successful fetch replaces both caches atomically; a failed fetch returns
/// the last snapshot marked stale. Screens read [latest] to paint immediately
/// and then let the normal fetch update it in the background.
class CachingSnapshotRepository
    implements SnapshotRepository, SnapshotCacheSource {
  CachingSnapshotRepository(this._remote, this._cache);

  final SnapshotRepository _remote;
  final SnapshotCache _cache;
  GameSnapshot? _latest;

  @override
  GameSnapshot? get latest => _latest;

  @override
  Future<GameSnapshot> fetch() async {
    try {
      final snapshot = await _remote.fetch();
      _latest = snapshot;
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
      if (_latest != null) {
        return _latest!.copyWith(stale: true);
      }
      Map<String, dynamic>? raw;
      try {
        raw = await _cache.read();
      } catch (_) {
        // Fall through to the original failure.
      }
      if (raw != null) {
        try {
          final cached = GameSnapshot.fromJson(raw);
          _latest = cached;
          return cached.copyWith(stale: true);
        } catch (_) {
          rethrow;
        }
      }
      rethrow;
    }
  }

  @override
  Future<GameSnapshot?> readCached() async {
    if (_latest != null) return _latest;
    Map<String, dynamic>? raw;
    try {
      raw = await _cache.read();
    } catch (_) {
      return null;
    }
    if (raw == null) return null;
    try {
      final cached = GameSnapshot.fromJson(raw);
      _latest = cached;
      return cached;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearCached() async {
    _latest = null;
    try {
      await _cache.clear();
    } catch (_) {
      // Sign-out already cleared the session; a cache failure is harmless.
    }
  }
}
