import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/admin/admin_console_models.dart';
import 'package:staff/features/admin/admin_map_repository.dart';
import 'package:staff/features/admin/admin_map_screen.dart';
import 'package:staff/ui/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/fake_admin_console_clients.dart';

Future<void> pumpMap(
  WidgetTester tester,
  FakeAdminMapClient client, {
  DateTime? now,
  Widget Function(BuildContext, List<AdminPosition>, DateTime)? surfaceBuilder,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildStaffTheme(),
      home: AdminMapScreen(
        repository: AdminMapRepository(client: client),
        clock: now == null ? null : () => now,
        surfaceBuilder: surfaceBuilder,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('draws positions, labels, age, and missing teams', (
    tester,
  ) async {
    final client = FakeAdminMapClient();
    final now = DateTime.parse('2026-12-05T10:01:00Z');
    await pumpMap(tester, client, now: now);

    expect(find.byKey(const Key('admin_map_canvas')), findsOneWidget);
    expect(find.byKey(const Key('map_token_hint')), findsOneWidget);
    expect(find.text('1 of 2 team(s) reporting'), findsOneWidget);
    expect(find.text('Blue Team'), findsOneWidget);
    expect(find.textContaining('1m ago'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Red Team'), 300);
    expect(find.text('Red Team'), findsOneWidget);
    expect(find.text('No position yet'), findsOneWidget);
    expect(client.positionCalls, 1);
  });

  testWidgets('an injected surface replaces the fallback canvas', (
    tester,
  ) async {
    final client = FakeAdminMapClient();
    await pumpMap(
      tester,
      client,
      surfaceBuilder: (context, positions, now) {
        return ColoredBox(
          key: const Key('fake_map_surface'),
          color: Colors.black,
          child: Text('${positions.length}'),
        );
      },
    );

    expect(find.byKey(const Key('fake_map_surface')), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.byKey(const Key('admin_map_canvas')), findsNothing);
    expect(find.byKey(const Key('map_token_hint')), findsNothing);
  });

  testWidgets('an empty position list keeps the team legend', (tester) async {
    final client = FakeAdminMapClient()..positionRows = [];
    await pumpMap(tester, client);

    expect(find.byKey(const Key('map_empty')), findsOneWidget);
    expect(find.text('No positions reported yet.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('No position yet').first, 300);
    expect(find.text('No position yet'), findsNWidgets(2));
  });

  testWidgets('a positions failure offers a retry', (tester) async {
    final client = FakeAdminMapClient()
      ..positionsError = const PostgrestException(message: 'not_admin');
    await pumpMap(tester, client);

    expect(
      find.text('Only an admin can see every team position.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('map_retry')), findsOneWidget);

    client.positionsError = null;
    await tester.tap(find.byKey(const Key('map_retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('admin_map_canvas')), findsOneWidget);
  });
}
