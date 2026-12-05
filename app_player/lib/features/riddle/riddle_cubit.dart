import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/finish_claim.dart';
import '../../domain/riddle_session.dart';
import 'riddle_repository.dart';

sealed class RiddleState extends Equatable {
  const RiddleState();

  @override
  List<Object?> get props => [];
}

class RiddleIdle extends RiddleState {
  const RiddleIdle();
}

class RiddleLoading extends RiddleState {
  const RiddleLoading();
}

class RiddleActive extends RiddleState {
  const RiddleActive(this.session);

  final RiddleSession session;

  @override
  List<Object?> get props => [session.sessionId];
}

class RiddleClaimReady extends RiddleState {
  const RiddleClaimReady(this.session, this.claim);

  final RiddleSession session;
  final FinishClaim claim;

  @override
  List<Object?> get props => [claim.claimId];
}

class RiddleFinished extends RiddleState {
  const RiddleFinished();
}

class RiddleUnlocked extends RiddleState {
  const RiddleUnlocked();
}

class RiddleUnlockFailed extends RiddleState {
  const RiddleUnlockFailed(this.session, this.message);

  final RiddleSession session;
  final String message;

  @override
  List<Object?> get props => [session.sessionId, message];
}

class RiddleError extends RiddleState {
  const RiddleError(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

class RiddleCubit extends Cubit<RiddleState> {
  RiddleCubit(this._repository) : super(const RiddleIdle());

  final RiddleRepository _repository;
  RiddleSession? _session;
  FinishClaim? _claim;

  Future<void> open(String taskId) async {
    emit(const RiddleLoading());
    try {
      _session = await _repository.open(taskId);
      emit(RiddleActive(_session!));
    } on RiddleFailure catch (error) {
      emit(RiddleError(error.message));
    } catch (_) {
      emit(const RiddleError('Could not open the riddle. Try again.'));
    }
  }

  Future<void> complete() async {
    final session = _session;
    if (session == null) return;

    emit(const RiddleLoading());
    try {
      _claim = await _repository.complete(session.sessionId);
      emit(RiddleClaimReady(session, _claim!));
    } on RiddleFailure catch (error) {
      emit(RiddleError(error.message));
    } catch (_) {
      emit(const RiddleError('Could not prepare the claim. Try again.'));
    }
  }

  Future<void> cancelClaim() async {
    final claim = _claim;
    final session = _session;
    if (claim == null || session == null) return;

    try {
      final state = await _repository.cancelClaim(claim.claimId);
      _claim = null;
      if (state == 'redeemed') {
        emit(const RiddleFinished());
      } else {
        emit(RiddleActive(session));
      }
    } on RiddleFailure catch (error) {
      emit(RiddleError(error.message));
    } catch (_) {
      emit(const RiddleError('Could not cancel the claim. Try again.'));
    }
  }

  /// Called when a snapshot shows the claim was already scored, so the QR
  /// screen closes without a manual back press.
  void markScored() {
    if (state is! RiddleClaimReady) return;
    _claim = null;
    emit(const RiddleFinished());
  }

  Future<void> unlock(String passcode) async {
    final session = _session;
    if (session == null) return;

    try {
      await _repository.unlock(session.sessionId, passcode);
      emit(const RiddleUnlocked());
    } on RiddleFailure catch (error) {
      emit(RiddleUnlockFailed(session, error.message));
    } catch (_) {
      emit(RiddleUnlockFailed(session, 'Could not verify the passcode.'));
    }
  }

  Future<void> exit(String passcode) async {
    final session = _session;
    if (session == null) return;

    try {
      await _repository.exit(session.sessionId, passcode);
      emit(const RiddleUnlocked());
    } on RiddleFailure catch (error) {
      emit(RiddleUnlockFailed(session, error.message));
    } catch (_) {
      emit(RiddleUnlockFailed(session, 'Could not leave the riddle.'));
    }
  }
}
