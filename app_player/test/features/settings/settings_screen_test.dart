import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/domain/team_header.dart';
import 'package:player/features/auth/auth_cubit.dart';
import 'package:player/features/auth/auth_repository.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/features/settings/settings_screen.dart';
import 'package:player/ui/theme.dart';

import '../../support/fixtures.dart';

class _FakeAuthRepository implements AuthRepository {
  int signOuts = 0;

  @override
  bool get hasSession => false;

  @override
  Future<String> resolveLoginEmail(String teamName) async => 'team@test';

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {}

  @override
  Future<TeamHeader> fetchTeam() async {
    return const TeamHeader(
      id: 'team-1',
      name: 'Blue Falcons',
      color: '#3FA9F5',
      points: 0,
      energy: 0,
      isImposter: false,
    );
  }

  @override
  Future<void> signOut() async {
    signOuts += 1;
  }
}

class _FakeSnapshots implements SnapshotRepository, SnapshotCacheSource {
  _FakeSnapshots({this.latest});

  int clears = 0;

  @override
  final GameSnapshot? latest;

  @override
  Future<GameSnapshot?> readCached() async => null;

  @override
  Future<void> clearCached() async {
    clears += 1;
  }

  @override
  Future<GameSnapshot> fetch() async => buildSnapshot();
}

Future<void> _pump(
  WidgetTester tester,
  _FakeSnapshots snapshots,
  AuthCubit cubit,
) {
  final router = GoRouter(
    initialLocation: '/settings',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(body: Text('login')),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
    ],
  );
  return tester.pumpWidget(
    RepositoryProvider<SnapshotRepository>.value(
      value: snapshots,
      child: BlocProvider<AuthCubit>.value(
        value: cubit,
        child: MaterialApp.router(theme: buildAppTheme(), routerConfig: router),
      ),
    ),
  );
}

void main() {
  testWidgets('shows the team details from the last snapshot', (tester) async {
    final json = snapshotJson();
    (json['team'] as Map)['is_imposter'] = true;
    await _pump(
      tester,
      _FakeSnapshots(latest: GameSnapshot.fromJson(json)),
      AuthCubit(_FakeAuthRepository()),
    );

    expect(find.text('Blue Falcons'), findsOneWidget);
    expect(find.text('IMPOSTER'), findsOneWidget);
    expect(find.text('430'), findsOneWidget);
    expect(find.text('120'), findsOneWidget);
    expect(find.text('#1'), findsOneWidget);
  });

  testWidgets('sign out returns to the login route', (tester) async {
    final repository = _FakeAuthRepository();
    final cubit = AuthCubit(repository);
    final snapshots = _FakeSnapshots();
    final router = GoRouter(
      initialLocation: '/settings',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('login')),
        ),
        GoRoute(
          path: '/settings',
          builder: (context, state) => const SettingsScreen(),
        ),
      ],
    );

    await tester.pumpWidget(
      RepositoryProvider<SnapshotRepository>.value(
        value: snapshots,
        child: BlocProvider<AuthCubit>.value(
          value: cubit,
          child: MaterialApp.router(
            theme: buildAppTheme(),
            routerConfig: router,
          ),
        ),
      ),
    );

    expect(find.text('Settings'), findsOneWidget);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(repository.signOuts, 1);
    expect(snapshots.clears, 1);
    expect(find.text('login'), findsOneWidget);
  });
}
