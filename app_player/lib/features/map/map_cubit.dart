import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/clock/server_clock.dart';
import '../../core/position/arrival_events.dart';
import '../../core/position/location_service.dart';
import '../../core/realtime/snapshot_events.dart';
import '../../domain/game_snapshot.dart';
import '../../domain/position_fix.dart';
import '../home/snapshot_repository.dart';
import '../radar/radar_overlay.dart';
import 'map_surface.dart';

class MapState extends Equatable {
  const MapState({
    this.snapshot,
    this.fix,
    this.loading = true,
    this.error,
    this.refreshError,
    this.locationError = false,
    this.basemapError,
    this.basemapFatal = false,
    this.selectedZoneIds = const {},
    this.radar,
  });

  final GameSnapshot? snapshot;
  final PositionFix? fix;
  final bool loading;
  final String? error;
  final String? refreshError;
  final bool locationError;
  final String? basemapError;
  final bool basemapFatal;
  final Set<String> selectedZoneIds;
  final RadarOverlay? radar;

  MapState copyWith({
    GameSnapshot? snapshot,
    PositionFix? fix,
    bool? loading,
    String? error,
    String? refreshError,
    bool clearError = false,
    bool clearRefreshError = false,
    bool? locationError,
    String? basemapError,
    bool? basemapFatal,
    bool clearBasemapError = false,
    Set<String>? selectedZoneIds,
    RadarOverlay? radar,
    bool clearRadar = false,
  }) {
    return MapState(
      snapshot: snapshot ?? this.snapshot,
      fix: fix ?? this.fix,
      loading: loading ?? this.loading,
      error: clearError ? null : error ?? this.error,
      refreshError: clearRefreshError
          ? null
          : refreshError ?? this.refreshError,
      locationError: locationError ?? this.locationError,
      basemapError: clearBasemapError
          ? null
          : basemapError ?? this.basemapError,
      basemapFatal: clearBasemapError
          ? false
          : basemapFatal ?? this.basemapFatal,
      selectedZoneIds: selectedZoneIds ?? this.selectedZoneIds,
      radar: clearRadar ? null : radar ?? this.radar,
    );
  }

  @override
  List<Object?> get props => [
    snapshot,
    fix,
    loading,
    error,
    refreshError,
    locationError,
    basemapError,
    basemapFatal,
    selectedZoneIds.toList()..sort(),
    radar,
  ];
}

class MapCubit extends Cubit<MapState> {
  MapCubit({
    required this._snapshots,
    required this._location,
    required this._events,
    required this._arrivals,
    required this._clock,
    this.selectionEnabled = false,
    this.maxZones = 3,
    Timer Function(Duration, void Function())? timerFactory,
  }) : _timerFactory = timerFactory ?? Timer.new,
       super(MapState(fix: _location.latest)) {
    _fixSubscription = _location.fixes.listen(
      _onFix,
      onError: (_) => _emit(state.copyWith(locationError: true)),
    );
    _arrivalSubscription = _arrivals.updates.listen((_) {
      unawaited(refresh());
    });
  }

  final SnapshotRepository _snapshots;
  final LocationService _location;
  final SnapshotEvents _events;
  final ArrivalEvents _arrivals;
  final ServerClock _clock;
  final Timer Function(Duration, void Function()) _timerFactory;
  final bool selectionEnabled;
  final int maxZones;

  StreamSubscription<PositionFix>? _fixSubscription;
  StreamSubscription<void>? _eventSubscription;
  StreamSubscription<void>? _arrivalSubscription;
  Timer? _blackoutTimer;
  Timer? _radarTimer;
  Timer? _meltdownTimer;
  bool _refreshing = false;
  bool _queued = false;
  String? _eventId;
  String? _teamId;

  Future<void> load() async {
    if (isClosed) return;
    if (state.snapshot == null) {
      final cached =
          _snapshots.latestCached ?? await _snapshots.readCachedSnapshot();
      if (isClosed) return;
      if (cached != null) {
        _emit(
          state.copyWith(snapshot: cached, loading: false, clearError: true),
        );
        _scheduleBlackout(cached);
        _scheduleMeltdown(cached);
        _watchEvents(cached);
      }
    }
    await refresh();
  }

  Future<void> refresh() async {
    if (isClosed) return;
    if (_refreshing) {
      _queued = true;
      return;
    }
    _refreshing = true;
    final initial = state.snapshot == null;
    if (initial) {
      _emit(state.copyWith(loading: true, clearError: true));
    }
    try {
      final snapshot = await _snapshots.fetch();
      if (isClosed) return;
      _applySnapshot(snapshot);
    } on SnapshotFailure catch (error) {
      _failure(error.message, initial: initial);
    } catch (_) {
      _failure('Could not load the map. Try again.', initial: initial);
    } finally {
      _refreshing = false;
      if (_queued && !isClosed) {
        _queued = false;
        unawaited(refresh());
      }
    }
  }

