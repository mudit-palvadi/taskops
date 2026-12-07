import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/features/leaderboard/leaderboard_screen.dart';

import '../../support/fixtures.dart';

class _FakeRepository implements SnapshotRepository {
  _FakeRepository(this.json);

  final Map<String, dynamic> json;

  @override
  Future<GameSnapshot> fetch() async => GameSnapshot.fromJson(json);
}

Future<void> _pump(WidgetTester tester, Map<String, dynamic> json) async {
  await tester.pumpWidget(
    RepositoryProvider<SnapshotRepository>.value(
      value: _FakeRepository(json),
      child: const MaterialApp(home: LeaderboardScreen(refreshInterval: null)),
    ),
  );
  await tester.pumpAndSettle();
}

Map<String, dynamic> _twoTeams() {
  final json = snapshotJson();
  json['leaderboard'] = {
    'top': [
      {'rank': 1, 'name': 'Red Comets', 'points': 500},
      {'rank': 2, 'name': 'Blue Falcons', 'points': 430},
    ],
    'self': {'rank': 2, 'points': 430},
  };
  return json;
}

void main() {
  testWidgets('lists ranks, names, and points', (tester) async {
    await _pump(tester, snapshotJson());

    expect(find.text('Leaderboard'), findsOneWidget);
    expect(find.text('Blue Falcons'), findsOneWidget);
    expect(find.text('430 pts'), findsOneWidget);
  });

  testWidgets('highlights the team rank', (tester) async {
    await _pump(tester, _twoTeams());

    final own = tester.widget<ListTile>(
      find.byKey(const ValueKey('leaderboard-rank-2')),
    );
    final other = tester.widget<ListTile>(
      find.byKey(const ValueKey('leaderboard-rank-1')),
    );

    expect(own.selected, isTrue);
    expect(other.selected, isFalse);
  });

  testWidgets('a rank outside the top gets its own row', (tester) async {
    final json = snapshotJson();
    json['leaderboard'] = {
      'top': [
        {'rank': 1, 'name': 'Red Comets', 'points': 500},
        {'rank': 2, 'name': 'Green Giants', 'points': 410},
      ],
      'self': {'rank': 9, 'points': 120},
    };

    await _pump(tester, json);

    expect(find.byKey(const ValueKey('leaderboard-self')), findsOneWidget);
    expect(find.text('120 pts'), findsOneWidget);
  });

  testWidgets('rush masks the top three', (tester) async {
    final json = snapshotJson();
    (json['event'] as Map)['phase'] = 'rush';
    json['leaderboard'] = {
      'top': [
        {'rank': 1, 'name': 'Hidden', 'points': null},
      ],
      'self': {'rank': 1, 'points': 430},
    };

    await _pump(tester, json);

    expect(find.text('Hidden until the finish.'), findsOneWidget);
    expect(find.text('RUSH FEVER'), findsOneWidget);
    expect(find.text('Hidden'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
  });

  testWidgets('an empty board explains when it opens', (tester) async {
    final json = snapshotJson();
    json['leaderboard'] = {
      'top': <dynamic>[],
      'self': {'rank': 0, 'points': 0},
    };

    await _pump(tester, json);

    expect(
      find.text('The leaderboard opens when the event starts.'),
      findsOneWidget,
    );
  });
}
