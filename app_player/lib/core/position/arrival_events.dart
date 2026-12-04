import 'dart:async';

/// App-scoped position-report signals for the signed-in team.
///
/// The tracker reports server-confirmed arrivals; the riddle screen listens so
/// the "you're here" state appears without reopening the riddle. Open screens
/// also listen to [updates], which fires for both new arrivals and newly
/// revealed tasks.
class ArrivalEvents {
  final _arrivals = StreamController<String>.broadcast();
  final _updates = StreamController<void>.broadcast();
  final _arrived = <String>{};

  Stream<String> get arrivals => _arrivals.stream;

  /// Fires when a report revealed or arrived a task, so open map/riddle views
  /// can refresh the snapshot without a realtime broadcast.
  Stream<void> get updates => _updates.stream;

  bool hasArrived(String taskId) => _arrived.contains(taskId);

  void addAll(Iterable<String> taskIds) {
    addReport(arrived: taskIds, unlocked: const []);
  }

  void addReport({
    required Iterable<String> arrived,
    required Iterable<String> unlocked,
  }) {
    var changed = false;
    for (final taskId in arrived) {
      if (_arrived.add(taskId)) {
        _arrivals.add(taskId);
        changed = true;
      }
    }
    if (changed || unlocked.isNotEmpty) {
      _updates.add(null);
    }
  }

  Future<void> close() async {
    await _arrivals.close();
    await _updates.close();
  }
}