  void toggleZone(String zoneId) {
    if (!selectionEnabled || isClosed) return;
    final selected = Set<String>.of(state.selectedZoneIds);
    if (selected.remove(zoneId)) {
      _emit(state.copyWith(selectedZoneIds: selected));
      return;
    }
    if (selected.length >= maxZones) return;
    selected.add(zoneId);
    _emit(state.copyWith(selectedZoneIds: selected));
  }

  /// Shows the positions captured by a radar scan until the server expiry.
  /// Passing null (or an already-expired overlay) clears any current markers.
  void startRadar(RadarOverlay? overlay) {
    if (isClosed) return;
    _radarTimer?.cancel();
    _radarTimer = null;

    final now = _clock.now();
    if (overlay == null || !overlay.expiresAt.isAfter(now)) {
      if (state.radar != null) {
        _emit(state.copyWith(clearRadar: true));
      }
      return;
    }

    _emit(state.copyWith(radar: overlay));
    _radarTimer = _timerFactory(overlay.expiresAt.difference(now), () {
      _radarTimer = null;
      _emit(state.copyWith(clearRadar: true));
    });
  }

  void reportBasemapError(Object error) {
    debugPrint('Map surface error: $error');
    final fatal = error is MapSurfaceFailure && error.fatal;
    _emit(
      state.copyWith(
        basemapError: fatal
            ? 'The map could not be loaded.'
            : 'Some map layers could not be loaded.',
        basemapFatal: fatal,
      ),
    );
  }

  void reportBasemapReady() {
    if (state.basemapError == null) return;
    _emit(state.copyWith(clearBasemapError: true));
  }

  void _failure(String message, {required bool initial}) {
    if (isClosed) return;
    if (initial || state.snapshot == null) {
      _emit(state.copyWith(loading: false, error: message));
    } else {
      _emit(state.copyWith(refreshError: message));
    }
  }

  void _applySnapshot(GameSnapshot snapshot) {
    _emit(
      state.copyWith(
        snapshot: snapshot,
        fix: _location.latest ?? state.fix,
        loading: false,
        clearError: true,
        clearRefreshError: true,
      ),
    );
    _scheduleBlackout(snapshot);
    _scheduleMeltdown(snapshot);
    _watchEvents(snapshot);
  }

  void _watchEvents(GameSnapshot snapshot) {
    final eventId = snapshot.event.id;
    final teamId = snapshot.team.id;
    if (eventId == _eventId && teamId == _teamId) return;

    _eventId = eventId;
    _teamId = teamId;
    unawaited(_eventSubscription?.cancel());
    _eventSubscription = _events
        .watch(eventId: eventId, teamId: teamId)
        .listen((_) => unawaited(refresh()));
  }

  void _scheduleBlackout(GameSnapshot snapshot) {
    _blackoutTimer?.cancel();
    _blackoutTimer = null;

    DateTime? earliest;
    for (final blackout in snapshot.blackouts) {
      final end = blackout.endsAt;
      if (end == null || !end.isAfter(_clock.now())) continue;
      if (earliest == null || end.isBefore(earliest)) earliest = end;
    }
    if (earliest == null) return;

    final delay = earliest.difference(_clock.now());
    _blackoutTimer = _timerFactory(delay, () {
      unawaited(refresh());
    });
  }

  void _scheduleMeltdown(GameSnapshot snapshot) {
    _meltdownTimer?.cancel();
    _meltdownTimer = null;

    final meltdown = snapshot.meltdown;
    if (meltdown == null || meltdown.state != 'active') return;
    final end = meltdown.expiresAt;
    if (end == null || !end.isAfter(_clock.now())) return;

    _meltdownTimer = _timerFactory(end.difference(_clock.now()), () {
      _meltdownTimer = null;
      unawaited(refresh());
    });
  }

  void _onFix(PositionFix fix) {
    _emit(state.copyWith(fix: fix, locationError: false));
  }

  void _emit(MapState next) {
    if (!isClosed) emit(next);
  }

  @override
  Future<void> close() async {
    _blackoutTimer?.cancel();
    _radarTimer?.cancel();
    _meltdownTimer?.cancel();
    await _fixSubscription?.cancel();
    await _eventSubscription?.cancel();
    await _arrivalSubscription?.cancel();
    return super.close();
  }
}
