import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/team_header.dart';
import 'package:player/features/auth/auth_repository.dart';
import 'package:player/main.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.fail = false});

  final bool fail;

  @override
  Future<String> resolveLoginEmail(String teamName) async {
    if (fail) throw const AuthFailure('No team with that name.');
    return 'team@example.test';
  }

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    if (fail) throw const AuthFailure('Wrong password. Try again.');
  }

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
}

void main() {
  testWidgets('team signs in and sees the home shell', (tester) async {
    await tester.pumpWidget(
      TaskOpsPlayerApp(authRepository: FakeAuthRepository()),
    );

    expect(find.text('Task Ops 5'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('team-name')), 'Blue Falcons');
    await tester.enterText(find.byKey(const Key('password')), 'secret123');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(find.text('Phase 0 scaffold'), findsOneWidget);
    expect(find.text('Blue Falcons'), findsWidgets);
  });

  testWidgets('wrong credentials show a specific error', (tester) async {
    await tester.pumpWidget(
      TaskOpsPlayerApp(authRepository: FakeAuthRepository(fail: true)),
    );

    await tester.enterText(find.byKey(const Key('team-name')), 'Ghost Team');
    await tester.enterText(find.byKey(const Key('password')), 'wrongpass');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(find.text('No team with that name.'), findsOneWidget);
    expect(find.text('Phase 0 scaffold'), findsNothing);
  });
}
