import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/position/arrival_events.dart';

void main() {
  test('records arrivals and signals updates', () async {
    final events = ArrivalEvents();
    final updates = <void>[];
    final subscription = events.updates.listen(updates.add);

    final changed = events.addReport(
      zoneId: 'z1',
      arrived: const ['t1'],
      unlocked: const [],
    );

    expect(changed, isTrue);
    expect(events.hasArrived('t1'), isTrue);
    await pumpEventQueue();
    expect(updates, hasLength(1));

    await subscription.cancel();
    await events.close();
  });

  test('reset clears arrivals from the previous team or slot', () async {
    final events = ArrivalEvents();
    final updates = <void>[];
    final subscription = events.updates.listen(updates.add);
    events.addReport(
      zoneId: 'z1',
      arrived: const ['t1', 't2'],
      unlocked: const [],
    );

    events.reset();

    expect(events.hasArrived('t1'), isFalse);
    expect(events.hasArrived('t2'), isFalse);
    await pumpEventQueue();
    expect(updates, hasLength(2));

    await subscription.cancel();
    await events.close();
  });

  test('late reports after a reset are kept', () async {
    final events = ArrivalEvents();
    events.addReport(
      zoneId: 'z1',
      arrived: const ['t1'],
      unlocked: const [],
    );

    events.reset();
    events.addReport(
      zoneId: 'z2',
      arrived: const ['t2'],
      unlocked: const [],
    );

    expect(events.hasArrived('t1'), isFalse);
    expect(events.hasArrived('t2'), isTrue);
    await events.close();
  });
}
