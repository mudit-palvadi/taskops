import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/clock/server_clock.dart';
import 'package:player/core/position/arrival_events.dart';
import 'package:player/core/position/location_service.dart';
import 'package:player/core/realtime/snapshot_events.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/domain/position_fix.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/features/map/map_cubit.dart';
import 'package:player/features/map/map_surface.dart';
import 'package:player/features/radar/radar_overlay.dart';

import '../../support/fixtures.dart';

class _Snapshots implements SnapshotRepository {
  _Snapshots(this._fetch);

  final Future<GameSnapshot> Function(int call) _fetch;
  int calls = 0;

  @override
  Future<GameSnapshot> fetch() => _fetch(calls++);
}

class _Location implements LocationService {
  final _controller = StreamController<PositionFix>.broadcast();
  @override
  PositionFix? latest;
  int starts = 0;
  int stops = 0;
  int disposes = 0;

  @override
  Stream<PositionFix> get fixes => _controller.stream;

  @override
  void start() => starts++;

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> dispose() async => disposes++;

  void emit(PositionFix fix) {
    latest = fix;
    _controller.add(fix);
  }

  void fail(Object error) => _controller.addError(error);
}

class _Events implements SnapshotEvents {
  final _controller = StreamController<void>.broadcast();
  String? eventId;
  String? teamId;
  int watches = 0;

  @override
  Stream<void> watch({required String eventId, required String teamId}) {
    this.eventId = eventId;
    this.teamId = teamId;
    watches++;
    return _controller.stream;
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  void emit() => _controller.add(null);
}

class _Timer implements Timer {
  _Timer(this.duration, this.callback);

  final Duration duration;
  final void Function() callback;
  bool _active = true;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;

  @override
  void cancel() => _active = false;

  void fire() {
    if (!_active) return;
    _active = false;
    callback();
  }
}

PositionFix _fix() => PositionFix(
  lat: 12.9716,
  lng: 77.5946,
  accuracyM: 15,
  recordedAt: DateTime.utc(2026, 12, 3, 10),
);

MapCubit _cubit({
  required SnapshotRepository snapshots,
  _Location? location,
  _Events? events,
  ArrivalEvents? arrivals,
  ServerClock? clock,
  bool selectionEnabled = false,
  int maxZones = 3,
  List<_Timer>? timers,
}) {
  return MapCubit(
    snapshots: snapshots,
    location: location ?? _Location(),
    events: events ?? _Events(),
    arrivals: arrivals ?? ArrivalEvents(),
    clock: clock ?? ServerClock(deviceNow: () => DateTime.utc(2026, 12, 3, 10)),
    selectionEnabled: selectionEnabled,
    maxZones: maxZones,
    timerFactory: (duration, callback) {
      final timer = _Timer(duration, callback);
      timers?.add(timer);
      return timer;
    },
  );
}

void main() {
  test('loads a snapshot and subscribes to team invalidations', () async {
    final location = _Location()..latest = _fix();
    final events = _Events();
    final snapshots = _Snapshots((_) async => buildSnapshot());
    final cubit = _cubit(
      snapshots: snapshots,
      location: location,
      events: events,
    );
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state.snapshot, isNotNull);
    expect(cubit.state.loading, isFalse);
    expect(cubit.state.fix, location.latest);
    expect(events.watches, 1);
    expect(events.eventId, 'e1');
    expect(events.teamId, 'team1');
  });

