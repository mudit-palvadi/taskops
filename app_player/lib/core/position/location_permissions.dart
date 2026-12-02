import 'package:geolocator/geolocator.dart';

enum LocationAccess { granted, denied, deniedForever }

/// The app's location permission boundary, so the UI can explain denial and
/// offer the system settings route.
abstract class LocationPermissions {
  Future<LocationAccess> check();

  Future<LocationAccess> request();

  Future<void> openSettings();
}

class GeolocatorPermissions implements LocationPermissions {
  @override
  Future<LocationAccess> check() async {
    return _map(await Geolocator.checkPermission());
  }

  @override
  Future<LocationAccess> request() async {
    return _map(await Geolocator.requestPermission());
  }

  @override
  Future<void> openSettings() => Geolocator.openAppSettings();

  LocationAccess _map(LocationPermission permission) {
    return switch (permission) {
      LocationPermission.always ||
      LocationPermission.whileInUse => LocationAccess.granted,
      LocationPermission.deniedForever => LocationAccess.deniedForever,
      _ => LocationAccess.denied,
    };
  }
}
