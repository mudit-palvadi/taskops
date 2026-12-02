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

  RealtimeChannel? _channel;
  String? _eventId;
  String? _teamId;
  bool _paused = false;
  bool _firstSubscribe = true;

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

    final previous = _channel;
    _channel = null;
    if (previous != null) {
      await supabaseClient.removeChannel(previous);
    }
    if (_paused) return;

    final channel = supabaseClient.channel('ev:$eventId:team:$teamId');
    _channel = channel;

    channel
      ..onBroadcast(event: 'outbox', callback: (_) => _emit())
      ..subscribe((status, error) {
        if (status != RealtimeSubscribeStatus.subscribed) return;
        if (_firstSubscribe) {
          _firstSubscribe = false;
        } else {
          _emit();
        }
      });
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(null);
    }
  }

  @override
  Future<void> pause() async {
    _paused = true;
    final channel = _channel;
    _channel = null;
    if (channel != null) {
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
