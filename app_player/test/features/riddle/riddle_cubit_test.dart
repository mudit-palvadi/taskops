import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/finish_claim.dart';
import 'package:player/domain/riddle_session.dart';
import 'package:player/features/riddle/riddle_cubit.dart';
import 'package:player/features/riddle/riddle_repository.dart';

class _FakeRepository implements RiddleRepository {
  bool failOpen = false;
  bool failUnlock = false;
  bool failExit = false;
  String cancelState = 'voided';
  int unlockCalls = 0;
  int exitCalls = 0;

  final session = const RiddleSession(
    sessionId: 's1',
    taskId: 't1',
    state: 'active',
    enteredAt: null,
    elapsedSeconds: 93,
  );

  final claim = const FinishClaim(
    claimId: 'c1',
    code: 'ABC123',
    qrPayload: 'TO5|c1|team|task|660',
    createdAt: null,
    elapsedSeconds: 660,
  );

  @override
  Future<RiddleSession> open(String taskId) async {
    if (failOpen) throw const RiddleFailure('Riddle not unlocked.');
    return session;
  }

  @override
  Future<FinishClaim> complete(String sessionId) async => claim;

  @override
  Future<String> cancelClaim(String claimId) async => cancelState;

  @override
  Future<void> unlock(String sessionId, String passcode) async {
    unlockCalls += 1;
    if (failUnlock) throw const RiddleFailure('Wrong passcode.');
  }

  @override
  Future<void> exit(String sessionId, String passcode) async {
    exitCalls += 1;
    if (failExit) throw const RiddleFailure('Wrong passcode.');
  }
}

void main() {
  test('open moves to an active session', () async {
    final cubit = RiddleCubit(_FakeRepository());

    await cubit.open('t1');

    expect(cubit.state, isA<RiddleActive>());
    expect((cubit.state as RiddleActive).session.sessionId, 's1');
  });

  test('open failure becomes an error', () async {
    final repository = _FakeRepository()..failOpen = true;
    final cubit = RiddleCubit(repository);

    await cubit.open('t1');

    expect(cubit.state, isA<RiddleError>());
    expect((cubit.state as RiddleError).message, 'Riddle not unlocked.');
  });

  test('complete prepares a claim', () async {
    final cubit = RiddleCubit(_FakeRepository());
    await cubit.open('t1');

    await cubit.complete();

    expect(cubit.state, isA<RiddleClaimReady>());
    expect((cubit.state as RiddleClaimReady).claim.code, 'ABC123');
  });

  test('a voided claim returns to the active session', () async {
    final cubit = RiddleCubit(_FakeRepository());
    await cubit.open('t1');
    await cubit.complete();

    await cubit.cancelClaim();

    expect(cubit.state, isA<RiddleActive>());
  });

  test('a redeemed claim finishes the riddle', () async {
    final repository = _FakeRepository()..cancelState = 'redeemed';
    final cubit = RiddleCubit(repository);
    await cubit.open('t1');
    await cubit.complete();

    await cubit.cancelClaim();

    expect(cubit.state, isA<RiddleFinished>());
  });

  test('markScored finishes only when a claim is waiting', () async {
    final cubit = RiddleCubit(_FakeRepository());
    await cubit.open('t1');

    cubit.markScored();
    expect(cubit.state, isA<RiddleActive>());

    await cubit.complete();
    cubit.markScored();
    expect(cubit.state, isA<RiddleFinished>());
  });

  test('a wrong passcode keeps the session and explains why', () async {
    final repository = _FakeRepository()..failUnlock = true;
    final cubit = RiddleCubit(repository);
    await cubit.open('t1');

    await cubit.unlock('wrong');

    expect(cubit.state, isA<RiddleUnlockFailed>());
    expect((cubit.state as RiddleUnlockFailed).message, 'Wrong passcode.');
    expect((cubit.state as RiddleUnlockFailed).session.sessionId, 's1');
  });

  test('a correct passcode unlocks the riddle', () async {
    final repository = _FakeRepository();
    final cubit = RiddleCubit(repository);
    await cubit.open('t1');

    await cubit.unlock('secret');

    expect(cubit.state, isA<RiddleUnlocked>());
    expect(repository.unlockCalls, 1);
  });

  test('any volunteer passcode exits the riddle', () async {
    final repository = _FakeRepository();
    final cubit = RiddleCubit(repository);
    await cubit.open('t1');

    await cubit.exit('secret');

    expect(cubit.state, isA<RiddleUnlocked>());
    expect(repository.exitCalls, 1);
  });

  test('a wrong exit passcode keeps the session', () async {
    final repository = _FakeRepository()..failExit = true;
    final cubit = RiddleCubit(repository);
    await cubit.open('t1');

    await cubit.exit('wrong');

    expect(cubit.state, isA<RiddleUnlockFailed>());
    expect((cubit.state as RiddleUnlockFailed).message, 'Wrong passcode.');
    expect((cubit.state as RiddleUnlockFailed).session.sessionId, 's1');
  });
}
