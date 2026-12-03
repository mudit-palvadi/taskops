import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:player/core/cache/snapshot_cache.dart';
import 'package:player/domain/team_header.dart';
import 'package:player/features/auth/auth_cubit.dart';
import 'package:player/features/auth/auth_repository.dart';
import 'package:player/features/settings/settings_screen.dart';
import 'package:player/ui/theme.dart';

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

class _FakeCache implements SnapshotCache {
  int clears = 0;

  @override
  Future<Map<String, dynamic>?> read() async => null;

  @override
  Future<void> write(Map<String, dynamic> data) async {}

  @override
  Future<void> clear() async {
    clears += 1;
  }
}

void main() {
  testWidgets('sign out returns to the login route', (tester) async {
    final repository = _FakeAuthRepository();
    final cubit = AuthCubit(repository);
    final cache = _FakeCache();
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
      RepositoryProvider<SnapshotCache>.value(
        value: cache,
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
    expect(cache.clears, 1);
    expect(find.text('login'), findsOneWidget);
  });
}
