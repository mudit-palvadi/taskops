import 'dart:async';

/// App-scoped position-report signals for the signed-in team.
///
/// The tracker reports server-confirmed arrivals; the riddle screen listens so
/// the "you're here" state appears without reopening the riddle. Open screens
/// also listen to [updates], which fires when the current zone, the current
/// arrived set, or the revealed tasks change.
///
/// This state belongs to one team and one slot. [reset] is called on sign-out,
/// when the team or event changes, and when a new slot starts so a fresh round
/// never inherits last round's arrivals.
class ArrivalEvents {
  final _arrivals = StreamController<String>.broadcast();
  final _updates = StreamController<void>.broadcast();
  final _everArrived = <String>{};
  Set<String> _currentArrived = const {};

  String? _zoneId;

  Stream<String> get arrivals => _arrivals.stream;

  /// Fires when a report changes the zone, the current arrivals, or reveals.
  Stream<void> get updates => _updates.stream;

  bool hasArrived(String taskId) => _everArrived.contains(taskId);

  /// Returns whether the report changed map-visible state.
  bool addReport({
    String? zoneId,
    required Iterable<String> arrived,
    required Iterable<String> unlocked,
    Iterable<String> visitedZoneIds = const [],
  }) {
    final current = arrived.toSet();
    var changed = unlocked.isNotEmpty || visitedZoneIds.isNotEmpty;

    for (final taskId in current) {
      if (_everArrived.add(taskId)) {
        _arrivals.add(taskId);
        changed = true;
      }
    }

    if (zoneId != _zoneId || !_sameSet(current, _currentArrived)) {
      changed = true;
    }

    _zoneId = zoneId;
    _currentArrived = current;
    if (changed) _updates.add(null);
    return changed;
  }

  void addAll(Iterable<String> taskIds) {
    addReport(zoneId: _zoneId, arrived: taskIds, unlocked: const []);
  }

  /// Clears every arrival known for the previous team, event, or slot.
  void reset() {
    _everArrived.clear();
    _currentArrived = const {};
    _zoneId = null;
    if (!_updates.isClosed) _updates.add(null);
  }

  bool _sameSet(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  Future<void> close() async {
    await _arrivals.close();
    await _updates.close();
  }
}
