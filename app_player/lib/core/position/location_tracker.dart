import 'dart:async';

import '../../domain/position_fix.dart';
import '../../domain/position_report.dart';
import 'location_service.dart';
import 'position_batcher.dart';
import 'position_repository.dart';

/// Subscribes to the shared location feed, batches fixes, reports them, and
/// forwards the server's reveal/arrival result to the app.
class LocationTracker {
  LocationTracker({
    required this.service,
    required PositionRepository repository,
    required void Function(PositionReport report) onReported,
    this.onError,
    int maxBatchSize = 10,
  }) {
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
  late final PositionBatcher _batcher;
  StreamSubscription<PositionFix>? _subscription;

  void start() {
    _subscription ??= service.fixes.listen((fix) {
      unawaited(
        _batcher.add(fix).catchError((Object error) {
          onError?.call(error);
        }),
      );
    }, onError: (Object error) => onError?.call(error));
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    await _batcher.flush();
  }

  Future<void> flush() => _batcher.flush();
}
