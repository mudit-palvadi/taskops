import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:staff/domain/staff_identity.dart';
import 'package:staff/features/auth/staff_auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

User _user({
  String? email = 'admin@taskops.com',
  Map<String, dynamic> appMetadata = const {'role': 'admin'},
}) {
  return User(
    id: 'user-1',
    appMetadata: appMetadata,
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-12-02T00:00:00Z',
    email: email,
  );
}

Map<String, dynamic> _profile({
  String staffId = 'staff-1',
  String role = 'admin',
  String displayName = 'Admin',
  String? stationId,
  String? stationName,
}) {
  return {
    'staff_id': staffId,
    'role': role,
    'display_name': displayName,
    'station_id': stationId,
    'station_name': stationName,
  };
}

class FakeStaffAuthClient implements StaffAuthClient {
  FakeStaffAuthClient({
    this.currentUser,
    this.response,
    this.error,
    this.profile,
    this.profileError,
  });

  @override
  User? currentUser;
  AuthResponse? response;
  Object? error;
  Map<String, dynamic>? profile;
  Object? profileError;

  final _signedOut = StreamController<void>.broadcast();

  int signOutCalls = 0;

  @override
  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final failure = error;
    if (failure != null) throw failure;
    final auth = response ?? AuthResponse(user: currentUser);
    currentUser = auth.user;
    return auth;
  }

  @override
  Future<Map<String, dynamic>> fetchStaffProfile() async {
    final failure = profileError;
    if (failure != null) throw failure;
    return profile ?? _profile();
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    currentUser = null;
  }

  @override
  Stream<void> get signedOut => _signedOut.stream;

  void emitSignedOut() => _signedOut.add(null);
}

