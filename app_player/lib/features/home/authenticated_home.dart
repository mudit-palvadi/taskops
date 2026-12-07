import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/clock/clock_repository.dart';
import '../../core/clock/server_clock.dart';
import '../../core/position/arrival_events.dart';
import '../../core/position/location_permissions.dart';
import '../../core/position/location_service.dart';
import '../../core/position/location_tracker.dart';
import '../../core/position/position_repository.dart';
import '../../core/realtime/snapshot_events.dart';
import '../../domain/game_snapshot.dart';
import '../../domain/team_header.dart';
import '../permissions/location_permission_screen.dart';
import 'home_cubit.dart';
import 'home_screen.dart';
import 'meltdown_alert_dialog.dart';
import 'snapshot_repository.dart';

/// Owns the home cubit, the location tracker, the server clock, and the
/// realtime subscription for the signed-in team.
class AuthenticatedHome extends StatefulWidget {
  const AuthenticatedHome({
    super.key,
    this.meltdownAutoOpen = const Duration(seconds: 3),
  });

  /// How long the reactor alert stays before it opens the red map. Tests pass
  /// `null` to keep the alert on screen.
  final Duration? meltdownAutoOpen;

  @override
  State<AuthenticatedHome> createState() => _AuthenticatedHomeState();
}

