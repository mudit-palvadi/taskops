import 'dart:async';

import '../../domain/position_fix.dart';
import '../../domain/position_report.dart';
import 'location_service.dart';
import 'position_batcher.dart';
import 'position_repository.dart';

typedef PeriodicFlush = Timer Function(Duration interval, void Function() tick);

Timer _defaultPeriodicFlush(Duration interval, void Function() tick) {
  return Timer.periodic(interval, (_) => tick());
}

/// Subscribes to the shared location feed, batches fixes, reports them, and
/// forwards the server's reveal/arrival result to the app.
class LocationTracker {
  LocationTracker({
    required this.service,
    required PositionRepository repository,
    required void Function(PositionReport report) onReported,
    this.onError,
    int maxBatchSize = 10,
    this.flushInterval = const Duration(seconds: 2),
    PeriodicFlush? periodicFlush,
  }) : _periodicFlush = periodicFlush ?? _defaultPeriodicFlush {
    _batcher = PositionBatcher(
      maxBatchSize: maxBatchSize,
      onFlush: (fixes) async {
        final report = await repository.report(fixes);
        onReported(report);
      },
    );
  }

  final LocationService service;
  final void Function(Object error)? onError;

  /// Sends a pending fix even when the batch is not full, so a zone visit is
  /// reported within a couple of seconds instead of after ten fixes.
  final Duration? flushInterval;

  final PeriodicFlush _periodicFlush;
  late final PositionBatcher _batcher;
  StreamSubscription<PositionFix>? _subscription;
  Timer? _flushTimer;

  void start() {
    _subscription ??= service.fixes.listen((fix) {
      unawaited(
        _batcher.add(fix).catchError((Object error) {
          onError?.call(error);
        }),
      );
    }, onError: (Object error) => onError?.call(error));

    final interval = flushInterval;
    if (interval != null && _flushTimer == null) {
      _flushTimer = _periodicFlush(interval, _flushPending);
    }
  }

  void _flushPending() {
    if (_batcher.pending == 0) return;
    unawaited(
      _batcher.flush().catchError((Object error) {
        onError?.call(error);
      }),
    );
  }

  Future<void> stop() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    await _subscription?.cancel();
    _subscription = null;
    await _batcher.flush();
  }

  Future<void> flush() => _batcher.flush();
}
