import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/admin/admin_corrections_repository.dart';
import 'package:staff/features/admin/admin_corrections_screen.dart';
import 'package:staff/ui/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/fake_admin_console_clients.dart';

Future<void> pumpCorrections(
  WidgetTester tester,
  FakeAdminCorrectionsClient client,
) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildStaffTheme(),
      home: AdminCorrectionsScreen(
        repository: AdminCorrectionsRepository(client: client),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows teams and check-ins, then corrects points', (
    tester,
  ) async {
    final client = FakeAdminCorrectionsClient();
    await pumpCorrections(tester, client);

    expect(find.text('Current total: 120 pts · 4 energy'), findsOneWidget);
    expect(find.text('Blue Team · Tennis Court'), findsOneWidget);
    expect(find.textContaining('Find the tennis court'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('corrections_delta')), '15');
    await tester.enterText(
      find.byKey(const Key('corrections_reason')),
      'late finish bonus',
    );
    await tester.tap(find.byKey(const Key('corrections_apply')));
    await tester.pumpAndSettle();

    expect(client.correctCalls, 1);
    expect(client.lastTeamId, 'team-1');
    expect(client.lastDelta, 15);
    expect(client.lastReason, 'late finish bonus');
    expect(find.text('Blue Team +15 → 135 pts.'), findsOneWidget);
  });

  testWidgets('a correction requires a reason and a non-zero delta', (
    tester,
  ) async {
    final client = FakeAdminCorrectionsClient();
    await pumpCorrections(tester, client);

    await tester.tap(find.byKey(const Key('corrections_apply')));
    await tester.pumpAndSettle();
    expect(client.correctCalls, 0);
    expect(find.text('Enter a non-zero point change.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('corrections_delta')), '10');
    await tester.tap(find.byKey(const Key('corrections_apply')));
    await tester.pumpAndSettle();
    expect(client.correctCalls, 0);
    expect(find.text('Enter a reason.'), findsOneWidget);
  });

  testWidgets('adds energy to the selected team', (tester) async {
    final client = FakeAdminCorrectionsClient();
    await pumpCorrections(tester, client);

    expect(find.text('Blue Team · 4 energy'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('corrections_energy_delta')),
      '10',
    );
    await tester.enterText(
      find.byKey(const Key('corrections_energy_reason')),
      'bonus energy',
    );
    await tester.tap(find.byKey(const Key('corrections_energy_apply')));
    await tester.pumpAndSettle();

    expect(client.energyCalls, 1);
    expect(client.lastEnergyTeamId, 'team-1');
    expect(client.lastEnergyDelta, 10);
    expect(client.lastEnergyReason, 'bonus energy');
    expect(find.text('Blue Team +10 → 14 energy.'), findsOneWidget);
  });

  testWidgets('an energy correction requires a reason and a non-zero delta', (
    tester,
  ) async {
    final client = FakeAdminCorrectionsClient();
    await pumpCorrections(tester, client);

    await tester.tap(find.byKey(const Key('corrections_energy_apply')));
    await tester.pumpAndSettle();
    expect(client.energyCalls, 0);
    expect(find.text('Enter a non-zero energy change.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('corrections_energy_delta')),
      '5',
    );
    await tester.tap(find.byKey(const Key('corrections_energy_apply')));
    await tester.pumpAndSettle();
    expect(client.energyCalls, 0);
    expect(find.text('Enter a reason.'), findsOneWidget);
  });

  testWidgets('maps a below-zero energy correction to operator copy', (
    tester,
  ) async {
    final client = FakeAdminCorrectionsClient()
      ..correctEnergyError = const PostgrestException(
        message: 'energy_below_zero',
      );
    await pumpCorrections(tester, client);

    await tester.enterText(
      find.byKey(const Key('corrections_energy_delta')),
      '-999',
    );
    await tester.enterText(
      find.byKey(const Key('corrections_energy_reason')),
      'too much',
    );
    await tester.tap(find.byKey(const Key('corrections_energy_apply')));
    await tester.pumpAndSettle();

    expect(
      find.text('That change would put the team below zero energy.'),
      findsOneWidget,
    );
  });

  testWidgets('voids an award with a reason', (tester) async {
    final client = FakeAdminCorrectionsClient();
    await pumpCorrections(tester, client);

    await tester.tap(find.byKey(const Key('checkin_void_check-1')));
    await tester.pumpAndSettle();
    expect(find.text("Void Blue Team's award?"), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('checkin_void_reason')),
      'scored the wrong team',
    );
    await tester.tap(find.byKey(const Key('checkin_void_submit')));
    await tester.pumpAndSettle();

    expect(client.voidCalls, 1);
    expect(client.lastCheckinId, 'check-1');
    expect(client.lastReason, 'scored the wrong team');
    expect(
      find.text('Voided 35 pts and 1 energy from Blue Team.'),
      findsOneWidget,
    );
  });

  testWidgets('a voided check-in cannot be voided again', (tester) async {
    final client = FakeAdminCorrectionsClient()
      ..checkinRows = [
        {
          'id': 'check-2',
          'team_id': 'team-1',
          'team_name': 'Blue Team',
          'task_id': 'task-1',
          'riddle_md': 'Find the tennis court',
          'station_id': 'station-1',
          'station_name': 'Tennis Court',
          'elapsed_seconds': 125,
          'quality': 2,
          'volunteer_points': 15,
          'base_awarded': 20,
          'total': 35,
          'energy_awarded': 1,
          'voided': true,
        },
      ];
    await pumpCorrections(tester, client);

    expect(find.text('Voided'), findsOneWidget);
    expect(find.byKey(const Key('checkin_void_check-2')), findsNothing);
  });

  testWidgets('switching events clears the previous event data', (
    tester,
  ) async {
    final client = FakeAdminCorrectionsClient(
      events: [
        {'id': 'event-1', 'name': 'Event One', 'phase': 'live'},
        {'id': 'event-2', 'name': 'Event Two', 'phase': 'live'},
      ],
    );
    await pumpCorrections(tester, client);
    expect(find.text('Blue Team · Tennis Court'), findsOneWidget);

    client.gate = Completer<void>();
    await tester.tap(find.byKey(const Key('corrections_event')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Event Two').last);
    await tester.pump();

    expect(find.text('Blue Team · Tennis Court'), findsNothing);
    expect(find.text('Current total: 120 pts · 4 energy'), findsNothing);

    client.gate!.complete();
    client.gate = null;
    await tester.pumpAndSettle();

    expect(find.text('Blue Team · Tennis Court'), findsOneWidget);
  });

  testWidgets('maps a below-zero correction to operator copy', (tester) async {
    final client = FakeAdminCorrectionsClient()
      ..correctError = const PostgrestException(message: 'points_below_zero');
    await pumpCorrections(tester, client);

    await tester.enterText(find.byKey(const Key('corrections_delta')), '-999');
    await tester.enterText(
      find.byKey(const Key('corrections_reason')),
      'too much',
    );
    await tester.tap(find.byKey(const Key('corrections_apply')));
    await tester.pumpAndSettle();

    expect(
      find.text('That change would put the team below zero points.'),
      findsOneWidget,
    );
  });
}
