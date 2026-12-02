import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/staff_identity.dart';
import 'staff_auth_repository.dart';

sealed class StaffAuthState extends Equatable {
  const StaffAuthState();

  @override
  List<Object?> get props => [];
}

/// The app is reading the stored session; show the splash rather than a login
/// form that may be replaced immediately.
class StaffRestoring extends StaffAuthState {
  const StaffRestoring();
}

class StaffSignedOut extends StaffAuthState {
  const StaffSignedOut();
}

class StaffAuthLoading extends StaffAuthState {
  const StaffAuthLoading();
}

class StaffSignedIn extends StaffAuthState {
  const StaffSignedIn(this.identity);

  final StaffIdentity identity;

  @override
  List<Object?> get props => [identity];
}

class StaffAuthError extends StaffAuthState {
  const StaffAuthError(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

class StaffAuthCubit extends Cubit<StaffAuthState> {
  StaffAuthCubit(this._repository) : super(const StaffRestoring());

  final StaffAuthRepository _repository;
  bool _busy = false;

  Future<void> restore() async {
    try {
      final identity = await _repository.current();
      _emit(
        identity == null ? const StaffSignedOut() : StaffSignedIn(identity),
      );
    } catch (_) {
      _emit(const StaffSignedOut());
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    if (isClosed || _busy) return;
    _busy = true;
    _emit(const StaffAuthLoading());

    try {
      final identity = await _repository.signIn(
        email: email,
        password: password,
      );
      _emit(StaffSignedIn(identity));
    } on StaffAuthFailure catch (error) {
      _emit(StaffAuthError(error.message));
    } catch (_) {
      _emit(const StaffAuthError('Could not sign in. Try again.'));
    } finally {
      _busy = false;
    }
  }

  Future<void> signOut() async {
    if (isClosed || _busy) return;
    _busy = true;
    try {
      await _repository.signOut();
    } catch (_) {
      // Return to the login screen regardless; the next sign-in retries.
    } finally {
      _busy = false;
      _emit(const StaffSignedOut());
    }
  }

  void _emit(StaffAuthState state) {
    if (!isClosed) emit(state);
  }
}
