import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/position/location_service.dart';
import 'package:player/core/position/location_tracker.dart';
import 'package:player/core/position/position_source.dart';
import 'package:player/domain/position_fix.dart';
import 'package:player/domain/position_report.dart';
import 'package:player/core/position/position_repository.dart';

PositionFix _fix(double lat) {
  return PositionFix(
    lat: lat,
    lng: 77.5946,
    recordedAt: DateTime.utc(2026, 12, 2, 9),
  );
}

class _FakeSource implements PositionSource {
  final controller = StreamController<PositionFix>.broadcast();

  @override
  Stream<PositionFix> watch() => controller.stream;
}

class _FakeRepository implements PositionRepository {
  final batches = <List<PositionFix>>[];

  @override
  Future<PositionReport> report(List<PositionFix> fixes) async {
    batches.add(fixes);
    return const PositionReport(
      accepted: 2,
      zoneId: 'z1',
      unlockedTaskIds: ['t1'],
      arrivedTaskIds: [],
      sessionElapsedSeconds: null,
    );
  }
}

void main() {
  test('sends a batch and reports the result', () async {
    final source = _FakeSource();
    final service = SharedLocationService(source);
    final repository = _FakeRepository();
    PositionReport? reported;

    final tracker = LocationTracker(
      service: service,
      repository: repository,
      onReported: (report) => reported = report,
      maxBatchSize: 2,
    )..start();
    service.start();

    source.controller.add(_fix(1));
    source.controller.add(_fix(2));
    await pumpEventQueue();

    expect(repository.batches.single.length, 2);
    expect(reported?.zoneId, 'z1');
    expect(reported?.unlockedTaskIds, ['t1']);

    await tracker.stop();
    await service.stop();
    await source.controller.close();
  });

  test('stop flushes the remainder', () async {
    final source = _FakeSource();
    final service = SharedLocationService(source);
    final repository = _FakeRepository();

    final tracker = LocationTracker(
      service: service,
      repository: repository,
      onReported: (_) {},
      maxBatchSize: 10,
    )..start();
    service.start();

    source.controller.add(_fix(3));
    await pumpEventQueue();

    await tracker.stop();
    await service.stop();
    await source.controller.close();

    expect(repository.batches.single.single.lat, 3);
  });
}
