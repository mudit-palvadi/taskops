import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:staff/domain/staff_identity.dart';
import 'package:staff/features/auth/staff_auth_cubit.dart';
import 'package:staff/features/auth/staff_auth_repository.dart';

import '../../support/fake_staff_auth_repository.dart';

void main() {
  test('restore signs in an existing staff session', () async {
    final repository = FakeStaffAuthRepository(currentIdentity: adminIdentity);
    final cubit = StaffAuthCubit(repository);
    addTearDown(cubit.close);

    await cubit.restore();

    final state = cubit.state;
    expect(state, isA<StaffSignedIn>());
    expect((state as StaffSignedIn).identity.role, adminIdentity.role);
  });

  test('restore leaves a missing session signed out', () async {
    final cubit = StaffAuthCubit(FakeStaffAuthRepository());
    addTearDown(cubit.close);

    await cubit.restore();

    expect(cubit.state, isA<StaffSignedOut>());
  });

  test('signIn publishes the staff identity', () async {
    final repository = FakeStaffAuthRepository(identity: volunteerIdentity);
    final cubit = StaffAuthCubit(repository);
    addTearDown(cubit.close);

    await cubit.signIn(email: volunteerIdentity.email, password: 'secret');

    final state = cubit.state;
    expect(state, isA<StaffSignedIn>());
    expect((state as StaffSignedIn).identity, volunteerIdentity);
  });

  test('signIn publishes a staff failure as an error state', () async {
    const failure = StaffAuthFailure('Wrong email or password. Try again.');
    final repository = FakeStaffAuthRepository(error: failure);
    final cubit = StaffAuthCubit(repository);
    addTearDown(cubit.close);

    await cubit.signIn(email: 'wrong@example.com', password: 'secret');

    final state = cubit.state;
    expect(state, isA<StaffAuthError>());
    expect((state as StaffAuthError).message, failure.message);
  });

  test('signIn hides an unexpected failure behind a generic message', () async {
    final cubit = StaffAuthCubit(
      FakeStaffAuthRepository(error: StateError('network')),
    );
    addTearDown(cubit.close);

    await cubit.signIn(email: 'staff@example.com', password: 'secret');

    final state = cubit.state;
    expect(state, isA<StaffAuthError>());
    expect((state as StaffAuthError).message, 'Could not sign in. Try again.');
  });

  test('signOut clears the session', () async {
    final repository = FakeStaffAuthRepository(identity: adminIdentity);
    final cubit = StaffAuthCubit(repository);
    addTearDown(cubit.close);
    await cubit.signIn(email: adminIdentity.email, password: 'secret');

    await cubit.signOut();

    expect(cubit.state, isA<StaffSignedOut>());
    expect(repository.signOutCalls, 1);
  });

  test('an external sign-out clears the session', () async {
    final repository = FakeStaffAuthRepository(identity: adminIdentity);
    final cubit = StaffAuthCubit(repository);
    addTearDown(cubit.close);
    await cubit.signIn(email: adminIdentity.email, password: 'secret');

    repository.emitSignedOut();
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state, isA<StaffSignedOut>());
  });

  test('an external sign-out during sign-in wins', () async {
    final gate = Completer<StaffIdentity>();
    final repository = FakeStaffAuthRepository(identity: adminIdentity)
      ..gate = gate;
    final cubit = StaffAuthCubit(repository);
    addTearDown(cubit.close);

    final pending = cubit.signIn(
      email: adminIdentity.email,
      password: 'secret',
    );
    repository.emitSignedOut();
    gate.complete(adminIdentity);
    await pending;

    expect(cubit.state, isA<StaffSignedOut>());
  });

  test('an external sign-out during restore wins', () async {
    final gate = Completer<StaffIdentity?>();
    final repository = FakeStaffAuthRepository()..currentGate = gate;
    final cubit = StaffAuthCubit(repository);
    addTearDown(cubit.close);

    final pending = cubit.restore();
    repository.emitSignedOut();
    gate.complete(adminIdentity);
    await pending;

    expect(cubit.state, isA<StaffSignedOut>());
  });

  test('a non-staff cleanup still shows its error', () async {
    const failure = StaffAuthFailure(
      'This account is not an active staff account.',
      code: 'not_staff',
    );
    final repository = FakeStaffAuthRepository(error: failure)
      ..signOutOnError = true;
    final cubit = StaffAuthCubit(repository);
    addTearDown(cubit.close);

    await cubit.signIn(email: 'team@example.com', password: 'secret');

    final state = cubit.state;
    expect(state, isA<StaffAuthError>());
    expect((state as StaffAuthError).message, contains('active staff'));
  });

  test('a second signIn while one is pending is ignored', () async {
    final gate = Completer<StaffIdentity>();
    final repository = FakeStaffAuthRepository(identity: adminIdentity)
      ..gate = gate;
    final cubit = StaffAuthCubit(repository);
    addTearDown(cubit.close);

    final first = cubit.signIn(email: adminIdentity.email, password: 'secret');
    final second = cubit.signIn(email: adminIdentity.email, password: 'secret');
    expect(repository.signInCalls, 1);

    gate.complete(adminIdentity);
    await first;
    await second;

    expect(cubit.state, isA<StaffSignedIn>());
  });

  test('a sign-in that finishes after close does not emit', () async {
    final gate = Completer<StaffIdentity>();
    final repository = FakeStaffAuthRepository(identity: adminIdentity)
      ..gate = gate;
    final cubit = StaffAuthCubit(repository);

    final pending = cubit.signIn(
      email: adminIdentity.email,
      password: 'secret',
    );
    await cubit.close();
    gate.complete(adminIdentity);

    await expectLater(pending, completes);
  });
}