void main() {
  test('current returns the signed-in staff identity', () async {
    final client = FakeStaffAuthClient(
      currentUser: _user(),
      profile: _profile(displayName: 'Admin'),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    final identity = await repository.current();

    expect(identity, isNotNull);
    expect(identity!.staffId, 'staff-1');
    expect(identity.role, StaffRole.admin);
    expect(identity.displayName, 'Admin');
    expect(identity.stationName, isNull);
  });

  test('current loads the volunteer station from the staff profile', () async {
    final client = FakeStaffAuthClient(
      currentUser: _user(email: 'vol@taskops.example'),
      profile: _profile(
        staffId: 'staff-vol',
        role: 'volunteer',
        displayName: 'Volunteer',
        stationId: 'station-1',
        stationName: 'Station A1',
      ),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    final identity = await repository.current();

    expect(identity!.role, StaffRole.volunteer);
    expect(identity.stationId, 'station-1');
    expect(identity.stationName, 'Station A1');
  });

  test('current leaves no session for a non-staff account', () async {
    final client = FakeStaffAuthClient(
      currentUser: _user(appMetadata: const {'role': 'team'}),
      profileError: const PostgrestException(message: 'not_staff'),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    final identity = await repository.current();

    expect(identity, isNull);
    expect(client.signOutCalls, 1);
  });

  test('current keeps the session when the profile is unavailable', () async {
    final client = FakeStaffAuthClient(
      currentUser: _user(),
      profileError: const PostgrestException(message: 'network'),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    await expectLater(
      repository.current(),
      throwsA(
        isA<StaffAuthFailure>().having(
          (error) => error.code,
          'code',
          'profile_unavailable',
        ),
      ),
    );
    expect(client.signOutCalls, 0);
    expect(client.currentUser, isNotNull);
  });

  test('current reports no session without a current user', () async {
    final client = FakeStaffAuthClient();
    final repository = SupabaseStaffAuthRepository(client: client);

    expect(await repository.current(), isNull);
    expect(client.signOutCalls, 0);
  });

  test('signIn returns the role and station from the staff profile', () async {
    final client = FakeStaffAuthClient(
      response: AuthResponse(user: _user(email: 'vol@taskops.example')),
      profile: _profile(
        staffId: 'staff-vol',
        role: 'volunteer',
        displayName: 'Volunteer',
        stationId: 'station-1',
        stationName: 'Station A1',
      ),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    final identity = await repository.signIn(
      email: 'vol@taskops.example',
      password: 'secret',
    );

    expect(identity.role, StaffRole.volunteer);
    expect(identity.email, 'vol@taskops.example');
    expect(identity.stationName, 'Station A1');
  });

  test('signIn clears and refuses a non-staff account', () async {
    final client = FakeStaffAuthClient(
      response: AuthResponse(user: _user(appMetadata: const {'role': 'team'})),
      profileError: const PostgrestException(message: 'not_staff'),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    await expectLater(
      repository.signIn(email: 'team@example.com', password: 'secret'),
      throwsA(
        isA<StaffAuthFailure>()
            .having(
              (error) => error.message,
              'message',
              contains('active staff account'),
            )
            .having((error) => error.code, 'code', 'not_staff'),
      ),
    );
    expect(client.signOutCalls, 1);
  });

  test('signIn reports a profile load failure', () async {
    final client = FakeStaffAuthClient(
      response: AuthResponse(user: _user()),
      profileError: const PostgrestException(message: 'network'),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    await expectLater(
      repository.signIn(email: 'staff@example.com', password: 'secret'),
      throwsA(
        isA<StaffAuthFailure>()
            .having(
              (error) => error.message,
              'message',
              contains('staff profile'),
            )
            .having((error) => error.code, 'code', 'profile_unavailable'),
      ),
    );
    expect(client.signOutCalls, 0);
    expect(client.currentUser, isNotNull);
  });

  test('signIn keeps the session on a generic profile error', () async {
    final client = FakeStaffAuthClient(
      response: AuthResponse(user: _user()),
      profileError: StateError('socket'),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    await expectLater(
      repository.signIn(email: 'staff@example.com', password: 'secret'),
      throwsA(isA<StaffAuthFailure>()),
    );
    expect(client.signOutCalls, 0);
    expect(client.currentUser, isNotNull);
  });

  test('signIn maps invalid credentials to a specific message', () async {
    final client = FakeStaffAuthClient(
      error: const AuthException(
        'Invalid login credentials',
        code: 'invalid_credentials',
      ),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    await expectLater(
      repository.signIn(email: 'staff@example.com', password: 'wrong'),
      throwsA(
        isA<StaffAuthFailure>().having(
          (error) => error.message,
          'message',
          contains('Wrong email or password'),
        ),
      ),
    );
  });

  test('signIn maps a network failure to a connection message', () async {
    final client = FakeStaffAuthClient(error: AuthRetryableFetchException());
    final repository = SupabaseStaffAuthRepository(client: client);

    await expectLater(
      repository.signIn(email: 'staff@example.com', password: 'secret'),
      throwsA(
        isA<StaffAuthFailure>().having(
          (error) => error.message,
          'message',
          contains('Could not reach the server'),
        ),
      ),
    );
  });

  test('signIn maps an unknown auth failure to a generic message', () async {
    final client = FakeStaffAuthClient(
      error: const AuthException('Something else', code: 'unexpected'),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    await expectLater(
      repository.signIn(email: 'staff@example.com', password: 'secret'),
      throwsA(
        isA<StaffAuthFailure>().having(
          (error) => error.message,
          'message',
          'Could not sign in. Try again.',
        ),
      ),
    );
  });

  test('signOut delegates to the auth client', () async {
    final client = FakeStaffAuthClient(currentUser: _user());
    final repository = SupabaseStaffAuthRepository(client: client);

    await repository.signOut();

    expect(client.signOutCalls, 1);
    expect(client.currentUser, isNull);
  });

  test('signedOut delegates to the auth client', () async {
    final client = FakeStaffAuthClient();
    final repository = SupabaseStaffAuthRepository(client: client);
    final events = <void>[];
    final subscription = repository.signedOut.listen(events.add);
    addTearDown(subscription.cancel);

    client.emitSignedOut();
    await Future<void>.delayed(Duration.zero);

    expect(events, hasLength(1));
  });
}
