import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/cache/snapshot_cache.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/caching_snapshot_repository.dart';
import 'package:player/features/home/snapshot_repository.dart';

import '../../support/fixtures.dart';

class _Remote implements SnapshotRepository {
  _Remote({this.failure});

  final String? failure;

  @override
  Future<GameSnapshot> fetch() async {
    if (failure != null) throw SnapshotFailure(failure!);
    return GameSnapshot.fromJson(snapshotJson());
  }
}

class _Cache implements SnapshotCache {
  Map<String, dynamic>? data;
  bool failWrite = false;
  int writes = 0;

  @override
  Future<Map<String, dynamic>?> read() async => data;

  @override
  Future<void> write(Map<String, dynamic> value) async {
    writes += 1;
    if (failWrite) throw StateError('cache unavailable');
    data = value;
  }

  @override
  Future<void> clear() async {
    data = null;
  }
}

void main() {
  test('a successful fetch replaces the cache', () async {
    final cache = _Cache();
    final repository = CachingSnapshotRepository(_Remote(), cache);

    final snapshot = await repository.fetch();

    expect(snapshot.stale, isFalse);
    expect(cache.data, isNotNull);
    expect(cache.writes, 1);
    expect(repository.latest, same(snapshot));
  });

  test('readCached loads the persisted snapshot once', () async {
    final cache = _Cache()..data = snapshotJson();
    final repository = CachingSnapshotRepository(_Remote(), cache);

    final first = await repository.readCached();
    final second = await repository.readCached();

    expect(first, isNotNull);
    expect(first!.team.name, 'Blue Falcons');
    expect(second, same(first));
    expect(repository.latest, same(first));
  });

  test(
    'an offline fetch after a cached read uses the latest memory copy',
    () async {
      final cache = _Cache()..data = snapshotJson();
      final repository = CachingSnapshotRepository(
        _Remote(failure: 'offline'),
        cache,
      );

      await repository.readCached();
      final snapshot = await repository.fetch();

      expect(snapshot.stale, isTrue);
      expect(snapshot.team.name, 'Blue Falcons');
    },
  );

  test('clearCached drops the memory and persisted copies', () async {
    final cache = _Cache();
    final repository = CachingSnapshotRepository(_Remote(), cache);
    await repository.fetch();
    expect(repository.latest, isNotNull);

    await repository.clearCached();

    expect(repository.latest, isNull);
    expect(cache.data, isNull);
  });

  test('an offline fetch returns the cached snapshot as stale', () async {
    final cache = _Cache()..data = snapshotJson();
    final repository = CachingSnapshotRepository(
      _Remote(failure: 'offline'),
      cache,
    );

    final snapshot = await repository.fetch();

    expect(snapshot.stale, isTrue);
    expect(snapshot.team.name, 'Blue Falcons');
  });

  test('an offline fetch without a cache rethrows', () async {
    final repository = CachingSnapshotRepository(
      _Remote(failure: 'offline'),
      _Cache(),
    );

    expect(repository.fetch, throwsA(isA<SnapshotFailure>()));
  });

  test('a cache write failure does not hide the fresh snapshot', () async {
    final cache = _Cache()..failWrite = true;
    final repository = CachingSnapshotRepository(_Remote(), cache);

    final snapshot = await repository.fetch();

    expect(snapshot.stale, isFalse);
    expect(snapshot.team.name, 'Blue Falcons');
  });
}
