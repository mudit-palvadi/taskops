import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase_bootstrap.dart';

/// Emits whenever the server records a state change for an event/team.
///
/// The stream carries no game data: listeners reload the snapshot, which stays
/// behind the RPC and RLS boundary.
abstract class SnapshotEvents {
  Stream<void> watch({required String eventId, required String teamId});

  /// Closes the socket while the app is in the background.
  Future<void> pause();

  /// Reopens the socket after a background gap and emits once so the caller
  /// can catch up on missed changes.
  Future<void> resume();
}

class SupabaseSnapshotEvents implements SnapshotEvents {
  final _controller = StreamController<void>.broadcast();

  /// The team topic carries this team's changes; the public topic carries
  /// event-wide changes (phase, sabotage, meltdown) for every client.
  List<RealtimeChannel> _channels = const [];
  String? _eventId;
  String? _teamId;
  bool _paused = false;
  bool _firstSubscribe = true;
  int _subscribed = 0;

  @override
  Stream<void> watch({required String eventId, required String teamId}) {
    if (!_paused && _eventId == eventId && _teamId == teamId) {
      return _controller.stream;
    }

    _eventId = eventId;
    _teamId = teamId;
    _paused = false;
    unawaited(_subscribe());
    return _controller.stream;
  }

  Future<void> _subscribe() async {
    if (_paused) return;

    final eventId = _eventId;
    final teamId = _teamId;
    if (eventId == null || teamId == null) return;

    final previous = _channels;
    _channels = const [];
    for (final channel in previous) {
      await supabaseClient.removeChannel(channel);
    }
    if (_paused) return;

    final channels = [
      supabaseClient.channel('ev:$eventId:team:$teamId'),
      supabaseClient.channel('ev:$eventId:public'),
    ];
    _channels = channels;
    _subscribed = 0;

    for (final channel in channels) {
      channel
        ..onBroadcast(event: 'outbox', callback: (_) => _emit())
        ..subscribe((status, error) => _onSubscribed(status));
    }
  }

  void _onSubscribed(RealtimeSubscribeStatus status) {
    if (status != RealtimeSubscribeStatus.subscribed) return;
    if (_firstSubscribe) {
      // Wait for both initial subscriptions before allowing a refresh; the
      // caller loads the snapshot itself on the first connect.
      if (++_subscribed == 2) _firstSubscribe = false;
      return;
    }
    _emit();
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(null);
    }
  }

  @override
  Future<void> pause() async {
    _paused = true;
    final channels = _channels;
    _channels = const [];
    for (final channel in channels) {
      await supabaseClient.removeChannel(channel);
    }
  }

  @override
  Future<void> resume() async {
    if (!_paused) return;
    _paused = false;
    unawaited(_subscribe());
    _emit();
  }
}
