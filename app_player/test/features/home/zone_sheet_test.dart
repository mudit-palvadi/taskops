import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/zone_sheet.dart';
import 'package:player/ui/theme.dart';

import '../../support/fixtures.dart';

void main() {
  testWidgets('lists the zone riddles and opens a playable task', (
    tester,
  ) async {
    final snapshot = buildSnapshot();
    final zone = snapshot.zoneById('z1')!;
    TaskView? opened;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: ZoneSheet(
            zone: zone,
            tasks: snapshot.tasksForZone('z1'),
            onOpen: (task) => opened = task,
          ),
        ),
      ),
    );

    expect(find.text('This area'), findsOneWidget);
    expect(find.text('Riddles in this area'), findsOneWidget);
    expect(find.text('Red Door'), findsOneWidget);
    expect(find.text('Find the red door.'), findsNothing);
    expect(find.text('Arrived'), findsOneWidget);
    expect(find.textContaining('12.9716'), findsNothing);

    await tester.tap(find.text('Red Door'));
    expect(opened?.id, 't1');
  });

  testWidgets('a gate-locked task explains what blocks it', (tester) async {
    final snapshot = buildSnapshot();
    final zone = snapshot.zoneById('z2')!;
    TaskView? opened;
    TaskView? gated;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: ZoneSheet(
            zone: zone,
            tasks: snapshot.tasksForZone('z2'),
            onOpen: (task) => opened = task,
            onGate: (task) => gated = task,
          ),
        ),
      ),
    );

    expect(find.text('Clear the gate first.'), findsOneWidget);
    expect(find.text('Gate'), findsOneWidget);

    await tester.tap(find.text('Blue Door'));
    expect(opened, isNull);
    expect(gated?.id, 't2');
  });

  testWidgets('a completed riddle cannot be opened', (tester) async {
    const task = TaskView(
      id: 't3',
      zoneId: 'z1',
      riddleMd: 'Find the green door.',
      name: 'Green Door',
      state: TaskState.completed,
      basePoints: 50,
      lat: null,
      lng: null,
      gateRequired: false,
      gatePassed: false,
    );
    final snapshot = buildSnapshot();
    final zone = snapshot.zoneById('z1')!;
    TaskView? opened;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: ZoneSheet(
            zone: zone,
            tasks: const [task],
            onOpen: (task) => opened = task,
          ),
        ),
      ),
    );

    expect(find.text('Completed'), findsOneWidget);

    await tester.tap(find.text('Green Door'));
    expect(opened, isNull);
  });
}
