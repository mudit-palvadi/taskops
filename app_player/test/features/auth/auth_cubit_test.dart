import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/team_header.dart';
import 'package:player/features/auth/auth_cubit.dart';
import 'package:player/features/auth/auth_repository.dart';

class _FakeAuthRepository implements AuthRepository {
  int signOuts = 0;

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

void main() {
  test('sign out clears the session and returns to idle', () async {
    final repository = _FakeAuthRepository();
    final cubit = AuthCubit(repository);

    await cubit.signOut();

    expect(repository.signOuts, 1);
    expect(cubit.state, isA<AuthIdle>());
  });
}
