import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/home_cubit.dart';
import 'package:player/features/home/home_screen.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/features/map/map_screen.dart';

import '../../support/fixtures.dart';

class _FakeRepository implements SnapshotRepository {
  @override
  Future<GameSnapshot> fetch() async => buildSnapshot();
}

void main() {
  testWidgets('the home map button opens the map route', (tester) async {
    final cubit = HomeCubit(_FakeRepository());
    await cubit.load();

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) =>
              BlocProvider.value(value: cubit, child: const HomeScreen()),
        ),
        GoRoute(path: '/map', builder: (context, state) => const MapScreen()),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    await tester.tap(find.byTooltip('Map'));
    await tester.pumpAndSettle();

    expect(find.text('Map placeholder'), findsOneWidget);
  });
}
