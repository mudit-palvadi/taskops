import 'dart:async';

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
  StaffAuthCubit(this._repository) : super(const StaffRestoring()) {
    _signedOutSubscription = _repository.signedOut.listen(
      (_) => _onSignedOut(),
    );
  }

  final StaffAuthRepository _repository;
  late final StreamSubscription<void> _signedOutSubscription;
  bool _busy = false;

  /// Incremented on every external sign-out. A pending restore or sign-in
  /// captured an older value and must not publish after the session is gone.
  int _generation = 0;

  void _onSignedOut() {
    if (isClosed) return;
    _generation++;
    if (state is StaffSignedOut) return;
    _emit(const StaffSignedOut());
  }

  @override
  Future<void> close() async {
    await _signedOutSubscription.cancel();
    return super.close();
  }

  Future<void> restore() async {
    final generation = _generation;
    try {
      final identity = await _repository.current();
      if (isClosed || generation != _generation) return;
      _emit(
        identity == null ? const StaffSignedOut() : StaffSignedIn(identity),
      );
    } catch (_) {
      if (isClosed || generation != _generation) return;
      _emit(const StaffSignedOut());
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    if (isClosed || _busy) return;
    _busy = true;
    final generation = _generation;
    _emit(const StaffAuthLoading());

    try {
      final identity = await _repository.signIn(
        email: email,
        password: password,
      );
      if (isClosed || generation != _generation) return;
      _emit(StaffSignedIn(identity));
    } on StaffAuthFailure catch (error) {
      if (isClosed) return;
      // An intentional cleanup (inactive/non-staff or an unavailable profile)
      // signs out and bumps the generation, but the user still needs the reason.
      final cleanup =
          error.code == 'not_staff' || error.code == 'profile_unavailable';
      if (cleanup || generation == _generation) {
        _emit(StaffAuthError(error.message));
      }
    } catch (_) {
      if (isClosed || generation != _generation) return;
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
