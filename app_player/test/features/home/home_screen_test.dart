import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/home_cubit.dart';
import 'package:player/features/home/home_screen.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/ui/theme.dart';

import '../../support/fixtures.dart';

class _FakeRepository implements SnapshotRepository {
  _FakeRepository({this.failure});

  final String? failure;

  @override
  Future<GameSnapshot> fetch() async {
    if (failure != null) throw SnapshotFailure(failure!);
    return buildSnapshot();
  }
}

void main() {
  testWidgets('renders the team, active riddle, paused riddle, and zones', (
    tester,
  ) async {
    final cubit = HomeCubit(_FakeRepository());
    await cubit.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: BlocProvider.value(value: cubit, child: const HomeScreen()),
      ),
    );

    expect(find.text('Blue Falcons'), findsOneWidget);
    expect(find.text('Riddle in progress'), findsOneWidget);
    expect(find.text('Find the red door.'), findsWidgets);
    expect(find.text('Paused riddles'), findsOneWidget);
    expect(find.text('Find the blue door.'), findsWidgets);
    expect(find.text('Zone A1'), findsOneWidget);
    expect(find.text('Zone A2'), findsOneWidget);
    expect(find.text('Gate'), findsOneWidget);
  });

  testWidgets('shows an error with retry', (tester) async {
    final cubit = HomeCubit(_FakeRepository(failure: 'No connection'));
    await cubit.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: BlocProvider.value(value: cubit, child: const HomeScreen()),
      ),
    );

    expect(find.text('No connection'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
