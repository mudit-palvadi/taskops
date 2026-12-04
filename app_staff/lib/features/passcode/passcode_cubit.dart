import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'passcode_events.dart';
import 'passcode_models.dart';
import 'passcode_repository.dart';

sealed class PasscodeState {
  const PasscodeState();
}

class PasscodeLoading extends PasscodeState {
  const PasscodeLoading();
}

class PasscodeReady extends PasscodeState {
  const PasscodeReady(this.passcode, this.remaining);

  final StaffPasscode passcode;
  final Duration remaining;
}

class PasscodeUnavailable extends PasscodeState {
  const PasscodeUnavailable(this.message);

  final String message;
}

class PasscodeCubit extends Cubit<PasscodeState> {
  PasscodeCubit(this._repository, {this.ticker = true, this.events})
    : super(const PasscodeLoading());

  final PasscodeRepository _repository;
  final PasscodeEvents? events;
  final bool ticker;

  Timer? _timer;
  StreamSubscription<void>? _rotations;
  String? _subscribedEventId;
  StaffPasscode? _passcode;
  Stopwatch? _clock;
  bool _busy = false;
  bool _reloadQueued = false;

  Future<void> load() async {
    if (isClosed || _busy) return;
    _busy = true;
    _timer?.cancel();
    emit(const PasscodeLoading());
    await _fetch();
    _afterBusy();
  }

  Future<void> refresh() => load();

  Future<void> rotate() async {
    if (isClosed || _busy) return;
    _busy = true;
    _timer?.cancel();
    emit(const PasscodeLoading());
    try {
      await _repository.rotate();
      if (isClosed) return;
      await _fetch();
    } catch (error) {
      if (!isClosed) emit(PasscodeUnavailable(_message(error)));
    } finally {
      _afterBusy();
    }
  }

  Future<void> _fetch() async {
    try {
      final passcode = await _repository.current();
      if (isClosed) return;
      _passcode = passcode;
      _clock = Stopwatch()..start();
      emit(PasscodeReady(passcode, _remaining(passcode)));
      _startTicker();
      _subscribe(passcode.eventId);
    } catch (error) {
      if (!isClosed) emit(PasscodeUnavailable(_message(error)));
    }
  }

  void _subscribe(String eventId) {
    final events = this.events;
    if (events == null) return;
    if (_subscribedEventId == eventId && _rotations != null) return;

    unawaited(_rotations?.cancel());
    _subscribedEventId = eventId;
    _rotations = events.watch(eventId).listen((_) {
      if (_busy) {
        _reloadQueued = true;
        return;
      }
      unawaited(load());
    });
  }

  void _startTicker() {
    if (!ticker) return;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (isClosed) {
      _timer?.cancel();
      return;
    }
    final passcode = _passcode;
    if (passcode == null || _clock == null) return;

    final remaining = _remaining(passcode);
    if (remaining <= Duration.zero) {
      _timer?.cancel();
      unawaited(load());
      return;
    }
    if (state is PasscodeReady) {
      emit(PasscodeReady(passcode, remaining));
    }
  }

  Duration _remaining(StaffPasscode passcode) {
    final clock = _clock;
    if (clock == null) return Duration.zero;
    final serverNow = passcode.serverTime.add(clock.elapsed);
    final remaining = passcode.expiresAt.difference(serverNow);
    return remaining.isNegative ? Duration.zero : remaining;
  }

  void _afterBusy() {
    _busy = false;
    if (_reloadQueued && !isClosed) {
      _reloadQueued = false;
      unawaited(load());
    }
  }

  String _message(Object error) {
    if (error is PasscodeFailure) return error.message;
    return 'Passcode unavailable. Check the connection and try again.';
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    await _rotations?.cancel();
    await events?.close();
    return super.close();
  }
}