class _AuthenticatedHomeState extends State<AuthenticatedHome>
    with WidgetsBindingObserver {
  late final HomeCubit _home;
  late final LocationTracker _tracker;
  late final LocationService _location;
  late final ServerClock _clock;
  late final SnapshotEvents _events;
  late final ArrivalEvents _arrivals;
  late final LocationPermissions _permissions;

  StreamSubscription<HomeState>? _homeSubscription;
  StreamSubscription<void>? _eventSubscription;
  String? _eventId;
  String? _teamId;
  DateTime? _slotStartsAt;
  String? _alertedMeltdownId;
  bool _alertOpen = false;
  String? _alertedShieldSabotageId;
  bool _shieldAlertOpen = false;
  bool _refreshing = false;
  bool _refreshQueued = false;
  bool _tracking = false;
  LocationAccess? _access;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _clock = context.read<ServerClock>();
    _permissions = context.read<LocationPermissions>();
    unawaited(_syncClock());

    _events = context.read<SnapshotEvents>();
    _arrivals = context.read<ArrivalEvents>();
    _home = HomeCubit(context.read<SnapshotRepository>());
    _homeSubscription = _home.stream.listen(_onHomeState);
    unawaited(_home.load());

    _location = context.read<LocationService>();
    _tracker = LocationTracker(
      service: _location,
      repository: context.read<PositionRepository>(),
      onReported: (report) {
        if (!mounted) return;
        final changed = _arrivals.addReport(
          zoneId: report.zoneId,
          arrived: report.arrivedTaskIds,
          unlocked: report.unlockedTaskIds,
          visitedZoneIds: report.visitedZoneIds,
        );
        if (changed) {
          unawaited(_home.refresh());
        }
      },
      onError: (error) {
        if (!mounted) return;
        if (error is PositionFailure && error.message.contains('permission')) {
          _tracking = false;
          unawaited(_recheckPermission());
        }
      },
    );

    unawaited(_ensurePermission());
  }

  Future<void> _ensurePermission() async {
    final access = await _permissions.check();
    if (!mounted) return;
    setState(() => _access = access);
    if (access == LocationAccess.granted) {
      unawaited(_startTracker());
    }
  }

  Future<void> _requestPermission() async {
    final access = await _permissions.request();
    if (!mounted) return;
    setState(() => _access = access);
    if (access == LocationAccess.granted) {
      unawaited(_startTracker());
    }
  }

  Future<void> _openSettings() async {
    await _permissions.openSettings();
    await _recheckPermission();
  }

  Future<void> _recheckPermission() async {
    final access = await _permissions.check();
    if (!mounted) return;
    setState(() => _access = access);
    if (access == LocationAccess.granted) {
      unawaited(_startTracker());
    } else {
      unawaited(_location.stop());
    }
  }

  Future<void> _startTracker() async {
    if (_tracking || !mounted) return;
    _tracking = true;
    await _tracker.stop().catchError((Object _) {});
    if (!mounted) {
      _tracking = false;
      return;
    }
    _tracker.start();
    _location.start();
  }

  void _onHomeState(HomeState state) {
    if (state is! HomeReady) return;

    _maybeAlertMeltdown(state.snapshot);
    _maybeAlertShieldUsed(state.snapshot);

    final eventId = state.snapshot.event.id;
    final teamId = state.snapshot.team.id;
    final slotStartsAt = state.snapshot.event.startsAt;

    // A slot reset clears the server's arrivals and moves the event start, so
    // the app-scoped arrival state must not survive into the next round.
    if (_eventId != null &&
        (_eventId != eventId ||
            _teamId != teamId ||
            _slotStartsAt != slotStartsAt)) {
      _arrivals.reset();
    }
    _slotStartsAt = slotStartsAt;

    if (eventId == _eventId && teamId == _teamId) return;

    _eventId = eventId;
    _teamId = teamId;
    unawaited(_eventSubscription?.cancel());
    _eventSubscription = _events
        .watch(eventId: eventId, teamId: teamId)
        .listen((_) => unawaited(_refresh()));
  }

  void _maybeAlertMeltdown(GameSnapshot snapshot) {
    final meltdown = snapshot.meltdown;
    if (meltdown == null || meltdown.state != 'active') {
      _alertedMeltdownId = null;
      return;
    }
    if (_alertedMeltdownId == meltdown.id || _alertOpen) return;
    _alertedMeltdownId = meltdown.id;
    unawaited(_showMeltdownAlert(meltdown));
  }

  Future<void> _showMeltdownAlert(MeltdownView meltdown) async {
    _alertOpen = true;
    final open = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => MeltdownAlertDialog(
        meltdown: meltdown,
        autoOpenAfter: widget.meltdownAutoOpen,
      ),
    );
    _alertOpen = false;
    if (!mounted || open != true) return;

    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    if (router.routerDelegate.currentConfiguration.uri.path == '/map') return;
    router.push('/map?mode=meltdown');
  }

  void _maybeAlertShieldUsed(GameSnapshot snapshot) {
    final shield = snapshot.team.shieldUsed;
    if (shield == null) {
      _alertedShieldSabotageId = null;
      return;
    }
    if (_alertedShieldSabotageId == shield.sabotageId || _shieldAlertOpen) {
      return;
    }
    _alertedShieldSabotageId = shield.sabotageId;
    unawaited(_showShieldAlert(shield));
  }

  Future<void> _showShieldAlert(ShieldUsedView shield) async {
    _shieldAlertOpen = true;
    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('shield-used-alert'),
        icon: const Icon(Icons.shield_outlined),
        title: const Text('Shield used'),
        content: const Text(
          'A reactor meltdown was triggered. Your Sabotage Shield absorbed '
          'it and is now spent — you are not affected by this meltdown.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
    _shieldAlertOpen = false;
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      _refreshQueued = true;
      return;
    }

    _refreshing = true;
    do {
      _refreshQueued = false;
      await _home.refresh();
    } while (_refreshQueued && mounted);
    _refreshing = false;
  }

  Future<void> _syncClock() async {
    try {
      await _clock.sync(context.read<ClockRepository>());
    } catch (_) {
      // The device clock is the fallback; the next snapshot does not block.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      unawaited(_events.pause());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_resume());
    }
  }

  Future<void> _resume() async {
    if (_access != LocationAccess.granted) {
      await _recheckPermission();
    }
    await _events.resume();
    if (mounted) await _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tracking = false;
    _arrivals.reset();
    unawaited(_homeSubscription?.cancel());
    unawaited(_eventSubscription?.cancel());
    unawaited(_events.pause());
    unawaited(_tracker.stop().catchError((Object _) {}));
    unawaited(_location.stop());
    _home.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    if (access == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (access != LocationAccess.granted) {
      return LocationPermissionScreen(
        access: access,
        onRequest: _requestPermission,
        onOpenSettings: _openSettings,
      );
    }
    return BlocProvider.value(
      value: _home,
      child: HomeScreen(now: _clock.now),
    );
  }
}
