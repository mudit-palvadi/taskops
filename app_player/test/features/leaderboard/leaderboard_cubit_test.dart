import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/features/leaderboard/leaderboard_cubit.dart';

import '../../support/fixtures.dart';

class _FakeRepository implements SnapshotRepository, SnapshotCacheSource {
  bool fail = false;
  int fetches = 0;
  GameSnapshot? cached;

  @override
  GameSnapshot? get latest => cached;

  @override
  Future<GameSnapshot?> readCached() async => cached;

  @override
  Future<void> clearCached() async {}

  @override
  Future<GameSnapshot> fetch() async {
    fetches += 1;
    if (fail) throw const SnapshotFailure('offline');
    return buildSnapshot();
  }
}

void main() {
  test('load publishes the board', () async {
    final repository = _FakeRepository();
    final cubit = LeaderboardCubit(repository);

    await cubit.load();

    expect(cubit.state, isA<LeaderboardReady>());
    final ready = cubit.state as LeaderboardReady;
    expect(ready.snapshot.leaderboard.top.single.name, 'Blue Falcons');
  });

  test('a failed load becomes an error', () async {
    final repository = _FakeRepository()..fail = true;
    final cubit = LeaderboardCubit(repository);

    await cubit.load();

    expect(cubit.state, isA<LeaderboardError>());
    expect((cubit.state as LeaderboardError).message, 'offline');
  });

  test('a failed refresh keeps the last board', () async {
    final repository = _FakeRepository();
    final cubit = LeaderboardCubit(repository);
    await cubit.load();

    repository.fail = true;
    await cubit.refresh();

    expect(cubit.state, isA<LeaderboardReady>());
    expect((cubit.state as LeaderboardReady).snapshot.team.points, 430);
  });

  test('a cached board stays visible when the refresh fails', () async {
    final repository = _FakeRepository()
      ..cached = buildSnapshot()
      ..fail = true;
    final cubit = LeaderboardCubit(repository);

    await cubit.load();

    expect(cubit.state, isA<LeaderboardReady>());
    expect((cubit.state as LeaderboardReady).snapshot.team.points, 430);
  });
}
