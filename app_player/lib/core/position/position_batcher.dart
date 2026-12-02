import '../../domain/position_fix.dart';

typedef PositionFlush = Future<void> Function(List<PositionFix> fixes);

/// Buffers position fixes and flushes them in bounded batches.
///
/// A failed flush puts the batch back at the front, so the next attempt
/// retries it. When the buffer exceeds its cap the oldest fixes are dropped:
/// a stale position is worth less than the current one.
class PositionBatcher {
  PositionBatcher({
    required this.onFlush,
    this.maxBatchSize = 10,
    this.maxBuffered = 30,
  }) : assert(maxBatchSize > 0),
       assert(maxBuffered >= maxBatchSize);

  final PositionFlush onFlush;
  final int maxBatchSize;
  final int maxBuffered;

  final List<PositionFix> _buffer = [];
  bool _sending = false;

  int get pending => _buffer.length;

  Future<void> add(PositionFix fix) async {
    _buffer.add(fix);
    _trim();
    if (_buffer.length >= maxBatchSize) {
      await flush();
    }
  }

  Future<void> flush() async {
    if (_buffer.isEmpty || _sending) return;

    _sending = true;
    final batch = List<PositionFix>.of(_buffer);
    _buffer.clear();

    try {
      await onFlush(batch);
    } catch (_) {
      _buffer.insertAll(0, batch);
      _trim();
      rethrow;
    } finally {
      _sending = false;
    }
  }

  void _trim() {
    final excess = _buffer.length - maxBuffered;
    if (excess > 0) _buffer.removeRange(0, excess);
  }
}
