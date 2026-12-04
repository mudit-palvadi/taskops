import 'dart:async';

import 'package:staff/features/passcode/passcode_events.dart';

class FakePasscodeEvents implements PasscodeEvents {
  FakePasscodeEvents({this.emitOnWatch = false});

  final bool emitOnWatch;
  final _controller = StreamController<void>.broadcast();
  String? watchedEventId;

  @override
  Stream<void> watch(String eventId) {
    watchedEventId = eventId;
    if (emitOnWatch) {
      scheduleMicrotask(() => _controller.add(null));
    }
    return _controller.stream;
  }

  void rotate() => _controller.add(null);

  @override
  Future<void> close() => _controller.close();
}
