import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/clock/clock_repository.dart';
import 'package:player/core/clock/server_clock.dart';

class _FakeClockRepository implements ClockRepository {
  _FakeClockRepository(this.time);

  final DateTime time;

  @override
  Future<DateTime> serverTime() async => time;
}

void main() {
  test('starts on the device clock without a sync', () {
    final device = DateTime.utc(2026, 12, 2, 9);
    final clock = ServerClock(deviceNow: () => device);

    expect(clock.now(), device);
    expect(clock.isSynced, isFalse);
  });

  test('sync applies the server offset and keeps ticking', () async {
    var device = DateTime.utc(2026, 12, 2, 9);
    final clock = ServerClock(deviceNow: () => device);

    await clock.sync(_FakeClockRepository(DateTime.utc(2026, 12, 2, 9, 0, 5)));

    expect(clock.isSynced, isTrue);
    expect(clock.now(), DateTime.utc(2026, 12, 2, 9, 0, 5));

    device = device.add(const Duration(seconds: 10));
    expect(clock.now(), DateTime.utc(2026, 12, 2, 9, 0, 15));
  });
}
