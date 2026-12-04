import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/passcode/passcode_card.dart';
import 'package:staff/features/passcode/passcode_models.dart';
import 'package:staff/features/passcode/passcode_repository.dart';
import 'package:staff/ui/theme.dart';

import '../../support/fake_passcode_events.dart';
import '../../support/fake_passcode_repository.dart';

Future<void> pumpCard(
  WidgetTester tester,
  FakePasscodeRepository repository, {
  bool canRotate = false,
  FakePasscodeEvents? events,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildStaffTheme(),
      home: Scaffold(
        body: PasscodeCard(
          repository: repository,
          events: events,
          canRotate: canRotate,
          enableTicker: false,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the code, event, and expiry', (tester) async {
    final repository = FakePasscodeRepository();
    await pumpCard(tester, repository);

    expect(find.text('123456'), findsOneWidget);
    expect(find.text('Demo Event'), findsOneWidget);
    expect(find.byKey(const Key('passcode_countdown')), findsOneWidget);
    expect(find.textContaining('Expires in'), findsOneWidget);
  });

  testWidgets('a failed load never shows a stale code', (tester) async {
    final repository = FakePasscodeRepository()
      ..currentError = const PasscodeFailure(
        'Passcode unavailable. Check the connection and try again.',
      );
    await pumpCard(tester, repository);

    expect(find.byKey(const Key('passcode_unavailable')), findsOneWidget);
    expect(find.byKey(const Key('passcode_code')), findsNothing);

    repository
      ..currentError = null
      ..passcode = samplePasscode(code: '654321');
    await tester.tap(find.byKey(const Key('passcode_retry')));
    await tester.pumpAndSettle();

    expect(find.text('654321'), findsOneWidget);
  });

  testWidgets('a staff-topic rotation refetches the code', (tester) async {
    final repository = FakePasscodeRepository();
    final events = FakePasscodeEvents();
    await pumpCard(tester, repository, events: events);

    expect(events.watchedEventId, 'event-1');
    repository.passcode = samplePasscode(code: '777777');
    events.rotate();
    await tester.pumpAndSettle();

    expect(find.text('777777'), findsOneWidget);
  });

  testWidgets('a subscribe catch-up refetches the code', (tester) async {
    final repository = FakePasscodeRepository();
    final events = FakePasscodeEvents(emitOnWatch: true);
    await pumpCard(tester, repository, events: events);

    expect(repository.currentCalls, greaterThanOrEqualTo(2));
  });

  testWidgets('a rotation during a refresh queues another fetch', (
    tester,
  ) async {
    final repository = FakePasscodeRepository();
    final events = FakePasscodeEvents();
    await pumpCard(tester, repository, events: events);
    expect(repository.currentCalls, 1);

    repository.passcode = samplePasscode(code: '888888');
    final gate = Completer<StaffPasscode>();
    repository.gate = gate;
    await tester.tap(find.byKey(const Key('passcode_refresh')));
    await tester.pump();
    expect(repository.currentCalls, 2);

    events.rotate();
    await tester.pump();

    gate.complete(repository.passcode);
    repository.gate = null;
    await tester.pumpAndSettle();

    expect(repository.currentCalls, greaterThanOrEqualTo(3));
    expect(find.text('888888'), findsOneWidget);
  });

  testWidgets('force rotation confirms and refreshes the code', (tester) async {
    final repository = FakePasscodeRepository();
    await pumpCard(tester, repository, canRotate: true);

    repository.passcode = samplePasscode(code: '999999');
    await tester.tap(find.byKey(const Key('passcode_rotate')));
    await tester.pumpAndSettle();

    expect(find.text('Rotate every staff passcode?'), findsOneWidget);
    await tester.tap(find.text('Rotate now'));
    await tester.pumpAndSettle();

    expect(repository.rotateCalls, 1);
    expect(find.text('999999'), findsOneWidget);
  });
}
