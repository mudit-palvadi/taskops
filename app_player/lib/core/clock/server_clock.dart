import 'clock_repository.dart';

/// Holds the offset between the device clock and the server clock.
///
/// The server is the only source of truth for the riddle timer and the event
/// phase; this clock is only used to display and compare times.
class ServerClock {
  ServerClock({DateTime Function()? deviceNow})
    : _deviceNow = deviceNow ?? DateTime.now;

  final DateTime Function() _deviceNow;
  Duration _offset = Duration.zero;
  bool _synced = false;

  bool get isSynced => _synced;

  DateTime now() => _deviceNow().add(_offset);

  void applyServerTime(DateTime serverTime) {
    _offset = serverTime.difference(_deviceNow());
    _synced = true;
  }

  Future<void> sync(ClockRepository repository) async {
    applyServerTime(await repository.serverTime());
  }
}
