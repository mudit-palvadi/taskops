import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import '../../domain/team_header.dart';

class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class AuthRepository {
  Future<String> resolveLoginEmail(String teamName);

  Future<void> signIn({required String email, required String password});

  Future<TeamHeader> fetchTeam();

  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseClient get _client => supabaseClient;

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
        );
      }
      throw const AuthFailure('Could not load your team. Try again.');
    }
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
  }
}
