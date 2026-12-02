import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/riddle_clock.dart';

void main() {
  test('starts from the server elapsed and advances with time', () {
    final start = DateTime.utc(2026, 12, 2, 9);
    final clock = RiddleClock(baseElapsed: 93, baseTime: start);

    expect(clock.elapsedAt(start), 93);
    expect(clock.elapsedAt(start.add(const Duration(seconds: 7))), 100);
  });

  test('never goes backwards before the base time', () {
    final start = DateTime.utc(2026, 12, 2, 9);
    final clock = RiddleClock(baseElapsed: 93, baseTime: start);

    expect(clock.elapsedAt(start.subtract(const Duration(seconds: 5))), 93);
  });
}
