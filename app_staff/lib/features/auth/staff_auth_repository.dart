import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import '../../domain/staff_identity.dart';

class StaffAuthFailure implements Exception {
  const StaffAuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class StaffAuthRepository {
  Future<StaffIdentity?> current();

  Future<StaffIdentity> signIn({
    required String email,
    required String password,
  });

  Future<void> signOut();
}

/// The slice of Supabase Auth the staff repository uses. Kept narrow so the
/// role and cleanup rules can be tested without a live project.
abstract class StaffAuthClient {
  User? get currentUser;

  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  });

  Future<void> signOut();
}

class SupabaseStaffAuthClient implements StaffAuthClient {
  SupabaseClient get _client => supabaseClient;

  @override
  User? get currentUser => _client.auth.currentUser;

  @override
  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(email: email, password: password);
  }

  @override
  Future<void> signOut() => _client.auth.signOut();
}

class SupabaseStaffAuthRepository implements StaffAuthRepository {
  SupabaseStaffAuthRepository({StaffAuthClient? client})
    : _client = client ?? SupabaseStaffAuthClient();

  final StaffAuthClient _client;

  @override
  Future<StaffIdentity?> current() async {
    final user = _client.currentUser;
    if (user == null) return null;

    final identity = _identityFor(user);
    if (identity == null) {
      // A team account on the staff surface must not leave a hidden session
      // behind; the next sign-in starts clean.
      await _clearSession();
    }
    return identity;
  }

  @override
  Future<StaffIdentity> signIn({
    required String email,
    required String password,
  }) async {
    final AuthResponse response;
    try {
      response = await _client.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (error) {
      throw _failureFor(error);
    }

    final user = response.user;
    if (user == null) {
      throw const StaffAuthFailure('Could not sign in. Try again.');
    }

    final identity = _identityFor(user);
    if (identity == null) {
      await _clearSession();
      throw const StaffAuthFailure('This account is not a staff account.');
    }
    return identity;
  }

  @override
  Future<void> signOut() => _client.signOut();

  StaffIdentity? _identityFor(User user) {
    final role = staffRoleFrom(user.appMetadata['role']);
    if (role == null) return null;

    final email = user.email ?? '';
    final name = user.userMetadata?['display_name'];
    return StaffIdentity(
      email: email,
      role: role,
      displayName: name is String && name.isNotEmpty ? name : email,
    );
  }

  Future<void> _clearSession() async {
    try {
      await _client.signOut();
    } catch (_) {
      // The role check is authoritative; a failed cleanup must not hide it.
    }
  }

  StaffAuthFailure _failureFor(AuthException error) {
    if (error is AuthRetryableFetchException) {
      return const StaffAuthFailure(
        'Could not reach the server. Check your connection and try again.',
      );
    }
    if (error.code == 'invalid_credentials') {
      return const StaffAuthFailure('Wrong email or password. Try again.');
    }
    return const StaffAuthFailure('Could not sign in. Try again.');
  }
}
