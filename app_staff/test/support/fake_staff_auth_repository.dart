import 'dart:async';

import 'package:staff/domain/staff_identity.dart';
import 'package:staff/features/auth/staff_auth_repository.dart';

const adminIdentity = StaffIdentity(
  staffId: 'staff-admin',
  email: 'admin@taskops.com',
  role: StaffRole.admin,
  displayName: 'Admin',
);

const volunteerIdentity = StaffIdentity(
  staffId: 'staff-volunteer',
  email: 'demo-volunteer@taskops.example',
  role: StaffRole.volunteer,
  displayName: 'Demo Volunteer',
  stationId: 'station-1',
  stationName: 'Demo Station 1',
);

class FakeStaffAuthRepository implements StaffAuthRepository {
  FakeStaffAuthRepository({this.currentIdentity, this.identity, this.error});

  StaffIdentity? currentIdentity;
  StaffIdentity? identity;
  Object? error;

  /// When set, sign-in waits for the test to complete it.
  Completer<StaffIdentity>? gate;

  /// When set, restore waits for the test to complete it.
  Completer<StaffIdentity?>? currentGate;

  /// When true, a sign-in error also emits an external signed-out event,
  /// matching the repository's non-staff/profile cleanup.
  bool signOutOnError = false;

  final _signedOut = StreamController<void>.broadcast();

  int signInCalls = 0;
  int signOutCalls = 0;

  @override
  Future<StaffIdentity?> current() async {
    final pending = currentGate;
    if (pending != null) return pending.future;
    return currentIdentity;
  }

  @override
  Future<StaffIdentity> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    final pending = gate;
    if (pending != null) return pending.future;

    final failure = error;
    if (failure != null) {
      if (signOutOnError) _signedOut.add(null);
      throw failure;
    }
    return identity!;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }

  @override
  Stream<void> get signedOut => _signedOut.stream;

  void emitSignedOut() => _signedOut.add(null);
}
