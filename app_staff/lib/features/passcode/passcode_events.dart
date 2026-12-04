import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';

/// Signals that every staff passcode for an event was rotated.
abstract class PasscodeEvents {
  Stream<void> watch(String eventId);

  Future<void> close();
}

class SupabasePasscodeEvents implements PasscodeEvents {
  final _controller = StreamController<void>.broadcast();
  RealtimeChannel? _channel;
  String? _eventId;

  @override
  Stream<void> watch(String eventId) {
    if (_eventId != eventId || _channel == null) {
      _eventId = eventId;
      unawaited(_subscribe(eventId));
    }
    return _controller.stream;
  }

  Future<void> _subscribe(String eventId) async {
    final previous = _channel;
    _channel = null;
    if (previous != null) {
      await supabaseClient.removeChannel(previous);
    }
    if (_eventId != eventId) return;

    final channel = supabaseClient.channel('ev:$eventId:staff');
    _channel = channel;
    channel.onBroadcast(event: 'outbox', callback: (_) => _emit()).subscribe((
      status,
      error,
    ) {
      // A successful (re)subscribe is also a catch-up point: a rotation
      // may have happened while the socket was down.
      if (status == RealtimeSubscribeStatus.subscribed) _emit();
    });
  }

  void _emit() {
    if (!_controller.isClosed) _controller.add(null);
  }

  @override
  Future<void> close() async {
    final channel = _channel;
    _channel = null;
    _eventId = null;
    if (channel != null) {
      await supabaseClient.removeChannel(channel);
    }
    await _controller.close();
  }
}
