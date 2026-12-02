import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/game_snapshot.dart';

import '../support/fixtures.dart';

void main() {
  test('parses the snapshot contract', () {
    final snapshot = GameSnapshot.fromJson(snapshotJson());

    expect(snapshot.event.phase, 'live');
    expect(snapshot.team.name, 'Blue Falcons');
    expect(snapshot.team.points, 430);
    expect(snapshot.session?.taskId, 't1');
    expect(snapshot.session?.elapsedSeconds, 93);
    expect(snapshot.pausedSessions.single.taskId, 't2');
    expect(snapshot.zones.length, 2);
    expect(snapshot.tasksForZone('z1').single.riddleMd, 'Find the red door.');
    expect(snapshot.zoneById('z1')?.label, 'A1');
    expect(snapshot.taskById('t2')?.gateRequired, isTrue);
    expect(snapshot.taskById('t1')?.lat, 12.9716);
    expect(snapshot.leaderboard.selfRank, 1);
    expect(snapshot.raw, isNotNull);
    expect(snapshot.stale, isFalse);
  });

  test('a cached snapshot can be marked stale', () {
    final snapshot = GameSnapshot.fromJson(snapshotJson());

    final stale = snapshot.copyWith(stale: true);

    expect(stale.stale, isTrue);
    expect(stale.raw, isNotNull);
    expect(stale.team.name, snapshot.team.name);
    expect(stale.tasks.length, snapshot.tasks.length);
  });

  test('masks leaderboard points when the server sends null', () {
    final json = snapshotJson();
    json['leaderboard'] = {
      'top': [
        {'rank': 1, 'name': 'Hidden', 'points': null},
      ],
      'self': {'rank': 4, 'points': 430},
    };

    final snapshot = GameSnapshot.fromJson(json);

    expect(snapshot.leaderboard.top.single.points, isNull);
    expect(snapshot.leaderboard.top.single.name, 'Hidden');
    expect(snapshot.leaderboard.selfRank, 4);
  });
}
