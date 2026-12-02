import 'dart:async';

import 'package:staff/domain/staff_identity.dart';
import 'package:staff/features/auth/staff_auth_repository.dart';

const adminIdentity = StaffIdentity(
  email: 'admin@taskops.com',
  role: StaffRole.admin,
  displayName: 'Admin',
);

const volunteerIdentity = StaffIdentity(
  email: 'demo-volunteer@taskops.example',
  role: StaffRole.volunteer,
  displayName: 'Demo Volunteer',
);

class FakeStaffAuthRepository implements StaffAuthRepository {
  FakeStaffAuthRepository({this.currentIdentity, this.identity, this.error});

  StaffIdentity? currentIdentity;
  StaffIdentity? identity;
  Object? error;

  /// When set, sign-in waits for the test to complete it.
  Completer<StaffIdentity>? gate;

  int signInCalls = 0;
  int signOutCalls = 0;

  @override
  Future<StaffIdentity?> current() async => currentIdentity;

  @override
  Future<StaffIdentity> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    final pending = gate;
    if (pending != null) return pending.future;

    final failure = error;
    if (failure != null) throw failure;
    return identity!;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }
}
