/// A display clock for an open riddle.
///
/// The server owns the true elapsed time. This clock extrapolates from the
/// elapsed value the server returned at [baseTime]; it is never used for
/// scoring.
class RiddleClock {
  const RiddleClock({required this.baseElapsed, required this.baseTime});

  final int baseElapsed;
  final DateTime baseTime;

  int elapsedAt(DateTime now) {
    final delta = now.difference(baseTime).inSeconds;
    return baseElapsed + (delta > 0 ? delta : 0);
  }
}
