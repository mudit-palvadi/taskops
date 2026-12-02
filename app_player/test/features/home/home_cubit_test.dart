import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/home_cubit.dart';
import 'package:player/features/home/snapshot_repository.dart';

import '../../support/fixtures.dart';

class FakeSnapshotRepository implements SnapshotRepository {
  FakeSnapshotRepository({this.failure});

  final String? failure;

  @override
  Future<GameSnapshot> fetch() async {
    if (failure != null) throw SnapshotFailure(failure!);
    return buildSnapshot();
  }
}

void main() {
  test('loads the snapshot after loading', () async {
    final cubit = HomeCubit(FakeSnapshotRepository());

    expectLater(
      cubit.stream,
      emitsInOrder([isA<HomeLoading>(), isA<HomeReady>()]),
    );

    await cubit.load();
    expect(cubit.state, isA<HomeReady>());
  });

  test('turns a repository failure into an error state', () async {
    final cubit = HomeCubit(FakeSnapshotRepository(failure: 'No connection'));

    await cubit.load();

    expect(cubit.state, isA<HomeError>());
    expect((cubit.state as HomeError).message, 'No connection');
  });
}
