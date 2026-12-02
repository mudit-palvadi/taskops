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