  test('a failed initial load is blocking', () async {
    final snapshots = _Snapshots(
      (_) async => throw const SnapshotFailure('No map for you.'),
    );
    final cubit = _cubit(snapshots: snapshots);
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state.snapshot, isNull);
    expect(cubit.state.loading, isFalse);
    expect(cubit.state.error, 'No map for you.');
  });

  test('a failed refresh keeps the last snapshot', () async {
    var call = 0;
    final snapshots = _Snapshots((_) async {
      if (call++ == 0) return buildSnapshot();
      throw const SnapshotFailure('Still offline.');
    });
    final cubit = _cubit(snapshots: snapshots);
    addTearDown(cubit.close);

    await cubit.load();
    await cubit.refresh();

    expect(cubit.state.snapshot, isNotNull);
    expect(cubit.state.error, isNull);
    expect(cubit.state.refreshError, 'Still offline.');
  });

  test('location fixes update without starting a second stream', () async {
    final location = _Location();
    final cubit = _cubit(
      snapshots: _Snapshots((_) async => buildSnapshot()),
      location: location,
    );
    addTearDown(cubit.close);
    await cubit.load();

    location.emit(_fix());
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.fix, location.latest);
    expect(location.starts, 0);
    expect(location.stops, 0);
  });

  test('realtime invalidations refresh the snapshot', () async {
    final events = _Events();
    final snapshots = _Snapshots((_) async => buildSnapshot());
    final cubit = _cubit(snapshots: snapshots, events: events);
    addTearDown(cubit.close);
    await cubit.load();

    events.emit();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(snapshots.calls, 2);
  });

  test('arrivals refresh the snapshot', () async {
    final arrivals = ArrivalEvents();
    final snapshots = _Snapshots((_) async => buildSnapshot());
    final cubit = _cubit(snapshots: snapshots, arrivals: arrivals);
    addTearDown(cubit.close);
    await cubit.load();

    arrivals.addReport(arrived: ['task-1'], unlocked: const []);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(snapshots.calls, 2);
  });

  test('reveal-only reports refresh the snapshot', () async {
    final arrivals = ArrivalEvents();
    final snapshots = _Snapshots((_) async => buildSnapshot());
    final cubit = _cubit(snapshots: snapshots, arrivals: arrivals);
    addTearDown(cubit.close);
    await cubit.load();

    arrivals.addReport(arrived: const [], unlocked: ['task-1']);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(snapshots.calls, 2);
  });

  test('basemap errors distinguish a dead map from missing layers', () async {
    final cubit = _cubit(snapshots: _Snapshots((_) async => buildSnapshot()));
    addTearDown(cubit.close);
    await cubit.load();

    cubit.reportBasemapError(const MapSurfaceFailure('style', fatal: true));
    expect(cubit.state.basemapError, 'The map could not be loaded.');
    expect(cubit.state.basemapFatal, isTrue);

    await cubit.refresh();
    expect(cubit.state.basemapFatal, isTrue);
    expect(cubit.state.basemapError, 'The map could not be loaded.');

    cubit.reportBasemapReady();
    expect(cubit.state.basemapError, isNull);
    expect(cubit.state.basemapFatal, isFalse);

    cubit.reportBasemapError(Exception('layer'));
    expect(cubit.state.basemapError, 'Some map layers could not be loaded.');
    cubit.reportBasemapReady();
    expect(cubit.state.basemapError, isNull);
  });

  test('zone and arrival changes refresh the snapshot', () async {
    final arrivals = ArrivalEvents();
    final snapshots = _Snapshots((_) async => buildSnapshot());
    final cubit = _cubit(snapshots: snapshots, arrivals: arrivals);
    addTearDown(cubit.close);
    await cubit.load();

    arrivals.addReport(zoneId: 'z1', arrived: ['task-1'], unlocked: const []);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(snapshots.calls, 2);

    arrivals.addReport(zoneId: 'z2', arrived: const [], unlocked: const []);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(snapshots.calls, 3);

    arrivals.addReport(
      zoneId: 'z2',
      arrived: const [],
      unlocked: const [],
      visitedZoneIds: ['z-new'],
    );
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(snapshots.calls, 4);

    arrivals.addReport(zoneId: 'z2', arrived: const [], unlocked: const []);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(snapshots.calls, 4);
  });

  test('selection toggles, deduplicates, and enforces the maximum', () async {
    final cubit = _cubit(
      snapshots: _Snapshots((_) async => buildSnapshot()),
      selectionEnabled: true,
      maxZones: 2,
    );
    addTearDown(cubit.close);
    await cubit.load();

    cubit.toggleZone('z1');
    cubit.toggleZone('z2');
    cubit.toggleZone('z3');
    expect(cubit.state.selectedZoneIds, {'z1', 'z2'});

    cubit.toggleZone('z1');
    cubit.toggleZone('z3');
    expect(cubit.state.selectedZoneIds, {'z2', 'z3'});
  });

  test(
    'close cancels its subscriptions without stopping the app tracker',
    () async {
      final location = _Location();
      final cubit = _cubit(
        snapshots: _Snapshots((_) async => buildSnapshot()),
        location: location,
      );
      await cubit.load();

      await cubit.close();

      expect(location.stops, 0);
      expect(location.disposes, 0);
    },
  );

  test('blackout expiry schedules one refresh at the earliest end', () async {
    final timers = <_Timer>[];
    final json = snapshotJson();
    json['blackouts'] = [
      {
        'zone_ids': ['z1'],
        'ends_at': '2026-12-03T10:05:00Z',
        'reason': 'rotation',
      },
    ];
    final snapshot = GameSnapshot.fromJson(json);
    final snapshots = _Snapshots((_) async => snapshot);
    final cubit = _cubit(snapshots: snapshots, timers: timers);
    addTearDown(cubit.close);

    await cubit.load();
    expect(timers, hasLength(1));
    expect(timers.single.duration, const Duration(minutes: 5));

    timers.single.fire();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(snapshots.calls, 2);
  });

  test('radar survives a refresh and clears at its server expiry', () async {
    final timers = <_Timer>[];
    final cubit = _cubit(
      snapshots: _Snapshots((_) async => buildSnapshot()),
      timers: timers,
    );
    addTearDown(cubit.close);
    await cubit.load();
    timers.clear();

    final overlay = RadarOverlay(
      teams: const [
        RadarTeamPosition(
          teamId: 'team-1',
          name: 'Blue Falcons',
          color: '#3FA9F5',
          lat: 12.9716,
          lng: 77.5946,
        ),
      ],
      expiresAt: DateTime.utc(2026, 12, 3, 10, 0, 30),
    );

    cubit.startRadar(overlay);
    expect(cubit.state.radar, overlay);
    expect(timers, hasLength(1));
    expect(timers.single.duration, const Duration(seconds: 30));

    await cubit.refresh();
    expect(cubit.state.radar, overlay);

    timers.single.fire();
    expect(cubit.state.radar, isNull);
  });

  test('an already expired radar is ignored', () async {
    final timers = <_Timer>[];
    final cubit = _cubit(
      snapshots: _Snapshots((_) async => buildSnapshot()),
      timers: timers,
    );
    addTearDown(cubit.close);
    await cubit.load();
    timers.clear();

    cubit.startRadar(
      RadarOverlay(teams: const [], expiresAt: DateTime.utc(2026, 12, 3, 10)),
    );

    expect(cubit.state.radar, isNull);
    expect(timers, isEmpty);
  });

  test('close cancels the radar timer', () async {
    final timers = <_Timer>[];
    final cubit = _cubit(
      snapshots: _Snapshots((_) async => buildSnapshot()),
      timers: timers,
    );
    await cubit.load();
    timers.clear();

    cubit.startRadar(
      RadarOverlay(
        teams: const [],
        expiresAt: DateTime.utc(2026, 12, 3, 10, 0, 30),
      ),
    );
    final timer = timers.single;

    await cubit.close();

    expect(timer.isActive, isFalse);
  });
}
