import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import '../../domain/team_header.dart';

class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.code});

  final String message;

  /// A stable code for paths that must distinguish an invalid session from a
  /// transient network failure, such as `team_not_found` or `network`.
  final String? code;

  @override
  String toString() => message;
}

abstract class AuthRepository {
  /// True when the Supabase client restored a persisted session.
  bool get hasSession;

  Future<String> resolveLoginEmail(String teamName);

  Future<void> signIn({required String email, required String password});

  Future<TeamHeader> fetchTeam();

  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseClient get _client => supabaseClient;

  @override
  bool get hasSession => _client.auth.currentSession != null;

  @override
  Future<String> resolveLoginEmail(String teamName) async {
    try {
      final data = await _client.rpc(
        'rpc_team_login_name',
        params: {'p_handle': teamName},
      );
      final map = (data as Map).cast<String, dynamic>();
      return map['login_email'] as String;
    } on PostgrestException catch (error) {
      if (error.message == 'team_not_found') {
        throw const AuthFailure(
          'No team with that name. Ask an organiser to register you.',
        );
      }
      throw const AuthFailure('Could not find that team. Try again.');
    }
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    try {
      await _client.auth.signInWithPassword(email: email, password: password);
    } on AuthException {
      throw const AuthFailure('Wrong password. Try again.');
    }
  }

  @override
  Future<TeamHeader> fetchTeam() async {
    try {
      final data = await _client.rpc('rpc_team_me');
      return TeamHeader.fromJson((data as Map).cast<String, dynamic>());
    } on PostgrestException catch (error) {
      if (error.message == 'team_not_found') {
        throw const AuthFailure(
          'This account is not linked to a team. Ask an organiser.',
          code: 'team_not_found',
        );
      }
      if (error.message == 'not_authenticated') {
        throw const AuthFailure(
          'Your session expired. Sign in again.',
          code: 'not_authenticated',
        );
      }
      throw const AuthFailure(
        'Could not load your team. Try again.',
        code: 'network',
      );
    }
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
  }
}
