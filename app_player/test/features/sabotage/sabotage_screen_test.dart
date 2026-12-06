import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/features/sabotage/sabotage_repository.dart';
import 'package:player/features/sabotage/sabotage_screen.dart';
import 'package:player/ui/theme.dart';

import '../../support/fixtures.dart';

class _FakeSnapshots implements SnapshotRepository {
  _FakeSnapshots(this.json);

  final Map<String, dynamic> json;
  int fetches = 0;

  @override
  Future<GameSnapshot> fetch() async {
    fetches += 1;
    return GameSnapshot.fromJson(json);
  }
}

class _FakeSabotage implements SabotageRepository {
  _FakeSabotage({this.failure});

  String? failure;
  final calls = <({String kind, List<String> zoneIds})>[];

  @override
  Future<SabotageResult> useImposter({
    required String kind,
    required List<String> zoneIds,
  }) async {
    calls.add((kind: kind, zoneIds: [...zoneIds]));
    if (failure != null) throw SabotageFailure(failure!);
    return SabotageResult(
      sabotageId: 'sb1',
      kind: kind,
      endsAt: DateTime.utc(2026, 12, 2, 9, 10),
    );
  }
}

class _MapResult {
  _MapResult([this.value]);

  List<String>? value;
}

Map<String, dynamic> _sabotageJson({
  bool isImposter = true,
  Map<String, dynamic>? sabotage,
  int zoneCount = 3,
}) {
  final json = snapshotJson();
  final team = json['team'] as Map;
  team['is_imposter'] = isImposter;
  team['sabotage'] = sabotage;
  final zones = json['zones'] as List;
  for (var i = zones.length; i < zoneCount; i++) {
    zones.add({
      'id': 'z${i + 1}',
      'q': i,
      'r': 0,
      'label': 'A${i + 1}',
      'state': 'normal',
      'has_unread_riddle': false,
      'geom': <String, dynamic>{},
    });
  }
  return json;
}

