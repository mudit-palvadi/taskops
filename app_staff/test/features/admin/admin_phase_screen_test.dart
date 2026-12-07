import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/admin/admin_phase_screen.dart';
import 'package:staff/features/admin/admin_repository.dart';
import 'package:staff/ui/theme.dart';

import '../../support/fake_admin_repository.dart';

Future<void> pumpPhase(
  WidgetTester tester,
  FakeAdminRepository repository,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildStaffTheme(),
      home: AdminPhaseScreen(repository: repository),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the current phase and confirms a transition', (
    tester,
  ) async {
    final repository = FakeAdminRepository();
    await pumpPhase(tester, repository);

    expect(find.text('Live'), findsOneWidget);
    expect(find.byKey(const Key('phase_paused')), findsOneWidget);
    expect(find.byKey(const Key('phase_rush')), findsOneWidget);

    await tester.tap(find.byKey(const Key('phase_paused')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Set Demo Event to Paused?'), findsOneWidget);

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(repository.setPhaseCalls, 1);
    expect(repository.lastPhase, 'paused');
    expect(repository.lastExpectedPhase, 'live');
    expect(find.text('Paused'), findsOneWidget);
  });

  testWidgets('a transition failure is shown and keeps the phase', (
    tester,
  ) async {
    final repository = FakeAdminRepository()
      ..setPhaseError = const AdminFailure(
        'Only an admin can change the phase.',
      );
    await pumpPhase(tester, repository);

    await tester.tap(find.byKey(const Key('phase_paused')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('phase_error')), findsOneWidget);
    expect(find.text('Live'), findsOneWidget);
  });

  testWidgets('an events failure offers a retry', (tester) async {
    final repository = FakeAdminRepository()
      ..eventsError = const AdminFailure('Could not load events.');
    await pumpPhase(tester, repository);

    expect(find.text('Could not load events.'), findsOneWidget);
    expect(find.byKey(const Key('phase_refresh')), findsOneWidget);

    repository.eventsError = null;
    await tester.tap(find.byKey(const Key('phase_refresh')));
    await tester.pumpAndSettle();

    expect(find.text('Live'), findsOneWidget);
  });

  testWidgets('reset archives the slot and returns to lobby', (tester) async {
    final repository = FakeAdminRepository();
    await pumpPhase(tester, repository);

    await tester.scrollUntilVisible(
      find.byKey(const Key('phase_reset_slot')),
      200,
    );
    await tester.tap(find.byKey(const Key('phase_reset_slot')));
    await tester.pumpAndSettle();

    expect(find.text('Reset slot 1?'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('slot_confirm_name')),
      'Demo Event',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('slot_reset_confirm')));
    await tester.pumpAndSettle();

    expect(repository.resetSlotCalls, 1);
    expect(repository.lastStartingEnergy, 100);
    expect(repository.lastConfirm, 'Demo Event');
    expect(find.text('Lobby'), findsOneWidget);
    expect(find.byKey(const Key('phase_notice')), findsOneWidget);
    expect(find.textContaining('Slot 1 archived'), findsOneWidget);
  });

  testWidgets('a reset failure is shown and keeps the phase', (tester) async {
    final repository = FakeAdminRepository()
      ..resetSlotError = const AdminFailure('Start the current slot first.');
    await pumpPhase(tester, repository);

    await tester.scrollUntilVisible(
      find.byKey(const Key('phase_reset_slot')),
      200,
    );
    await tester.tap(find.byKey(const Key('phase_reset_slot')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('slot_confirm_name')),
      'Demo Event',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('slot_reset_confirm')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('phase_error')), findsOneWidget);
    expect(find.text('Start the current slot first.'), findsOneWidget);
    expect(find.text('Live'), findsOneWidget);
  });

  testWidgets('a lost reset response is confirmed from the next slot', (
    tester,
  ) async {
    final repository = FakeAdminRepository()
      ..resetSlotError = const AdminFailure(
        'Start the current slot before resetting.',
        code: 'slot_not_started',
      )
      ..advanceSlotOnResetError = true;
    await pumpPhase(tester, repository);

    await tester.scrollUntilVisible(
      find.byKey(const Key('phase_reset_slot')),
      200,
    );
    await tester.tap(find.byKey(const Key('phase_reset_slot')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('slot_confirm_name')),
      'Demo Event',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('slot_reset_confirm')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('phase_error')), findsNothing);
    expect(find.byKey(const Key('phase_notice')), findsOneWidget);
    expect(find.textContaining('was already archived'), findsOneWidget);
    expect(find.text('Slot 2'), findsOneWidget);
    expect(find.text('Lobby'), findsOneWidget);
  });

  testWidgets('a committed reset survives an event-list reload failure', (
    tester,
  ) async {
    final repository = FakeAdminRepository();
    await pumpPhase(tester, repository);
    repository.failEventsAfterReset = true;

    await tester.scrollUntilVisible(
      find.byKey(const Key('phase_reset_slot')),
      200,
    );
    await tester.tap(find.byKey(const Key('phase_reset_slot')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('slot_confirm_name')),
      'Demo Event',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('slot_reset_confirm')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('phase_error')), findsNothing);
    expect(find.byKey(const Key('phase_notice')), findsOneWidget);
    expect(find.textContaining('Slot 1 archived'), findsOneWidget);
    expect(find.textContaining('Refresh the event list'), findsOneWidget);
  });

  testWidgets('slot archives are listed', (tester) async {
    final repository = FakeAdminRepository();
    await pumpPhase(tester, repository);

    await tester.scrollUntilVisible(
      find.byKey(const Key('phase_slot_archives')),
      200,
    );
    await tester.tap(find.byKey(const Key('phase_slot_archives')));
    await tester.pumpAndSettle();

    expect(find.text('Slot archives'), findsWidgets);
    expect(find.text('Slot 1'), findsNWidgets(2));
    expect(find.byKey(const Key('slot_archive_download_1')), findsOneWidget);
  });
}
