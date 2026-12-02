import '../../domain/position_fix.dart';

/// The device location feed. Implemented with `geolocator` in the app and faked
/// in tests.
abstract class PositionSource {
  Stream<PositionFix> watch();
}
