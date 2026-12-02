import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:player/core/position/geolocator_position_source.dart';

Position _position({
  double heading = 90,
  bool hasHeading = true,
  double speed = 1.4,
  bool hasSpeed = true,
}) {
  return Position(
    longitude: 77.5946,
    latitude: 12.9716,
    timestamp: DateTime.utc(2026, 12, 2, 9),
    accuracy: 8.5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: heading,
    headingAccuracy: 0,
    speed: speed,
    speedAccuracy: 0,
    hasHeading: hasHeading,
    hasSpeed: hasSpeed,
  );
}

void main() {
  test('maps a device position to a fix', () {
    final fix = positionFixFromPosition(_position());

    expect(fix.lat, 12.9716);
    expect(fix.lng, 77.5946);
    expect(fix.accuracyM, 8.5);
    expect(fix.heading, 90);
    expect(fix.speed, 1.4);
    expect(fix.recordedAt, DateTime.utc(2026, 12, 2, 9));
  });

  test('drops heading and speed when the device reports none', () {
    final fix = positionFixFromPosition(
      _position(heading: 0, hasHeading: false, speed: 0, hasSpeed: false),
    );

    expect(fix.heading, isNull);
    expect(fix.speed, isNull);
  });
}
