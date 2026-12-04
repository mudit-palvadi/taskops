import 'dart:async';

import 'package:staff/features/passcode/passcode_models.dart';
import 'package:staff/features/passcode/passcode_repository.dart';

class FakePasscodeRepository implements PasscodeRepository {
  StaffPasscode passcode = samplePasscode();
  Completer<StaffPasscode>? gate;
  PasscodeFailure? currentError;
  PasscodeFailure? rotateError;

  int currentCalls = 0;
  int rotateCalls = 0;

  @override
  Future<StaffPasscode> current() async {
    currentCalls++;
    final pending = gate;
    if (pending != null) return pending.future;
    if (currentError != null) throw currentError!;
    return passcode;
  }

  @override
  Future<void> rotate() async {
    rotateCalls++;
    if (rotateError != null) throw rotateError!;
  }
}

StaffPasscode samplePasscode({
  String code = '123456',
  String eventName = 'Demo Event',
  Duration expiresIn = const Duration(minutes: 5),
}) {
  final now = DateTime.now().toUtc();
  return StaffPasscode(
    code: code,
    expiresAt: now.add(expiresIn),
    serverTime: now,
    intervalSeconds: 300,
    eventId: 'event-1',
    eventName: eventName,
  );
}
