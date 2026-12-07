import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/home_cubit.dart';
import 'package:player/features/home/home_screen.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/ui/theme.dart';
import 'package:player/ui/tokens.dart';

import '../../support/fixtures.dart';

class _FakeRepository implements SnapshotRepository {
  _FakeRepository({this.failure, this.json, this.stale = false});

  final String? failure;
  final Map<String, dynamic>? json;
  final bool stale;

  @override
  Future<GameSnapshot> fetch() async {
    if (failure != null) throw SnapshotFailure(failure!);
    final snapshot = GameSnapshot.fromJson(json ?? snapshotJson());
    return stale ? snapshot.copyWith(stale: true) : snapshot;
  }
}

Map<String, dynamic> _phase(String phase) {
  final json = snapshotJson();
  (json['event'] as Map)['phase'] = phase;
  return json;
}

Future<void> _pump(
  WidgetTester tester,
  Map<String, dynamic> json, {
  bool stale = false,
  DateTime Function()? now,
}) async {
  final cubit = HomeCubit(_FakeRepository(json: json, stale: stale));
  await cubit.load();

  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: BlocProvider.value(
        value: cubit,
        child: HomeScreen(now: now, blackoutTickInterval: null),
      ),
    ),
  );
}

void main() {
  testWidgets('renders the team, active riddle, paused riddle, and zones', (
    tester,
  ) async {
    final cubit = HomeCubit(_FakeRepository());
    await cubit.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: BlocProvider.value(
          value: cubit,
          child: const HomeScreen(blackoutTickInterval: null),
        ),
      ),
    );

    expect(find.text('TASKOPS'), findsOneWidget);
    expect(find.text('120'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.text('Blue Falcons'), findsNothing);
    expect(find.text('Find the red door.'), findsOneWidget);
    expect(find.text('In progress · 1:33'), findsOneWidget);
    expect(find.text('Find the blue door.'), findsOneWidget);
    expect(find.text('Paused · 4:00'), findsOneWidget);
    expect(find.textContaining('Zone '), findsNothing);
  });

  testWidgets('one list colours riddles by state, in-progress first', (
    tester,
  ) async {
    final json = snapshotJson();
    json['tasks'] = [
      ...json['tasks'] as List,
      {
        'id': 't3',
        'zone_id': 'z1',
        'state': 'completed',
        'riddle_md': 'Done riddle.',
        'gate_required': false,
      },
      {
        'id': 't4',
        'zone_id': 'z2',
        'state': 'unlocked',
        'riddle_md': 'Gated riddle.',
        'gate_required': true,
        'gate_passed': false,
      },
    ];
    await _pump(tester, json);

    Color? colorOf(String text) =>
        tester.widget<Text>(find.text(text)).style?.color;
    expect(colorOf('Find the red door.'), OpsColors.taskStarted);
    expect(colorOf('Find the blue door.'), OpsColors.orange);
    expect(colorOf('Gated riddle.'), OpsColors.taskTodo);
    expect(colorOf('Done riddle.'), OpsColors.taskDone);

    final order = [
      'Find the red door.',
      'Find the blue door.',
      'Gated riddle.',
      'Done riddle.',
    ].map((text) => tester.getTopLeft(find.text(text)).dy).toList();
    expect(order, [...order]..sort());

    expect(find.text('Gate'), findsOneWidget);
    final done = find.ancestor(
      of: find.text('Done riddle.'),
      matching: find.byType(ListTile),
    );
    expect(tester.widget<ListTile>(done).onTap, isNull);
  });

  testWidgets('a blacked-out zone does not mark its riddles', (tester) async {
    final json = snapshotJson();
    ((json['zones'] as List).first as Map)['state'] = 'blacked_out';
    await _pump(tester, json);

    expect(find.text('Find the red door.'), findsOneWidget);
    expect(find.textContaining('lacked out'), findsNothing);
  });

  testWidgets('shows an error with retry', (tester) async {
    final cubit = HomeCubit(_FakeRepository(failure: 'No connection'));
    await cubit.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: BlocProvider.value(
          value: cubit,
          child: const HomeScreen(blackoutTickInterval: null),
        ),
      ),
    );

    expect(find.text('No connection'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('lobby shows the start-soon state', (tester) async {
    await _pump(tester, _phase('lobby'));

    expect(find.text('The event starts soon'), findsOneWidget);
    expect(find.text('Riddle in progress'), findsNothing);
    expect(find.text('Find the red door.'), findsNothing);
    expect(find.text('TASKOPS'), findsOneWidget);
  });

  testWidgets('published shows the final standings and own result', (
    tester,
  ) async {
    await _pump(tester, _phase('published'));

    expect(find.text('Event ended'), findsOneWidget);
    expect(find.text('You finished #1 with 430 pts'), findsOneWidget);
    expect(find.text('Final standings'), findsOneWidget);
    expect(find.byTooltip('Map'), findsNothing);
  });

  testWidgets('frozen marks the standings provisional', (tester) async {
    await _pump(tester, _phase('frozen'));

    expect(find.text('Play closed'), findsOneWidget);
    expect(find.text('Provisional standings'), findsOneWidget);
  });

  testWidgets('paused disables resuming a paused riddle', (tester) async {
    await _pump(tester, _phase('paused'));

    expect(find.textContaining('The event is paused'), findsOneWidget);

    final pausedTile = find.byWidgetPredicate(
      (widget) =>
          widget is ListTile &&
          widget.title is Text &&
          (widget.title! as Text).data == 'Find the blue door.' &&
          widget.subtitle is Text &&
          ((widget.subtitle! as Text).data ?? '').startsWith('Paused'),
    );
    expect(pausedTile, findsOneWidget);
    expect(tester.widget<ListTile>(pausedTile).onTap, isNull);
  });

  testWidgets('a cached snapshot shows the offline banner', (tester) async {
    await _pump(tester, snapshotJson(), stale: true);

    expect(find.textContaining('Offline'), findsOneWidget);
  });

  testWidgets('the home shows the countdown to the next rotation', (
    tester,
  ) async {
    await _pump(
      tester,
      snapshotJson(),
      now: () => DateTime.utc(2026, 12, 2, 9, 10),
    );

    expect(find.text('Next zone blackout'), findsOneWidget);
    expect(find.text('10:00'), findsOneWidget);
  });

  testWidgets('the home shows an active rotation and its locked zones', (
    tester,
  ) async {
    final json = snapshotJson();
    json['blackouts'] = [
      {
        'zone_ids': ['z1'],
        'ends_at': '2026-12-02T09:12:00Z',
        'reason': 'rotation',
      },
    ];

    await _pump(tester, json, now: () => DateTime.utc(2026, 12, 2, 9, 10));

    expect(find.text('Zone blackout active'), findsOneWidget);
    expect(find.text('1 zone is locked.'), findsOneWidget);
    expect(find.text('2:00'), findsOneWidget);
  });
}
