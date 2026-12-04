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
}
