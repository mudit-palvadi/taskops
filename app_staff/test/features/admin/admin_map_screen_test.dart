import 'dart:async';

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
  DateTime Function()? clock,
  Duration? tickInterval,
  Duration? refreshInterval,
  Widget Function(BuildContext, AdminMapScene, DateTime)? surfaceBuilder,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildStaffTheme(),
      home: AdminMapScreen(
        repository: AdminMapRepository(client: client),
        clock: clock ?? (now == null ? null : () => now),
        tickInterval: tickInterval,
        refreshInterval: refreshInterval,
        surfaceBuilder: surfaceBuilder,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Map<String, dynamic> overlayFixture() {
  return {
    'lootboxes': [
      {
        'id': 'box-1',
        'zone_id': 'zone-1',
        'zone_label': 'Z33',
        'tier': 'rare',
        'status': 'available',
        'gate_required': true,
        'lat': 12.842,
        'lng': 80.153,
      },
    ],
    'tasks': [
      {
        'id': 'task-1',
        'zone_id': 'zone-1',
        'zone_label': 'Z33',
        'station_id': 'station-1',
        'station_name': 'Tennis Court',
        'riddle_md': 'Demo riddle: find the volunteer.',
        'gate_required': true,
        'lat': 12.8421,
        'lng': 80.1531,
      },
    ],
    'stations': [
      {
        'id': 'station-1',
        'name': 'Tennis Court',
        'lat': 12.8421,
        'lng': 80.1531,
        'volunteer_count': 1,
      },
    ],
    'zones': [
      {
        'id': 'zone-1',
        'label': 'Z33',
        'q': 1,
        'r': 2,
        'blackout_until': null,
        'geometry': {
          'type': 'Polygon',
          'coordinates': [
            [
              [80.152, 12.841],
              [80.154, 12.841],
              [80.154, 12.843],
              [80.152, 12.843],
              [80.152, 12.841],
            ],
          ],
        },
      },
    ],
  };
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
    expect(
      find.text('0 lootbox(es) · 0 riddle(s) · 0 station(s) · 0 zone(s)'),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(find.text('Blue Team'), 300);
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
      surfaceBuilder: (context, scene, now) {
        return ColoredBox(
          key: const Key('fake_map_surface'),
          color: Colors.black,
          child: Text('${scene.positions.length}'),
        );
      },
    );

    expect(find.byKey(const Key('fake_map_surface')), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.byKey(const Key('admin_map_canvas')), findsNothing);
    expect(find.byKey(const Key('map_token_hint')), findsNothing);
  });

  testWidgets('overlays reach the map and filter chips hide layers', (
    tester,
  ) async {
    final client = FakeAdminMapClient(overlays: overlayFixture());
    AdminMapScene? latest;
    await pumpMap(
      tester,
      client,
      surfaceBuilder: (context, scene, now) {
        latest = scene;
        return ColoredBox(
          key: const Key('fake_map_surface'),
          color: Colors.black,
          child: Text(
            '${scene.lootboxes.length}/'
            '${scene.tasks.length}/'
            '${scene.stations.length}/'
            '${scene.zones.length}',
          ),
        );
      },
    );

    expect(
      find.text('1 lootbox(es) · 1 riddle(s) · 1 station(s) · 1 zone(s)'),
      findsOneWidget,
    );
    expect(find.text('1/1/1/1'), findsOneWidget);
    expect(latest?.lootboxes.single.isRare, isTrue);
    expect(latest?.tasks.single.gateRequired, isTrue);

    await tester.tap(find.byKey(const Key('map_filter_lootboxes')));
    await tester.pumpAndSettle();
    expect(latest?.lootboxes, isEmpty);
    expect(find.text('0/1/1/1'), findsOneWidget);

    await tester.tap(find.byKey(const Key('map_filter_teams')));
    await tester.tap(find.byKey(const Key('map_filter_tasks')));
    await tester.tap(find.byKey(const Key('map_filter_stations')));
    await tester.tap(find.byKey(const Key('map_filter_zones')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_all_hidden')), findsOneWidget);
  });

  testWidgets('an empty position list keeps the team legend', (tester) async {
    final client = FakeAdminMapClient()..positionRows = [];
    await pumpMap(tester, client);

    expect(find.byKey(const Key('map_empty')), findsOneWidget);
    expect(find.text('No positions reported yet.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('No position yet').first, 300);
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pumpAndSettle();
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

  testWidgets('the clock ticker refreshes position ages', (tester) async {
    var now = DateTime.parse('2026-12-05T10:00:06Z');
    DateTime? surfacedNow;
    final client = FakeAdminMapClient();
    await pumpMap(
      tester,
      client,
      clock: () => now,
      tickInterval: const Duration(seconds: 1),
      surfaceBuilder: (context, scene, at) {
        surfacedNow = at;
        return const ColoredBox(
          key: Key('fake_map_surface'),
          color: Colors.black,
        );
      },
    );

    expect(surfacedNow, now);

    now = DateTime.parse('2026-12-05T10:00:09Z');
    await tester.pump(const Duration(seconds: 1));

    expect(surfacedNow, now);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the live map reloads positions on its refresh interval', (
    tester,
  ) async {
    final client = FakeAdminMapClient();
    await pumpMap(
      tester,
      client,
      refreshInterval: const Duration(seconds: 1),
    );

    expect(client.positionCalls, 1);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(client.positionCalls, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('switching events clears the previous event pins', (
    tester,
  ) async {
    final client = FakeAdminMapClient(
      events: [
        {'id': 'event-1', 'name': 'Event One', 'phase': 'live'},
        {'id': 'event-2', 'name': 'Event Two', 'phase': 'live'},
      ],
    );
    await pumpMap(tester, client);
    expect(find.text('1 of 2 team(s) reporting'), findsOneWidget);

    client.gate = Completer<void>();
    await tester.tap(find.byKey(const Key('map_event')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Event Two').last);
    await tester.pump();

    expect(find.text('0 of 0 team(s) reporting'), findsOneWidget);

    client.gate!.complete();
    client.gate = null;
    await tester.pumpAndSettle();

    expect(find.text('1 of 2 team(s) reporting'), findsOneWidget);
  });
}
