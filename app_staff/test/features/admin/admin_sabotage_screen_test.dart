import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/admin/admin_sabotage_repository.dart';
import 'package:staff/features/admin/admin_sabotage_screen.dart';
import 'package:staff/ui/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/fake_admin_console_clients.dart';

Future<void> pumpSabotage(
  WidgetTester tester,
  FakeAdminSabotageClient client,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildStaffTheme(),
      home: AdminSabotageScreen(
        repository: AdminSabotageRepository(client: client),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('selects zones and injects a lockout', (tester) async {
    final client = FakeAdminSabotageClient();
    await pumpSabotage(tester, client);

    expect(find.text('Zone lockout'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sabotage_zone_zone-1')));
    await tester.tap(find.byKey(const Key('sabotage_zone_zone-2')));
    await tester.enterText(
      find.byKey(const Key('sabotage_reason')),
      'demo injection',
    );
    await tester.tap(find.byKey(const Key('sabotage_inject')));
    await tester.pumpAndSettle();

    expect(client.injectCalls, 1);
    expect(client.lastKind, 'zone_lockout');
    expect(client.lastZoneIds, containsAll(['zone-1', 'zone-2']));
    expect(client.lastReason, 'demo injection');
  });

  testWidgets('requires a reason before injecting', (tester) async {
    final client = FakeAdminSabotageClient();
    await pumpSabotage(tester, client);

    await tester.tap(find.byKey(const Key('sabotage_zone_zone-1')));
    await tester.tap(find.byKey(const Key('sabotage_inject')));
    await tester.pumpAndSettle();

    expect(client.injectCalls, 0);
    expect(find.text('Enter a reason.'), findsOneWidget);
  });

  testWidgets('cancels an active sabotage with a reason', (tester) async {
    final client = FakeAdminSabotageClient();
    await pumpSabotage(tester, client);

    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sabotage_cancel_sab-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('sabotage_cancel_reason')),
      'wrong team',
    );
    await tester.tap(find.byKey(const Key('sabotage_cancel_submit')));
    await tester.pumpAndSettle();

    expect(client.cancelCalls, 1);
    expect(client.lastSabotageId, 'sab-1');
    expect(client.lastReason, 'wrong team');
  });

  testWidgets('force resolves a meltdown', (tester) async {
    final client = FakeAdminSabotageClient(
      meltdown: {
        'meltdown_id': 'melt-1',
        'sabotage_id': 'sab-1',
        'state': 'active',
        'penalty_pct': 10,
        'expires_at': '2026-12-05T10:10:00Z',
        'sites': [
          {'site_id': 'site-1', 'label': 'Site A', 'state': 'red'},
          {'site_id': 'site-2', 'label': 'Site B', 'state': 'red'},
        ],
      },
    );
    await pumpSabotage(tester, client);

    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('meltdown_card')), findsOneWidget);
    await tester.tap(find.byKey(const Key('meltdown_resolve')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('meltdown_confirm')));
    await tester.pumpAndSettle();

    expect(client.resolveCalls, 1);
    expect(client.lastMeltdownId, 'melt-1');
    expect(client.lastOutcome, 'resolved');
  });

  testWidgets('shows and prints meltdown site QR codes', (tester) async {
    final client = FakeAdminSabotageClient(
      meltdown: {
        'meltdown_id': 'melt-1',
        'sabotage_id': 'sab-1',
        'state': 'active',
        'penalty_pct': 10,
        'expires_at': '2026-12-05T10:10:00Z',
        'sites': [
          {
            'site_id': 'site-1',
            'label': 'Site A',
            'state': 'red',
            'qr_code': 'site-a-code',
          },
          {
            'site_id': 'site-2',
            'label': 'Site B',
            'state': 'red',
            'qr_code': 'site-b-code',
          },
        ],
      },
    );
    await pumpSabotage(tester, client);

    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('meltdown_qr')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('site_qr_site-1')), findsOneWidget);
    expect(find.byKey(const Key('site_qr_site-2')), findsOneWidget);
    expect(find.text('Site A'), findsOneWidget);
    expect(find.text('Site B'), findsOneWidget);

    await tester.tap(find.byKey(const Key('meltdown_print')));
    await tester.pumpAndSettle();
    expect(
      find.text('Printing is only available in the web app.'),
      findsOneWidget,
    );
  });

  testWidgets('removes the imposter power with a reason', (tester) async {
    final client = FakeAdminSabotageClient();
    await pumpSabotage(tester, client);

    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('sabotage_grant')))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const Key('sabotage_revoke')));
    await tester.pumpAndSettle();
    expect(find.text("Remove Blue Team's imposter power?"), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('sabotage_cancel_reason')),
      'mis-granted',
    );
    await tester.tap(find.byKey(const Key('sabotage_cancel_submit')));
    await tester.pumpAndSettle();

    expect(client.revokeCalls, 1);
    expect(client.lastRevokeTeamId, 'team-1');
    expect(client.lastRevokeReason, 'mis-granted');
  });

  testWidgets('grants the power to a non-imposter', (tester) async {
    final client = FakeAdminSabotageClient(
      teams: [
        {
          'id': 'team-2',
          'name': 'Red Team',
          'login_name': 'red team',
          'color': '#F5A623',
          'points': 90,
          'energy': 2,
          'is_imposter': false,
        },
      ],
    );
    await pumpSabotage(tester, client);

    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('sabotage_revoke')))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const Key('sabotage_grant')));
    await tester.pumpAndSettle();

    expect(client.grantCalls, 1);
    expect(client.lastTeamId, 'team-2');
  });

  testWidgets('shows the active-sabotage guard when removing the power', (
    tester,
  ) async {
    final client = FakeAdminSabotageClient()
      ..revokeError = const PostgrestException(message: 'sabotage_active');
    await pumpSabotage(tester, client);

    await tester.tap(find.byKey(const Key('sabotage_revoke')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('sabotage_cancel_reason')),
      'try remove',
    );
    await tester.tap(find.byKey(const Key('sabotage_cancel_submit')));
    await tester.pumpAndSettle();

    expect(
      find.text('That team has an active sabotage. Cancel it first.'),
      findsOneWidget,
    );
  });

  testWidgets('shows the injection error from the server', (tester) async {
    final client = FakeAdminSabotageClient()
      ..injectError = const PostgrestException(message: 'not_imposter');
    await pumpSabotage(tester, client);

    await tester.tap(find.byKey(const Key('sabotage_zone_zone-1')));
    await tester.enterText(find.byKey(const Key('sabotage_reason')), 'try');
    await tester.tap(find.byKey(const Key('sabotage_inject')));
    await tester.pumpAndSettle();

    expect(
      find.text('Grant the imposter power before injecting.'),
      findsOneWidget,
    );
  });
}
