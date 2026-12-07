import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import '../../domain/staff_identity.dart';

class StaffAuthFailure implements Exception {
  const StaffAuthFailure(this.message, {this.code});

  final String message;

  /// A stable code for paths that must survive an auth-state change, such as
  /// `not_staff` or `profile_unavailable`.
  final String? code;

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

  /// Emits when Supabase clears the session outside this app, such as a
  /// sign-out in another tab or a revoked refresh token.
  Stream<void> get signedOut;
}

/// The slice of Supabase the staff repository uses. Kept narrow so the role,
/// profile, and cleanup rules can be tested without a live project.
abstract class StaffAuthClient {
  User? get currentUser;

  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  });

  Future<Map<String, dynamic>> fetchStaffProfile();

  Future<void> signOut();

  Stream<void> get signedOut;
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
  Future<Map<String, dynamic>> fetchStaffProfile() async {
    final data = await _client.rpc('rpc_staff_me');
    return (data as Map).cast<String, dynamic>();
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Stream<void> get signedOut => _client.auth.onAuthStateChange
      .where((state) => state.event == AuthChangeEvent.signedOut)
      .map((_) {});
}

class SupabaseStaffAuthRepository implements StaffAuthRepository {
  SupabaseStaffAuthRepository({StaffAuthClient? client})
    : _client = client ?? SupabaseStaffAuthClient();

  final StaffAuthClient _client;

  @override
  Future<StaffIdentity?> current() async {
    final user = _client.currentUser;
    if (user == null) return null;

    try {
      return await _profileFor(user);
    } on StaffAuthFailure catch (error) {
      // A transient profile failure must keep the stored session so a retry or
      // app restart can recover without asking for the password again.
      if (error.code == 'profile_unavailable') rethrow;
      return null;
    }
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
    return _profileFor(user);
  }

  @override
  Future<void> signOut() => _client.signOut();

  @override
  Stream<void> get signedOut => _client.signedOut;

  Future<StaffIdentity> _profileFor(User user) async {
    final Map<String, dynamic> profile;
    try {
      profile = await _client.fetchStaffProfile();
    } on PostgrestException catch (error) {
      if (error.message == 'not_staff') {
        await _clearSession();
        throw const StaffAuthFailure(
          'This account is not an active staff account.',
          code: 'not_staff',
        );
      }
      // The account may still be staff; a server or network hiccup must not
      // destroy the saved session.
      throw const StaffAuthFailure(
        'Could not load your staff profile. Try again.',
        code: 'profile_unavailable',
      );
    } catch (_) {
      throw const StaffAuthFailure(
        'Could not load your staff profile. Try again.',
        code: 'profile_unavailable',
      );
    }

    final role = staffRoleFrom(profile['role']);
    final staffId = profile['staff_id'];
    if (role == null || staffId is! String) {
      await _clearSession();
      throw const StaffAuthFailure(
        'This account is not an active staff account.',
        code: 'not_staff',
      );
    }

    final email = user.email ?? '';
    final name = profile['display_name'];
    return StaffIdentity(
      staffId: staffId,
      email: email,
      role: role,
      displayName: name is String && name.trim().isNotEmpty
          ? name.trim()
          : email,
      stationId: profile['station_id'] as String?,
      stationName: profile['station_name'] as String?,
    );
  }

  Future<void> _clearSession() async {
    try {
      await _client.signOut();
    } catch (_) {
      // The staff check is authoritative; a failed cleanup must not hide it.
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
