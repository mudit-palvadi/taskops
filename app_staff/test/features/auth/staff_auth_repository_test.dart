import 'package:flutter_test/flutter_test.dart';
import 'package:staff/domain/staff_identity.dart';
import 'package:staff/features/auth/staff_auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

User _user({
  String? email = 'admin@taskops.com',
  Map<String, dynamic> appMetadata = const {'role': 'admin'},
  Map<String, dynamic> userMetadata = const {},
}) {
  return User(
    id: 'user-1',
    appMetadata: appMetadata,
    userMetadata: userMetadata,
    aud: 'authenticated',
    createdAt: '2026-12-02T00:00:00Z',
    email: email,
  );
}

class FakeStaffAuthClient implements StaffAuthClient {
  FakeStaffAuthClient({this.currentUser, this.response, this.error});

  @override
  User? currentUser;
  AuthResponse? response;
  Object? error;

  int signOutCalls = 0;

  @override
  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final failure = error;
    if (failure != null) throw failure;
    return response ?? AuthResponse(user: currentUser);
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    currentUser = null;
  }
}

void main() {
  test('current returns the signed-in staff identity', () async {
    final client = FakeStaffAuthClient(
      currentUser: _user(userMetadata: const {'display_name': 'Admin'}),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    final identity = await repository.current();

    expect(identity, isNotNull);
    expect(identity!.role, StaffRole.admin);
    expect(identity.displayName, 'Admin');
  });

  test('current leaves no session for a non-staff account', () async {
    final client = FakeStaffAuthClient(
      currentUser: _user(appMetadata: const {'role': 'team'}),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    final identity = await repository.current();

    expect(identity, isNull);
    expect(client.signOutCalls, 1);
  });

  test('current reports no session without a current user', () async {
    final client = FakeStaffAuthClient();
    final repository = SupabaseStaffAuthRepository(client: client);

    expect(await repository.current(), isNull);
    expect(client.signOutCalls, 0);
  });

  test('signIn returns the role from the auth metadata', () async {
    final client = FakeStaffAuthClient(
      response: AuthResponse(
        user: _user(
          email: 'demo-volunteer@taskops.example',
          appMetadata: const {'role': 'volunteer'},
        ),
      ),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    final identity = await repository.signIn(
      email: 'demo-volunteer@taskops.example',
      password: 'secret',
    );

    expect(identity.role, StaffRole.volunteer);
    expect(identity.email, 'demo-volunteer@taskops.example');
  });

  test('signIn clears and refuses a non-staff account', () async {
    final client = FakeStaffAuthClient(
      response: AuthResponse(user: _user(appMetadata: const {'role': 'team'})),
    );
    final repository = SupabaseStaffAuthRepository(client: client);

    await expectLater(
      repository.signIn(email: 'team@example.com', password: 'secret'),
      throwsA(
        isA<StaffAuthFailure>().having(
          (error) => error.message,
          'message',
          contains('not a staff account'),
        ),
      ),
    );
    expect(client.signOutCalls, 1);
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
}
