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
  List<String>? mapResult,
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
            child: TextButton(
              key: const ValueKey('close-map'),
              onPressed: () => context.pop<List<String>>(mapResult),
              child: const Text('close map'),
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

Future<void> _openFallbackList(WidgetTester tester) async {
  await tester.tap(find.text('Pick zones from a list'));
  await tester.pumpAndSettle();
}

Future<void> _openMapAndClose(WidgetTester tester) async {
  await tester.tap(find.text('Choose zones on the map'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('close-map')));
  await tester.pumpAndSettle();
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
  testWidgets('shows the available power and both sabotage options', (
    tester,
  ) async {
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
    expect(find.text('Coming soon'), findsNothing);
    expect(
      find.byKey(const ValueKey('sabotage-option-reactor')),
      findsOneWidget,
    );
    expect(find.text('Pick zones from a list'), findsOneWidget);

    final use = find.byKey(const ValueKey('sabotage-use'));
    await tester.scrollUntilVisible(use, 200);
    final button = tester.widget<FilledButton>(use);
    expect(button.onPressed, isNull);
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
      mapResult: ['z2', 'z1'],
    );

    await tester.tap(find.text('Choose zones on the map'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('close-map')));
    await tester.pumpAndSettle();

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
    expect(find.text('Choose zones on the map'), findsNothing);
    expect(find.text('Pick zones from a list'), findsNothing);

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
    );

    await _openFallbackList(tester);
    final first = find.byKey(const ValueKey('sabotage-zone-z1'));
    await tester.scrollUntilVisible(first, 150);
    await tester.ensureVisible(first);
    await tester.pumpAndSettle();
    await tester.tap(first);
    await tester.pumpAndSettle();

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

  testWidgets('a null map result falls back to the multi-select list', (
    tester,
  ) async {
    final sabotage = _FakeSabotage();
    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson()),
      sabotage: sabotage,
    );

    await _openMapAndClose(tester);

    final first = find.byKey(const ValueKey('sabotage-zone-z1'));
    final third = find.byKey(const ValueKey('sabotage-zone-z3'));
    await tester.scrollUntilVisible(first, 150);
    await tester.tap(first);
    await tester.scrollUntilVisible(third, 150);
    await tester.tap(third);
    await tester.pumpAndSettle();

    await _useZoneBlock(tester);

    expect(sabotage.calls.single.zoneIds, ['z1', 'z3']);
    expect(find.text('Sabotage deployed'), findsOneWidget);
  });

  testWidgets('no more than three zones can be selected', (tester) async {
    final sabotage = _FakeSabotage();
    await _pump(
      tester,
      snapshots: _FakeSnapshots(_sabotageJson(zoneCount: 4)),
      sabotage: sabotage,
    );

    await _openFallbackList(tester);

    for (final id in ['z1', 'z2', 'z3']) {
      final chip = find.byKey(ValueKey('sabotage-zone-$id'));
      await tester.scrollUntilVisible(chip, 150);
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }

    final fourth = find.byKey(const ValueKey('sabotage-zone-z4'));
    await tester.scrollUntilVisible(fourth, 150);
    await tester.tap(fourth);
    await tester.pumpAndSettle();

    expect(find.text('Choose at most three zones.'), findsOneWidget);
    expect(find.byKey(const ValueKey('sabotage-selected-z4')), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await _useZoneBlock(tester);

    expect(sabotage.calls.single.zoneIds, ['z1', 'z2', 'z3']);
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
    );

    await _openFallbackList(tester);
    final first = find.byKey(const ValueKey('sabotage-zone-z1'));
    await tester.scrollUntilVisible(first, 150);
    await tester.tap(first);
    await tester.pumpAndSettle();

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
    );

    await _openFallbackList(tester);
    final first = find.byKey(const ValueKey('sabotage-zone-z1'));
    await tester.scrollUntilVisible(first, 150);
    await tester.ensureVisible(first);
    await tester.pumpAndSettle();
    await tester.tap(first);
    await tester.pumpAndSettle();

    final use = find.byKey(const ValueKey('sabotage-use'));
    await tester.scrollUntilVisible(use, 200);
    await tester.tap(use);
    await tester.pumpAndSettle();

    expect(find.text('Use zone block?'), findsOneWidget);
    expect(find.text('Use sabotage'), findsOneWidget);
  });
}
