import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/position_report.dart';

void main() {
  test('parses a full report', () {
    final report = PositionReport.fromJson({
      'accepted': 2,
      'zone_id': 'z1',
      'unlocked_task_ids': ['t1'],
      'arrived_task_ids': ['t1'],
      'visited_zone_ids': ['z1', 'z2'],
      'session_elapsed_seconds': 93,
    });

    expect(report.accepted, 2);
    expect(report.zoneId, 'z1');
    expect(report.unlockedTaskIds, ['t1']);
    expect(report.arrivedTaskIds, ['t1']);
    expect(report.visitedZoneIds, ['z1', 'z2']);
    expect(report.sessionElapsedSeconds, 93);
  });

  test('accepts a missing zone and elapsed time', () {
    final report = PositionReport.fromJson({
      'accepted': 1,
      'zone_id': null,
      'unlocked_task_ids': <String>[],
      'arrived_task_ids': <String>[],
      'session_elapsed_seconds': null,
    });

    expect(report.zoneId, isNull);
    expect(report.unlockedTaskIds, isEmpty);
    expect(report.visitedZoneIds, isEmpty);
    expect(report.sessionElapsedSeconds, isNull);
  });
}
