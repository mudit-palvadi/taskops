import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/position/location_service.dart';
import 'package:player/core/position/position_source.dart';
import 'package:player/domain/position_fix.dart';

class _FakeSource implements PositionSource {
  final controller = StreamController<PositionFix>.broadcast();

  @override
  Stream<PositionFix> watch() => controller.stream;
}

PositionFix _fix(double lat) {
  return PositionFix(
    lat: lat,
    lng: 77.5946,
    recordedAt: DateTime.utc(2026, 12, 2, 9),
  );
}

void main() {
  test('shares fixes, exposes the latest, and stops', () async {
    final source = _FakeSource();
    final service = SharedLocationService(source);
    final first = <PositionFix>[];
    final second = <PositionFix>[];

    final firstSub = service.fixes.listen(first.add);
    final secondSub = service.fixes.listen(second.add);
    service.start();

    source.controller.add(_fix(1));
    await pumpEventQueue();

    expect(first.single.lat, 1);
    expect(second.single.lat, 1);
    expect(service.latest?.lat, 1);

    await service.stop();
    expect(service.latest, isNull);

    await firstSub.cancel();
    await secondSub.cancel();
    await source.controller.close();
    await service.dispose();
  });

  test('forwards a source error to the listeners', () async {
    final source = _FakeSource();
    final service = SharedLocationService(source);
    final errors = <Object>[];

    final sub = service.fixes.listen((_) {}, onError: errors.add);
    service.start();
    source.controller.addError(StateError('gps'));

    await pumpEventQueue();
    expect(errors, isNotEmpty);

    await sub.cancel();
    await source.controller.close();
    await service.dispose();
  });
}
