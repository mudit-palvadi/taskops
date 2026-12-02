import 'dart:async';

/// App-scoped arrival signals for the signed-in team.
///
/// The tracker reports server-confirmed arrivals; the riddle screen listens so
/// the "you're here" state appears without reopening the riddle.
class ArrivalEvents {
  final _controller = StreamController<String>.broadcast();
  final _arrived = <String>{};

  Stream<String> get arrivals => _controller.stream;

  bool hasArrived(String taskId) => _arrived.contains(taskId);

  void addAll(Iterable<String> taskIds) {
    for (final taskId in taskIds) {
      if (_arrived.add(taskId)) {
        _controller.add(taskId);
      }
    }
  }

  Future<void> close() => _controller.close();
}
