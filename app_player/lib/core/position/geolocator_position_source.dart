import 'package:geolocator/geolocator.dart';

import '../../domain/position_fix.dart';
import 'position_repository.dart';
import 'position_source.dart';

/// Maps a platform position to the app's fix model.
PositionFix positionFixFromPosition(Position position) {
  return PositionFix(
    lat: position.latitude,
    lng: position.longitude,
    accuracyM: position.accuracy,
    heading: position.hasHeading ? position.heading : null,
    speed: position.hasSpeed ? position.speed : null,
    recordedAt: position.timestamp,
  );
}

class GeolocatorPositionSource implements PositionSource {
  GeolocatorPositionSource({LocationSettings? settings})
    : settings =
          settings ??
          const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
          );

  final LocationSettings settings;

  @override
  Stream<PositionFix> watch() async* {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const PositionFailure('Location permission is required.');
    }

    yield* Geolocator.getPositionStream(locationSettings: settings)
        .map(positionFixFromPosition);
  }
}
