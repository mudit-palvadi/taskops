import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/home_cubit.dart';
import 'package:player/features/home/home_screen.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/ui/theme.dart';

import '../../support/fixtures.dart';

class _FakeRepository implements SnapshotRepository {
  _FakeRepository({this.failure, this.json});

  final String? failure;
  final Map<String, dynamic>? json;

  @override
  Future<GameSnapshot> fetch() async {
    if (failure != null) throw SnapshotFailure(failure!);
    return GameSnapshot.fromJson(json ?? snapshotJson());
  }
}

Map<String, dynamic> _phase(String phase) {
  final json = snapshotJson();
  (json['event'] as Map)['phase'] = phase;
  return json;
}

Future<void> _pump(WidgetTester tester, Map<String, dynamic> json) async {
  final cubit = HomeCubit(_FakeRepository(json: json));
  await cubit.load();

  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: BlocProvider.value(value: cubit, child: const HomeScreen()),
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
        home: BlocProvider.value(value: cubit, child: const HomeScreen()),
      ),
    );

    expect(find.text('Blue Falcons'), findsOneWidget);
    expect(find.text('Riddle in progress'), findsOneWidget);
    expect(find.text('Find the red door.'), findsWidgets);
    expect(find.text('Paused riddles'), findsOneWidget);
    expect(find.text('Find the blue door.'), findsWidgets);
    expect(find.text('Zone A1'), findsOneWidget);
    expect(find.text('Zone A2'), findsOneWidget);
    expect(find.text('Gate'), findsOneWidget);
  });

  testWidgets('shows an error with retry', (tester) async {
    final cubit = HomeCubit(_FakeRepository(failure: 'No connection'));
    await cubit.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: BlocProvider.value(value: cubit, child: const HomeScreen()),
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
    expect(find.text('Blue Falcons'), findsOneWidget);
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

  testWidgets('a zone header opens the zone sheet', (tester) async {
    await _pump(tester, snapshotJson());

    await tester.tap(find.text('Zone A1'));
    await tester.pumpAndSettle();

    expect(find.text('Riddles in this zone'), findsOneWidget);
    expect(find.text('Zone A1'), findsNWidgets(2));
  });
}
