import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/team_header.dart';
import 'auth_repository.dart';

sealed class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object?> get props => [];
}

class AuthIdle extends AuthState {
  const AuthIdle();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class AuthAuthenticated extends AuthState {
  const AuthAuthenticated(this.team);

  final TeamHeader team;

  @override
  List<Object?> get props => [team.id, team.name, team.points, team.energy];
}

class AuthError extends AuthState {
  const AuthError(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this._repository) : super(const AuthIdle());

  final AuthRepository _repository;
  bool _busy = false;

  Future<void> login({
    required String teamName,
    required String password,
  }) async {
    if (_busy) return;
    _busy = true;
    emit(const AuthLoading());

    try {
      final email = await _repository.resolveLoginEmail(teamName.trim());
      await _repository.signIn(email: email, password: password);
      final team = await _repository.fetchTeam();
      emit(AuthAuthenticated(team));
    } on AuthFailure catch (error) {
      emit(AuthError(error.message));
    } catch (_) {
      emit(const AuthError('Could not sign in. Try again.'));
    } finally {
      _busy = false;
    }
  }

  Future<void> signOut() async {
    if (_busy) return;
    _busy = true;
    try {
      await _repository.signOut();
    } catch (_) {
      // Return to the login screen regardless; the next sign-in retries.
    } finally {
      _busy = false;
      emit(const AuthIdle());
    }
  }
}
