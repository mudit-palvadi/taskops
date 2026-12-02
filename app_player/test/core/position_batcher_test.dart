import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/position/position_batcher.dart';
import 'package:player/domain/position_fix.dart';

PositionFix _fix(double lat) {
  return PositionFix(
    lat: lat,
    lng: 77.5946,
    recordedAt: DateTime.utc(2026, 12, 2, 9),
  );
}

void main() {
  test('does not flush below the batch size', () async {
    final batches = <List<PositionFix>>[];
    final batcher = PositionBatcher(
      onFlush: (fixes) async => batches.add(fixes),
      maxBatchSize: 3,
    );

    await batcher.add(_fix(1));
    await batcher.add(_fix(2));

    expect(batches, isEmpty);
    expect(batcher.pending, 2);
  });

  test('flushes when the batch size is reached', () async {
    final batches = <List<PositionFix>>[];
    final batcher = PositionBatcher(
      onFlush: (fixes) async => batches.add(fixes),
      maxBatchSize: 3,
    );

    await batcher.add(_fix(1));
    await batcher.add(_fix(2));
    await batcher.add(_fix(3));

    expect(batches.single.map((fix) => fix.lat), [1, 2, 3]);
    expect(batcher.pending, 0);
  });

  test('flush sends the remainder', () async {
    final batches = <List<PositionFix>>[];
    final batcher = PositionBatcher(
      onFlush: (fixes) async => batches.add(fixes),
      maxBatchSize: 10,
    );

    await batcher.add(_fix(4));
    await batcher.flush();

    expect(batches.single.map((fix) => fix.lat), [4]);
    expect(batcher.pending, 0);
  });

  test('a failed flush keeps the batch for the next attempt', () async {
    final batcher = PositionBatcher(
      onFlush: (_) async => throw Exception('offline'),
      maxBatchSize: 2,
    );

    await batcher.add(_fix(1));
    await expectLater(batcher.add(_fix(2)), throwsA(isA<Exception>()));

    expect(batcher.pending, 2);
  });
}
