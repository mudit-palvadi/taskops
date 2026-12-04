import 'package:flutter_bloc/flutter_bloc.dart';

import 'claim_models.dart';
import 'claims_repository.dart';

sealed class ClaimState {
  const ClaimState();
}

class ClaimIdle extends ClaimState {
  const ClaimIdle();
}

class ClaimLoading extends ClaimState {
  const ClaimLoading();
}

class ClaimPreviewReady extends ClaimState {
  const ClaimPreviewReady(this.preview);

  final ClaimPreview preview;
}

class ClaimRedeeming extends ClaimState {
  const ClaimRedeeming(this.preview);

  final ClaimPreview preview;
}

class ClaimAwarded extends ClaimState {
  const ClaimAwarded(this.award, this.preview);

  final ClaimAward award;
  final ClaimPreview preview;
}

class ClaimFailed extends ClaimState {
  const ClaimFailed(this.message, {this.preview});

  final String message;
  final ClaimPreview? preview;
}

class ClaimCubit extends Cubit<ClaimState> {
  ClaimCubit(this._repository) : super(const ClaimIdle());

  final ClaimsRepository _repository;
  ClaimPreview? _preview;
  bool _busy = false;

  Future<void> lookupCode(String code) {
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      emit(const ClaimFailed('Enter the claim code shown under the QR.'));
      return Future.value();
    }
    return _lookup(code: trimmed);
  }

  Future<void> lookupClaimId(String claimId) {
    return _lookup(claimId: claimId);
  }

  Future<void> _lookup({String? code, String? claimId}) async {
    if (isClosed || _busy) return;
    _busy = true;
    _preview = null;
    emit(const ClaimLoading());
    try {
      final preview = await _repository.lookup(code: code, claimId: claimId);
      _preview = preview;
      emit(ClaimPreviewReady(preview));
    } on ClaimFailure catch (error) {
      emit(ClaimFailed(error.message));
    } catch (_) {
      emit(
        const ClaimFailed(
          'Could not look up the claim. Check the connection and try again.',
        ),
      );
    } finally {
      _busy = false;
    }
  }

  Future<void> redeem({required int volunteerPoints, String? quality}) async {
    final preview = _preview;
    if (isClosed || preview == null || !preview.isLive || _busy) return;
    _busy = true;
    emit(ClaimRedeeming(preview));
    try {
      final award = await _repository.redeem(
        claimId: preview.claimId,
        volunteerPoints: volunteerPoints,
        quality: quality,
      );
      if (isClosed) return;
      emit(ClaimAwarded(award, preview));
    } on ClaimFailure catch (error) {
      if (!isClosed) emit(ClaimFailed(error.message, preview: preview));
    } catch (_) {
      if (!isClosed) {
        emit(
          ClaimFailed(
            'Could not score the claim. Check the connection and try again.',
            preview: preview,
          ),
        );
      }
    } finally {
      _busy = false;
    }
  }

  void reset() {
    if (isClosed) return;
    _preview = null;
    emit(const ClaimIdle());
  }
}
