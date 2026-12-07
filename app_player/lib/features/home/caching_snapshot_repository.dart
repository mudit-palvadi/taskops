import '../../core/cache/snapshot_cache.dart';
import '../../domain/game_snapshot.dart';
import 'snapshot_repository.dart';

/// Wraps the remote snapshot with an in-memory and persisted fallback.
///
/// A successful fetch replaces both caches atomically. Only an offline fetch
/// falls back to the last snapshot; server errors (a missing team, an expired
/// session, a malformed payload) surface instead of painting another team's
/// stale game.
///
/// The cache is scoped, so signing out and signing in as a different team
/// never reads the previous team's snapshot.
class CachingSnapshotRepository
    implements SnapshotRepository, SnapshotCacheSource {
  CachingSnapshotRepository(
    this._remote,
    this._cache, {
    String Function()? scope,
  }) : _scopeOf = scope ?? _defaultScope;

  static String _defaultScope() => 'default';

  final SnapshotRepository _remote;
  final SnapshotCache _cache;
  final String Function() _scopeOf;
  GameSnapshot? _latest;
  String? _latestScope;

  String get _scope => _scopeOf();

  @override
  GameSnapshot? get latest {
    if (_latestScope != _scope) return null;
    return _latest;
  }

  @override
  Future<GameSnapshot> fetch() async {
    final scope = _scope;
    try {
      final snapshot = await _remote.fetch();
      _latest = snapshot;
      _latestScope = scope;
      final raw = snapshot.raw;
      if (raw != null) {
        try {
          await _cache.write(scope, raw);
        } catch (_) {
          // A broken cache must not hide a fresh snapshot.
        }
      }
      return snapshot;
    } on SnapshotFailure catch (failure) {
      if (!failure.offline) rethrow;

      final latest = _latest;
      if (latest != null && _latestScope == scope) {
        return latest.copyWith(stale: true);
      }
      Map<String, dynamic>? raw;
      try {
        raw = await _cache.read(scope);
      } catch (_) {
        // Fall through to the original failure.
      }
      if (raw != null) {
        try {
          final cached = GameSnapshot.fromJson(raw);
          _latest = cached;
          _latestScope = scope;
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
    final scope = _scope;
    final latest = _latest;
    if (latest != null && _latestScope == scope) return latest;
    Map<String, dynamic>? raw;
    try {
      raw = await _cache.read(scope);
    } catch (_) {
      return null;
    }
    if (raw == null) return null;
    try {
      final cached = GameSnapshot.fromJson(raw);
      _latest = cached;
      _latestScope = scope;
      return cached;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearCached() async {
    final scopes = <String>{_scope};
    final latestScope = _latestScope;
    if (latestScope != null) scopes.add(latestScope);

    _latest = null;
    _latestScope = null;
    for (final scope in scopes) {
      try {
        await _cache.clear(scope);
      } catch (_) {
        // Sign-out already cleared the session; a cache failure is harmless.
      }
    }
  }
}
