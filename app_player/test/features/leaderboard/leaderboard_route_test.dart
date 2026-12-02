import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/home_cubit.dart';
import 'package:player/features/home/home_screen.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/features/leaderboard/leaderboard_screen.dart';

import '../../support/fixtures.dart';

class _FakeRepository implements SnapshotRepository {
  @override
  Future<GameSnapshot> fetch() async => buildSnapshot();
}

void main() {
  testWidgets('the home leaderboard button opens the board', (tester) async {
    final cubit = HomeCubit(_FakeRepository());
    await cubit.load();

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) =>
              BlocProvider.value(value: cubit, child: const HomeScreen()),
        ),
        GoRoute(
          path: '/leaderboard',
          builder: (context, state) =>
              const LeaderboardScreen(refreshInterval: null),
        ),
      ],
    );

    await tester.pumpWidget(
      RepositoryProvider<SnapshotRepository>.value(
        value: _FakeRepository(),
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    await tester.tap(find.byTooltip('Leaderboard'));
    await tester.pumpAndSettle();

    expect(find.text('Leaderboard'), findsOneWidget);
    expect(find.text('Blue Falcons'), findsWidgets);
    expect(find.text('430 pts'), findsOneWidget);
  });
}
