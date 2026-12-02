import 'dart:async';

import '../../domain/position_fix.dart';
import 'position_source.dart';

/// The app's single location feed.
///
/// The tracker and the map subscribe here; neither starts its own GPS stream.
abstract class LocationService {
  Stream<PositionFix> get fixes;

  PositionFix? get latest;

  void start();

  Future<void> stop();

  Future<void> dispose();
}

class SharedLocationService implements LocationService {
  SharedLocationService(this._source);

  final PositionSource _source;
  final _controller = StreamController<PositionFix>.broadcast();
  StreamSubscription<PositionFix>? _subscription;
  PositionFix? _latest;

  @override
  Stream<PositionFix> get fixes => _controller.stream;

  @override
  PositionFix? get latest => _latest;

  @override
  void start() {
    if (_subscription != null || _controller.isClosed) return;
    _subscription = _source.watch().listen(
      (fix) {
        _latest = fix;
        _controller.add(fix);
      },
      onError: (Object error, StackTrace stack) {
        _subscription = null;
        _controller.addError(error, stack);
      },
      onDone: () {
        _subscription = null;
      },
    );
  }

  @override
  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    _latest = null;
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _controller.close();
  }
}
