import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:staff/domain/staff_identity.dart';
import 'package:staff/features/admin/admin_teams_repository.dart';
import 'package:staff/features/auth/staff_auth_repository.dart';
import 'package:staff/features/home/admin_home_screen.dart';
import 'package:staff/features/home/volunteer_home_screen.dart';
import 'package:staff/staff_app.dart';

import '../../support/fake_admin_teams_client.dart';
import '../../support/fake_staff_auth_repository.dart';

Future<void> pumpApp(
  WidgetTester tester,
  FakeStaffAuthRepository repository, {
  AdminTeamsRepository? teamsRepository,
}) async {
  await tester.pumpWidget(
    StaffApp(authRepository: repository, adminTeamsRepository: teamsRepository),
  );
  await tester.pumpAndSettle();
}

Future<void> submitCredentials(
  WidgetTester tester, {
  String email = 'staff@example.com',
  String password = 'secret',
}) async {
  await tester.enterText(find.byKey(const Key('staff_email')), email);
  await tester.enterText(find.byKey(const Key('staff_password')), password);
  await tester.tap(find.byKey(const Key('staff_sign_in')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a signed-out staff member sees the login screen', (
    tester,
  ) async {
    await pumpApp(tester, FakeStaffAuthRepository());

    expect(find.text('Staff sign in'), findsOneWidget);
    expect(find.byKey(const Key('staff_email')), findsOneWidget);
    expect(find.byKey(const Key('staff_password')), findsOneWidget);
  });

  testWidgets('a volunteer signs in and sees the volunteer shell', (
    tester,
  ) async {
    final repository = FakeStaffAuthRepository(identity: volunteerIdentity);
    await pumpApp(tester, repository);

    await submitCredentials(tester, email: volunteerIdentity.email);

    expect(find.byKey(const Key('volunteer_home')), findsOneWidget);
    expect(find.text('Your staff passcode'), findsOneWidget);
    expect(find.text('Demo Station 1'), findsOneWidget);
    expect(find.text('Scan claim QR'), findsOneWidget);
    expect(find.byKey(const Key('admin_home')), findsNothing);
  });

  testWidgets('a volunteer opens the typed claim entry', (tester) async {
    final repository = FakeStaffAuthRepository(identity: volunteerIdentity);
    await pumpApp(tester, repository);
    await submitCredentials(tester, email: volunteerIdentity.email);

    final button = tester.widget<OutlinedButton>(
      find.byKey(const Key('type_claim')),
    );
    expect(button.onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('type_claim')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('claim_code')), findsOneWidget);
  });

  testWidgets('an admin signs in and sees the admin shell', (tester) async {
    final repository = FakeStaffAuthRepository(identity: adminIdentity);
    await pumpApp(tester, repository);

    await submitCredentials(tester, email: adminIdentity.email);

    expect(find.byKey(const Key('admin_home')), findsOneWidget);
    expect(find.text('Event phase'), findsOneWidget);
    expect(find.text('Volunteers'), findsOneWidget);
    expect(find.byKey(const Key('volunteer_home')), findsNothing);
  });

  testWidgets('a restored session skips the login screen', (tester) async {
    final repository = FakeStaffAuthRepository(currentIdentity: adminIdentity);
    await pumpApp(tester, repository);

    expect(find.byKey(const Key('admin_home')), findsOneWidget);
    expect(find.byKey(const Key('staff_email')), findsNothing);
  });

  testWidgets('a failed sign-in keeps the form and shows the reason', (
    tester,
  ) async {
    final repository = FakeStaffAuthRepository(
      error: const StaffAuthFailure('Wrong email or password. Try again.'),
    );
    await pumpApp(tester, repository);

    await submitCredentials(tester);

    expect(find.text('Wrong email or password. Try again.'), findsOneWidget);
    expect(find.byKey(const Key('staff_email')), findsOneWidget);
  });

  testWidgets('signing out returns to the login screen', (tester) async {
    final repository = FakeStaffAuthRepository(identity: adminIdentity);
    await pumpApp(tester, repository);
    await submitCredentials(tester, email: adminIdentity.email);

    await tester.tap(find.byKey(const Key('staff_sign_out')));
    await tester.pumpAndSettle();

    expect(find.text('Staff sign in'), findsOneWidget);
    expect(repository.signOutCalls, 1);
  });

  testWidgets('a pending sign-in disables the form', (tester) async {
    final gate = Completer<StaffIdentity>();
    final repository = FakeStaffAuthRepository(identity: adminIdentity)
      ..gate = gate;
    await pumpApp(tester, repository);

    await tester.enterText(find.byKey(const Key('staff_email')), 'staff@x.com');
    await tester.enterText(find.byKey(const Key('staff_password')), 'secret');
    await tester.tap(find.byKey(const Key('staff_sign_in')));
    await tester.pump();

    final email = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('staff_email')),
        matching: find.byType(TextField),
      ),
    );
    expect(email.enabled, isFalse);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('staff_sign_in')))
          .onPressed,
      isNull,
    );

    gate.complete(adminIdentity);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin_home')), findsOneWidget);
  });

  testWidgets('a volunteer cannot open the admin route', (tester) async {
    final repository = FakeStaffAuthRepository(identity: volunteerIdentity);
    await pumpApp(tester, repository);
    await submitCredentials(tester, email: volunteerIdentity.email);

    final context = tester.element(find.byType(VolunteerHomeScreen));
    GoRouter.of(context).go('/admin');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('volunteer_home')), findsOneWidget);
    expect(find.byKey(const Key('admin_home')), findsNothing);
  });

  testWidgets('an external sign-out returns to the login screen', (
    tester,
  ) async {
    final repository = FakeStaffAuthRepository(identity: adminIdentity);
    await pumpApp(tester, repository);
    await submitCredentials(tester, email: adminIdentity.email);

    repository.emitSignedOut();
    await tester.pumpAndSettle();

    expect(find.text('Staff sign in'), findsOneWidget);
  });

  testWidgets('an admin cannot open the volunteer route', (tester) async {
    final repository = FakeStaffAuthRepository(identity: adminIdentity);
    await pumpApp(tester, repository);
    await submitCredentials(tester, email: adminIdentity.email);

    final context = tester.element(find.byType(AdminHomeScreen));
    GoRouter.of(context).go('/volunteer');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin_home')), findsOneWidget);
    expect(find.byKey(const Key('volunteer_home')), findsNothing);
  });

  testWidgets('the teams tile opens the injected teams console', (
    tester,
  ) async {
    final repository = FakeStaffAuthRepository(identity: adminIdentity);
    final teams = AdminTeamsRepository(client: FakeAdminTeamsClient());
    await pumpApp(tester, repository, teamsRepository: teams);
    await submitCredentials(tester, email: adminIdentity.email);

    await tester.tap(find.byKey(const Key('admin_section_teams')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('teams_create')), findsOneWidget);
    expect(find.byKey(const Key('team_team-1')), findsOneWidget);
  });

  testWidgets('a volunteer cannot open the teams route', (tester) async {
    final repository = FakeStaffAuthRepository(identity: volunteerIdentity);
    await pumpApp(tester, repository);
    await submitCredentials(tester, email: volunteerIdentity.email);

    final context = tester.element(find.byType(VolunteerHomeScreen));
    GoRouter.of(context).go('/admin/teams');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('volunteer_home')), findsOneWidget);
    expect(find.byKey(const Key('teams_create')), findsNothing);
  });
}