Future<void> _pump(
  WidgetTester tester, {
  required _FakeSnapshots snapshots,
  required _FakeSabotage sabotage,
  _MapResult? map,
}) async {
  final router = GoRouter(
    initialLocation: '/sabotage',
    routes: [
      GoRoute(
        path: '/sabotage',
        builder: (context, state) => const SabotageScreen(),
      ),
      GoRoute(
        path: '/map',
        builder: (context, state) => Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(state.uri.toString(), key: const ValueKey('map-uri')),
                TextButton(
                  key: const ValueKey('close-map'),
                  onPressed: () => context.pop<List<String>>(map?.value),
                  child: const Text('close map'),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<SnapshotRepository>.value(value: snapshots),
        RepositoryProvider<SabotageRepository>.value(value: sabotage),
      ],
      child: MaterialApp.router(theme: buildAppTheme(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openMap(WidgetTester tester) async {
  final pick = find.byKey(const ValueKey('sabotage-pick-map'));
  await tester.scrollUntilVisible(pick, 200);
  await tester.tap(pick);
  await tester.pumpAndSettle();
}

Future<void> _closeMap(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('close-map')));
  await tester.pumpAndSettle();
}

Future<void> _pickZones(WidgetTester tester) async {
  await _openMap(tester);
  await _closeMap(tester);
}

Future<void> _useZoneBlock(WidgetTester tester) async {
  final use = find.byKey(const ValueKey('sabotage-use'));
  await tester.scrollUntilVisible(use, 200);
  await tester.tap(use);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('sabotage-confirm')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows map-only zone picking and disables use until zones are '
      'picked', (tester) async {
    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson()),
      sabotage: _FakeSabotage(),
    );

    expect(find.text('Imposter power available'), findsOneWidget);
    expect(find.text('Zone block'), findsOneWidget);
    expect(find.textContaining('Blocks 1–3 zones'), findsOneWidget);
    expect(find.text('Reactor meltdown'), findsOneWidget);
    expect(find.textContaining('opens two sites'), findsOneWidget);

    expect(find.text('Choose 1-3 zones on the map'), findsOneWidget);
    expect(find.text('No zones selected yet.'), findsOneWidget);
    expect(find.text('Select zones on map'), findsOneWidget);
    expect(find.byKey(const ValueKey('sabotage-pick-map')), findsOneWidget);

    // The old numbered/checkbox zone list is gone.
    expect(find.text('Pick zones from a list'), findsNothing);
    expect(find.text('Hide zone list'), findsNothing);
    expect(find.byType(FilterChip), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.byKey(const ValueKey('sabotage-zone-z1')), findsNothing);

    // The picker only opens from the button, never on load.
    expect(find.byKey(const ValueKey('map-uri')), findsNothing);

    final use = find.byKey(const ValueKey('sabotage-use'));
    await tester.scrollUntilVisible(use, 200);
    expect(tester.widget<FilledButton>(use).onPressed, isNull);
  });

  testWidgets('the map button opens the zone picker and returns chips', (
    tester,
  ) async {
    final map = _MapResult(['z2', 'z1']);
    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson()),
      sabotage: _FakeSabotage(),
      map: map,
    );

    await _openMap(tester);

    expect(find.text('/map?mode=zone_pick&max=3'), findsOneWidget);

    await _closeMap(tester);

    expect(find.byKey(const ValueKey('sabotage-selected-z1')), findsOneWidget);
    expect(find.byKey(const ValueKey('sabotage-selected-z2')), findsOneWidget);
    expect(find.text('Zone A1'), findsOneWidget);
    expect(find.text('Zone A2'), findsOneWidget);
    expect(find.text('No zones selected yet.'), findsNothing);

    final use = find.byKey(const ValueKey('sabotage-use'));
    await tester.scrollUntilVisible(use, 200);
    expect(tester.widget<FilledButton>(use).onPressed, isNotNull);
  });

  testWidgets('selected zones can be removed and use disables when empty', (
    tester,
  ) async {
    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson()),
      sabotage: _FakeSabotage(),
      map: _MapResult(['z1', 'z2']),
    );

    await _pickZones(tester);

    final firstChip = find.byKey(const ValueKey('sabotage-selected-z1'));
    final secondChip = find.byKey(const ValueKey('sabotage-selected-z2'));
    expect(firstChip, findsOneWidget);
    expect(secondChip, findsOneWidget);

    final removeSecond = find.byKey(const ValueKey('sabotage-remove-z2'));
    await tester.scrollUntilVisible(removeSecond, 150);
    await tester.tap(removeSecond);
    await tester.pumpAndSettle();

    expect(secondChip, findsNothing);
    expect(firstChip, findsOneWidget);

    final removeFirst = find.byKey(const ValueKey('sabotage-remove-z1'));
    await tester.scrollUntilVisible(removeFirst, 150);
    await tester.tap(removeFirst);
    await tester.pumpAndSettle();

    expect(firstChip, findsNothing);
    expect(find.text('No zones selected yet.'), findsOneWidget);

    final use = find.byKey(const ValueKey('sabotage-use'));
    await tester.scrollUntilVisible(use, 200);
    expect(tester.widget<FilledButton>(use).onPressed, isNull);
  });

  testWidgets('cancelling the map keeps the zones picked earlier', (
    tester,
  ) async {
    final map = _MapResult(['z1', 'z2']);
    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson()),
      sabotage: _FakeSabotage(),
      map: map,
    );

    await _pickZones(tester);
    expect(find.byKey(const ValueKey('sabotage-selected-z1')), findsOneWidget);
    expect(find.byKey(const ValueKey('sabotage-selected-z2')), findsOneWidget);

    map.value = null;
    await _pickZones(tester);

    expect(find.byKey(const ValueKey('sabotage-selected-z1')), findsOneWidget);
    expect(find.byKey(const ValueKey('sabotage-selected-z2')), findsOneWidget);
    expect(find.byKey(const ValueKey('sabotage-zone-error')), findsNothing);
  });

  testWidgets('empty or stale map results show an inline error, not a list', (
    tester,
  ) async {
    final map = _MapResult([]);
    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson()),
      sabotage: _FakeSabotage(),
      map: map,
    );

    await _pickZones(tester);

    expect(find.text('No zones were selected on the map.'), findsOneWidget);
    expect(find.byKey(const ValueKey('sabotage-zone-error')), findsOneWidget);
    expect(find.byType(FilterChip), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('Pick zones from a list'), findsNothing);

    map.value = ['gone'];
    await _pickZones(tester);

    expect(find.text('Those zones are no longer available.'), findsOneWidget);
    expect(find.byType(FilterChip), findsNothing);
    expect(find.byType(Checkbox), findsNothing);

    final use = find.byKey(const ValueKey('sabotage-use'));
    await tester.scrollUntilVisible(use, 200);
    expect(tester.widget<FilledButton>(use).onPressed, isNull);
  });

  testWidgets('no more than three zones can be selected from the map', (
    tester,
  ) async {
    final sabotage = _FakeSabotage();
    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson(zoneCount: 4)),
      sabotage: sabotage,
      map: _MapResult(['z1', 'z2', 'z3', 'z4']),
    );

    await _pickZones(tester);

    expect(find.byKey(const ValueKey('sabotage-selected-z1')), findsOneWidget);
    expect(find.byKey(const ValueKey('sabotage-selected-z2')), findsOneWidget);
    expect(find.byKey(const ValueKey('sabotage-selected-z3')), findsOneWidget);
    expect(find.byKey(const ValueKey('sabotage-selected-z4')), findsNothing);

    await _useZoneBlock(tester);

    expect(sabotage.calls.single.zoneIds, ['z1', 'z2', 'z3']);
    expect(find.text('Sabotage deployed'), findsOneWidget);
  });

  testWidgets('the map route selects zones and deploys the block', (
    tester,
  ) async {
    final snapshots = _FakeSnapshots(_sabotageJson());
    final sabotage = _FakeSabotage();
    await _pump(
      tester,
      snapshots: snapshots,
      sabotage: sabotage,
      map: _MapResult(['z2', 'z1']),
    );

    await _pickZones(tester);

    expect(find.byKey(const ValueKey('sabotage-selected-z1')), findsOneWidget);
    expect(find.byKey(const ValueKey('sabotage-selected-z2')), findsOneWidget);

    await _useZoneBlock(tester);

    expect(sabotage.calls, hasLength(1));
    expect(sabotage.calls.single.kind, 'zone_lockout');
    expect(sabotage.calls.single.zoneIds, ['z1', 'z2']);
    expect(find.text('Sabotage deployed'), findsOneWidget);
    final localEnd = DateTime.utc(2026, 12, 2, 9, 10).toLocal();
    final endLabel =
        '${localEnd.hour.toString().padLeft(2, '0')}:'
        '${localEnd.minute.toString().padLeft(2, '0')}';
    expect(find.textContaining('until $endLabel'), findsOneWidget);
    expect(snapshots.fetches, 2);
  });

  testWidgets('the reactor meltdown starts without zone selection', (
    tester,
  ) async {
    final snapshots = _FakeSnapshots(_sabotageJson());
    final sabotage = _FakeSabotage();
    await _pump(tester, snapshots: snapshots, sabotage: sabotage);

    await tester.tap(find.byKey(const ValueKey('sabotage-option-reactor')));
    await tester.pumpAndSettle();

    expect(find.text('Meltdown consequence'), findsOneWidget);
    expect(find.textContaining('two red sites'), findsOneWidget);
    expect(find.text('Choose 1-3 zones on the map'), findsNothing);
    expect(find.text('Select zones on map'), findsNothing);
    expect(find.text('Pick zones from a list'), findsNothing);
    expect(find.byType(InputChip), findsNothing);

    final use = find.byKey(const ValueKey('sabotage-use'));
    await tester.scrollUntilVisible(use, 200);
    expect(find.text('Start meltdown'), findsOneWidget);
    await tester.tap(use);
    await tester.pumpAndSettle();

    expect(find.text('Start the meltdown?'), findsOneWidget);
    expect(find.text('Zone A1'), findsNothing);
    expect(find.byKey(const ValueKey('sabotage-confirm')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sabotage-confirm')));
    await tester.pumpAndSettle();

    expect(sabotage.calls, hasLength(1));
    expect(sabotage.calls.single.kind, 'reactor');
    expect(sabotage.calls.single.zoneIds, isEmpty);
    expect(find.text('Meltdown started'), findsOneWidget);
    expect(find.textContaining('Meltdown active until'), findsOneWidget);
    expect(find.text('Blocked zones'), findsNothing);
    expect(find.textContaining('both meltdown sites'), findsOneWidget);
    expect(snapshots.fetches, 2);
  });

  testWidgets('a zone selection does not leak into the reactor result', (
    tester,
  ) async {
    final sabotage = _FakeSabotage();
    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson()),
      sabotage: sabotage,
      map: _MapResult(['z1']),
    );

    await _pickZones(tester);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 900));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sabotage-option-reactor')));
    await tester.pumpAndSettle();

    final use = find.byKey(const ValueKey('sabotage-use'));
    await tester.scrollUntilVisible(use, 200);
    await tester.tap(use);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sabotage-confirm')));
    await tester.pumpAndSettle();

    expect(sabotage.calls.single.kind, 'reactor');
    expect(sabotage.calls.single.zoneIds, isEmpty);
    expect(find.text('Meltdown started'), findsOneWidget);
    expect(find.text('Blocked zones'), findsNothing);
  });

  testWidgets('an existing sabotage shows the power as used', (tester) async {
    await _pump(
      tester,
      snapshots: _FakeSnapshots(
        _sabotageJson(
          sabotage: {
            'id': 'sb1',
            'kind': 'zone_lockout',
            'state': 'active',
            'ends_at': '2026-12-02T09:10:00Z',
          },
        ),
      ),
      sabotage: _FakeSabotage(),
    );

    expect(find.text('Imposter power active'), findsOneWidget);
    expect(find.text('Zone block'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.textContaining('Ends at'), findsOneWidget);
    expect(find.text('Back to home'), findsOneWidget);
    expect(find.byKey(const ValueKey('sabotage-use')), findsNothing);
  });

  testWidgets('an existing reactor shows the active meltdown', (tester) async {
    await _pump(
      tester,
      snapshots: _FakeSnapshots(
        _sabotageJson(
          sabotage: {
            'id': 'sb2',
            'kind': 'reactor',
            'state': 'active',
            'ends_at': '2026-12-02T09:10:00Z',
          },
        ),
      ),
      sabotage: _FakeSabotage(),
    );

    expect(find.text('Reactor meltdown'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.textContaining('both meltdown sites'), findsOneWidget);
    expect(find.textContaining('blocked zone'), findsNothing);
    expect(find.byKey(const ValueKey('sabotage-use')), findsNothing);
  });

  testWidgets('a non-imposter team cannot use sabotage', (tester) async {
    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson(isImposter: false)),
      sabotage: _FakeSabotage(),
    );

    expect(
      find.text('Only the imposter team can use sabotage.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('sabotage-use')), findsNothing);
  });

  testWidgets('a rejected sabotage explains why and keeps the sheet open', (
    tester,
  ) async {
    final sabotage = _FakeSabotage(
      failure: sabotageFailureMessage('no_imposter_power'),
    );
    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson()),
      sabotage: sabotage,
      map: _MapResult(['z1']),
    );

    await _pickZones(tester);
    await _useZoneBlock(tester);

    expect(find.text('Use zone block?'), findsOneWidget);
    expect(
      find.text('Your imposter power has already been used.'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Sabotage deployed'), findsNothing);
  });

  testWidgets('a meltdown config error is shown on the reactor sheet', (
    tester,
  ) async {
    final sabotage = _FakeSabotage(
      failure: sabotageFailureMessage('meltdown_config'),
    );
    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson()),
      sabotage: sabotage,
    );

    await tester.tap(find.byKey(const ValueKey('sabotage-option-reactor')));
    await tester.pumpAndSettle();
    final use = find.byKey(const ValueKey('sabotage-use'));
    await tester.scrollUntilVisible(use, 200);
    await tester.tap(use);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sabotage-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('Start the meltdown?'), findsOneWidget);
    expect(
      find.text('The meltdown is not available right now.'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Meltdown started'), findsNothing);
  });

  testWidgets('the sabotage flow fits a phone screen', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson()),
      sabotage: _FakeSabotage(),
      map: _MapResult(['z1', 'z2', 'z3']),
    );

    await _pickZones(tester);

    final use = find.byKey(const ValueKey('sabotage-use'));
    await tester.scrollUntilVisible(use, 200);
    await tester.tap(use);
    await tester.pumpAndSettle();

    expect(find.text('Use zone block?'), findsOneWidget);
    expect(find.text('Use sabotage'), findsOneWidget);
  });
}
