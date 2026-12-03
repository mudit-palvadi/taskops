import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/team_header.dart';
import 'package:player/features/auth/auth_cubit.dart';
import 'package:player/features/auth/auth_repository.dart';

class _FakeAuthRepository implements AuthRepository {
  int signOuts = 0;
  bool signedIn = false;
  String? failureCode;
  Completer<TeamHeader>? teamGate;

  @override
  bool get hasSession => signedIn;

  @override
  Future<String> resolveLoginEmail(String teamName) async => 'team@test';

  @override
  Future<void> signIn({required String email, required String password}) async {
    signedIn = true;
  }

  @override
  Future<TeamHeader> fetchTeam() async {
    final gate = teamGate;
    if (gate != null) return gate.future;
    if (failureCode != null) {
      throw AuthFailure('Could not load your team.', code: failureCode);
    }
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
    signedIn = false;
  }
}

void main() {
  test('sign out clears the session and returns to idle', () async {
    final repository = _FakeAuthRepository();
    final cubit = AuthCubit(repository);

    await cubit.signOut();

    expect(repository.signOuts, 1);
    expect(cubit.state, isA<AuthIdle>());
  });

  test('restore leaves a missing session signed out', () async {
    final cubit = AuthCubit(_FakeAuthRepository());

    await cubit.restore();

    expect(cubit.state, isA<AuthIdle>());
  });

  test('restore authenticates a persisted session', () async {
    final repository = _FakeAuthRepository()..signedIn = true;
    final cubit = AuthCubit(repository);

    await cubit.restore();

    final state = cubit.state;
    expect(state, isA<AuthAuthenticated>());
    expect((state as AuthAuthenticated).team.name, 'Blue Falcons');
  });

  test('restore clears a removed team', () async {
    final repository = _FakeAuthRepository()
      ..signedIn = true
      ..failureCode = 'team_not_found';
    final cubit = AuthCubit(repository);

    await cubit.restore();

    expect(cubit.state, isA<AuthIdle>());
    expect(repository.signOuts, 1);
  });

  test('restore keeps the session on a network failure', () async {
    final repository = _FakeAuthRepository()
      ..signedIn = true
      ..failureCode = 'network';
    final cubit = AuthCubit(repository);

    await cubit.restore();

    expect(cubit.state, isA<AuthError>());
    expect(repository.signOuts, 0);
    expect(repository.signedIn, true);
  });

  test('restore shows the restoring state while fetching the team', () async {
    final gate = Completer<TeamHeader>();
    final repository = _FakeAuthRepository()
      ..signedIn = true
      ..teamGate = gate;
    final cubit = AuthCubit(repository);

    final pending = cubit.restore();
    expect(cubit.state, isA<AuthRestoring>());

    gate.complete(
      const TeamHeader(
        id: 'team-1',
        name: 'Blue Falcons',
        color: '#3FA9F5',
        points: 0,
        energy: 0,
        isImposter: false,
      ),
    );
    await pending;

    expect(cubit.state, isA<AuthAuthenticated>());
  });
}
