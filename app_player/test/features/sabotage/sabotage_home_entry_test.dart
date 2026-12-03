import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/home_cubit.dart';
import 'package:player/features/home/home_screen.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/ui/theme.dart';

import '../../support/fixtures.dart';

class _FakeSnapshots implements SnapshotRepository {
  _FakeSnapshots(this.json);

  final Map<String, dynamic> json;
  int fetches = 0;

  @override
  Future<GameSnapshot> fetch() async {
    fetches += 1;
    return GameSnapshot.fromJson(json);
  }
}

Map<String, dynamic> _teamJson({required bool imposter, Object? sabotage}) {
  final json = snapshotJson();
  final team = json['team'] as Map;
  team['is_imposter'] = imposter;
  team['sabotage'] = sabotage;
  return json;
}

Future<_FakeSnapshots> _pumpHome(
  WidgetTester tester, {
  required bool imposter,
  Object? sabotage,
}) async {
  final snapshots = _FakeSnapshots(
    _teamJson(imposter: imposter, sabotage: sabotage),
  );
  final cubit = HomeCubit(snapshots);
  await cubit.load();

  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) =>
            BlocProvider.value(value: cubit, child: const HomeScreen()),
      ),
      GoRoute(
        path: '/sabotage',
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('Sabotage')),
          body: const Center(child: Text('Sabotage route')),
        ),
      ),
    ],
  );

  await tester.pumpWidget(
    MaterialApp.router(theme: buildAppTheme(), routerConfig: router),
  );
  await tester.pumpAndSettle();
  return snapshots;
}

void main() {
  testWidgets('the imposter entry opens sabotage and refreshes on return', (
    tester,
  ) async {
    final snapshots = await _pumpHome(tester, imposter: true);

    expect(find.text('Imposter power'), findsOneWidget);
    expect(find.text('Available · block 1–3 zones'), findsOneWidget);

    await tester.tap(find.text('Imposter power'));
    await tester.pumpAndSettle();

    expect(find.text('Sabotage route'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Riddle in progress'), findsOneWidget);
    expect(snapshots.fetches, 2);
  });

  testWidgets('a used power is shown on the home entry', (tester) async {
    await _pumpHome(
      tester,
      imposter: true,
      sabotage: {
        'id': 'sb1',
        'kind': 'zone_lockout',
        'state': 'active',
        'ends_at': '2026-12-02T09:10:00Z',
      },
    );

    expect(find.text('Zone block active · view status'), findsOneWidget);
  });

  testWidgets('a used reactor is shown on the home entry', (tester) async {
    await _pumpHome(
      tester,
      imposter: true,
      sabotage: {
        'id': 'sb2',
        'kind': 'reactor',
        'state': 'active',
        'ends_at': '2026-12-02T09:10:00Z',
      },
    );

    expect(find.text('Reactor meltdown active · view status'), findsOneWidget);
  });

  testWidgets('teams that are not imposter do not see the entry', (
    tester,
  ) async {
    await _pumpHome(tester, imposter: false);

    expect(find.text('Imposter power'), findsNothing);
  });
}
