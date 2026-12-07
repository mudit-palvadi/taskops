import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:player/core/clock/clock_repository.dart';
import 'package:player/core/clock/server_clock.dart';
import 'package:player/core/position/arrival_events.dart';
import 'package:player/core/position/location_permissions.dart';
import 'package:player/core/position/location_service.dart';
import 'package:player/core/position/position_repository.dart';
import 'package:player/core/position/position_source.dart';
import 'package:player/core/realtime/snapshot_events.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/domain/position_fix.dart';
import 'package:player/domain/position_report.dart';
import 'package:player/features/home/authenticated_home.dart';
import 'package:player/features/home/snapshot_repository.dart';

import '../../support/fixtures.dart';

class _FakeClockRepository implements ClockRepository {
  @override
  Future<DateTime> serverTime() async => DateTime.utc(2026, 12, 2, 9);
}

class _FakeSnapshotRepository implements SnapshotRepository {
  _FakeSnapshotRepository([this.snapshot]);

  final GameSnapshot Function()? snapshot;
  int fetches = 0;

  @override
  Future<GameSnapshot> fetch() async {
    fetches += 1;
    return snapshot?.call() ?? buildSnapshot();
  }
}

class _FakeSource implements PositionSource {
  final controller = StreamController<PositionFix>.broadcast();

  @override
  Stream<PositionFix> watch() => controller.stream;
}

class _FakePositionRepository implements PositionRepository {
  _FakePositionRepository({this.arrivedTaskId});

  final String? arrivedTaskId;
  int reports = 0;

  @override
  Future<PositionReport> report(List<PositionFix> fixes) async {
    reports += 1;
    return PositionReport(
      accepted: fixes.length,
      zoneId: 'z1',
      unlockedTaskIds: const ['t1'],
      arrivedTaskIds: arrivedTaskId == null ? const [] : [arrivedTaskId!],
      sessionElapsedSeconds: null,
    );
  }
}

class _FakePermissions implements LocationPermissions {
  _FakePermissions([this.access = LocationAccess.granted]);

  LocationAccess access;
  int opens = 0;

  @override
  Future<LocationAccess> check() async => access;

  @override
  Future<LocationAccess> request() async {
    access = LocationAccess.granted;
    return access;
  }

  @override
  Future<void> openSettings() async {
    opens += 1;
  }
}

class _FakeSnapshotEvents implements SnapshotEvents {
  final controller = StreamController<void>.broadcast();
  String? eventId;
  String? teamId;
  int pauses = 0;
  int resumes = 0;

  @override
  Stream<void> watch({required String eventId, required String teamId}) {
    this.eventId = eventId;
    this.teamId = teamId;
    return controller.stream;
  }

  @override
  Future<void> pause() async {
    pauses += 1;
  }

  @override
  Future<void> resume() async {
    resumes += 1;
  }
}

Widget _home({
  required _FakeSnapshotRepository snapshots,
  required _FakeSource source,
  required _FakePositionRepository positions,
  required _FakeSnapshotEvents events,
  required ArrivalEvents arrivals,
  required LocationPermissions permissions,
  required ServerClock clock,
}) {
  final service = SharedLocationService(source);

  return MultiRepositoryProvider(
    providers: [
      RepositoryProvider<SnapshotRepository>.value(value: snapshots),
      RepositoryProvider<LocationService>.value(value: service),
      RepositoryProvider<PositionRepository>.value(value: positions),
      RepositoryProvider<ArrivalEvents>.value(value: arrivals),
      RepositoryProvider<LocationPermissions>.value(value: permissions),
      RepositoryProvider<ServerClock>.value(value: clock),
      RepositoryProvider<ClockRepository>.value(value: _FakeClockRepository()),
      RepositoryProvider<SnapshotEvents>.value(value: events),
    ],
    child: const MaterialApp(home: AuthenticatedHome()),
  );
}

void main() {
  testWidgets('a reveal report reloads the snapshot', (tester) async {
    final snapshots = _FakeSnapshotRepository();
    final source = _FakeSource();
    final positions = _FakePositionRepository();
    final events = _FakeSnapshotEvents();
    final clock = ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 8));

    await tester.pumpWidget(
      _home(
        snapshots: snapshots,
        source: source,
        positions: positions,
        events: events,
        arrivals: ArrivalEvents(),
        permissions: _FakePermissions(),
        clock: clock,
      ),
    );
    await tester.pumpAndSettle();

    expect(snapshots.fetches, 1);
    expect(clock.isSynced, isTrue);
    expect(clock.now(), DateTime.utc(2026, 12, 2, 9));

    for (var i = 0; i < 10; i++) {
      source.controller.add(
        PositionFix(
          lat: 12.9716,
          lng: 77.5946,
          recordedAt: DateTime.utc(2026, 12, 2, 9),
        ),
      );
    }
    await tester.pumpAndSettle();

    expect(positions.reports, 1);
    expect(snapshots.fetches, 2);

    await source.controller.close();
    await events.controller.close();
  });

  testWidgets('watches the event team topic and refreshes on an event', (
    tester,
  ) async {
    final snapshots = _FakeSnapshotRepository();
    final source = _FakeSource();
    final events = _FakeSnapshotEvents();

    await tester.pumpWidget(
      _home(
        snapshots: snapshots,
        source: source,
        positions: _FakePositionRepository(),
        events: events,
        arrivals: ArrivalEvents(),
        permissions: _FakePermissions(),
        clock: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 8)),
      ),
    );
    await tester.pumpAndSettle();

    expect(events.eventId, 'e1');
    expect(events.teamId, 'team1');
    expect(snapshots.fetches, 1);

    events.controller.add(null);
    await tester.pumpAndSettle();

    expect(snapshots.fetches, 2);

    await source.controller.close();
    await events.controller.close();
  });

  testWidgets('backgrounding pauses realtime and resuming catches up', (
    tester,
  ) async {
    final snapshots = _FakeSnapshotRepository();
    final source = _FakeSource();
    final events = _FakeSnapshotEvents();

    await tester.pumpWidget(
      _home(
        snapshots: snapshots,
        source: source,
        positions: _FakePositionRepository(),
        events: events,
        arrivals: ArrivalEvents(),
        permissions: _FakePermissions(),
        clock: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 8)),
      ),
    );
    await tester.pumpAndSettle();
    expect(snapshots.fetches, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(events.pauses, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(events.resumes, 1);
    expect(snapshots.fetches, 2);

    await source.controller.close();
    await events.controller.close();
  });

  testWidgets('an arrival report reaches the arrival bus', (tester) async {
    final snapshots = _FakeSnapshotRepository();
    final source = _FakeSource();
    final events = _FakeSnapshotEvents();
    final arrivals = ArrivalEvents();
    final positions = _FakePositionRepository(arrivedTaskId: 't1');

    await tester.pumpWidget(
      _home(
        snapshots: snapshots,
        source: source,
        positions: positions,
        events: events,
        arrivals: arrivals,
        permissions: _FakePermissions(),
        clock: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 8)),
      ),
    );
    await tester.pumpAndSettle();

    for (var i = 0; i < 10; i++) {
      source.controller.add(
        PositionFix(
          lat: 12.9716,
          lng: 77.5946,
          recordedAt: DateTime.utc(2026, 12, 2, 9),
        ),
      );
    }
    await tester.pumpAndSettle();

    expect(arrivals.hasArrived('t1'), isTrue);

    await source.controller.close();
    await events.controller.close();
  });

  testWidgets('a slot change clears arrivals from the previous round', (
    tester,
  ) async {
    var current = buildSnapshot();
    final snapshots = _FakeSnapshotRepository(() => current);
    final source = _FakeSource();
    final events = _FakeSnapshotEvents();
    final arrivals = ArrivalEvents();
    arrivals.addReport(zoneId: 'z1', arrived: const ['t1'], unlocked: const []);

    await tester.pumpWidget(
      _home(
        snapshots: snapshots,
        source: source,
        positions: _FakePositionRepository(),
        events: events,
        arrivals: arrivals,
        permissions: _FakePermissions(),
        clock: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 8)),
      ),
    );
    await tester.pumpAndSettle();

    expect(arrivals.hasArrived('t1'), isTrue);

    final json = snapshotJson();
    (json['event'] as Map)['starts_at'] = '2026-12-02T10:00:00Z';
    current = GameSnapshot.fromJson(json);
    events.controller.add(null);
    await tester.pumpAndSettle();

    expect(arrivals.hasArrived('t1'), isFalse);

    await source.controller.close();
    await events.controller.close();
  });

  testWidgets('denied location gates the home and can be granted', (
    tester,
  ) async {
    final source = _FakeSource();
    final events = _FakeSnapshotEvents();
    final positions = _FakePositionRepository();
    final permissions = _FakePermissions(LocationAccess.denied);

    await tester.pumpWidget(
      _home(
        snapshots: _FakeSnapshotRepository(),
        source: source,
        positions: positions,
        events: events,
        arrivals: ArrivalEvents(),
        permissions: permissions,
        clock: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 8)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Location is required'), findsOneWidget);
    expect(find.text('In progress · 1:33'), findsNothing);

    await tester.tap(find.text('Allow location'));
    await tester.pumpAndSettle();

    expect(find.text('In progress · 1:33'), findsOneWidget);

    for (var i = 0; i < 10; i++) {
      source.controller.add(
        PositionFix(
          lat: 12.9716,
          lng: 77.5946,
          recordedAt: DateTime.utc(2026, 12, 2, 9),
        ),
      );
    }
    await tester.pumpAndSettle();

    expect(positions.reports, 1);

    await source.controller.close();
    await events.controller.close();
  });

  testWidgets('permanently denied location opens settings', (tester) async {
    final source = _FakeSource();
    final events = _FakeSnapshotEvents();
    final permissions = _FakePermissions(LocationAccess.deniedForever);

    await tester.pumpWidget(
      _home(
        snapshots: _FakeSnapshotRepository(),
        source: source,
        positions: _FakePositionRepository(),
        events: events,
        arrivals: ArrivalEvents(),
        permissions: permissions,
        clock: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 8)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Location is blocked'), findsOneWidget);

    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();

    expect(permissions.opens, 1);
    expect(find.text('Location is required'), findsOneWidget);

    await source.controller.close();
    await events.controller.close();
  });

  testWidgets('an active meltdown alerts the team before the map', (
    tester,
  ) async {
    final json = snapshotJson();
    json['meltdown'] = {
      'id': 'm1',
      'state': 'active',
      'expires_at': '2026-12-02T09:08:00Z',
      'penalty_pct': 15,
      'sites': [
        {
          'id': 's1',
          'label': 'North',
          'state': 'red',
          'lat': 12.8429,
          'lng': 80.1531,
        },
        {
          'id': 's2',
          'label': 'South',
          'state': 'red',
          'lat': 12.8438,
          'lng': 80.1548,
        },
      ],
    };
    final snapshot = GameSnapshot.fromJson(json);
    final source = _FakeSource();
    final events = _FakeSnapshotEvents();

    await tester.pumpWidget(
      _home(
        snapshots: _FakeSnapshotRepository(() => snapshot),
        source: source,
        positions: _FakePositionRepository(),
        events: events,
        arrivals: ArrivalEvents(),
        permissions: _FakePermissions(),
        clock: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 8)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const ValueKey('meltdown-alert')), findsOneWidget);
    expect(find.text('REACTOR MELTDOWN'), findsOneWidget);
    expect(find.text('North — red'), findsOneWidget);
    expect(
      find.text('0/2 sites fixed · 15% penalty if it fails'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('meltdown-open-map')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('meltdown-alert')), findsNothing);

    await source.controller.close();
    await events.controller.close();
  });

  testWidgets('a consumed shield alerts without a meltdown', (tester) async {
    final json = snapshotJson();
    json['team']['shield_used'] = {
      'sabotage_id': 's-shield',
      'used_at': '2026-12-02T09:00:00Z',
    };
    final snapshots = _FakeSnapshotRepository(
      () => GameSnapshot.fromJson(json),
    );
    final source = _FakeSource();
    final events = _FakeSnapshotEvents();

    await tester.pumpWidget(
      _home(
        snapshots: snapshots,
        source: source,
        positions: _FakePositionRepository(),
        events: events,
        arrivals: ArrivalEvents(),
        permissions: _FakePermissions(),
        clock: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 9)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('shield-used-alert')), findsOneWidget);
    expect(find.text('Shield used'), findsOneWidget);
    expect(find.textContaining('absorbed'), findsOneWidget);

    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shield-used-alert')), findsNothing);

    await source.controller.close();
    await events.controller.close();
  });

  testWidgets('a meltdown alerts over a riddle and opens the map', (
    tester,
  ) async {
    var current = buildSnapshot();
    final snapshots = _FakeSnapshotRepository(() => current);
    final source = _FakeSource();
    final events = _FakeSnapshotEvents();
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const AuthenticatedHome(
            meltdownAutoOpen: Duration(milliseconds: 200),
          ),
        ),
        GoRoute(
          path: '/riddle',
          builder: (_, _) => const Scaffold(body: Text('Riddle screen')),
        ),
        GoRoute(
          path: '/map',
          builder: (_, _) => const Scaffold(body: Text('Meltdown map')),
        ),
      ],
    );

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<SnapshotRepository>.value(value: snapshots),
          RepositoryProvider<LocationService>.value(
            value: SharedLocationService(source),
          ),
          RepositoryProvider<PositionRepository>.value(
            value: _FakePositionRepository(),
          ),
          RepositoryProvider<ArrivalEvents>(create: (_) => ArrivalEvents()),
          RepositoryProvider<LocationPermissions>.value(
            value: _FakePermissions(),
          ),
          RepositoryProvider<ServerClock>.value(
            value: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 8)),
          ),
          RepositoryProvider<ClockRepository>.value(
            value: _FakeClockRepository(),
          ),
          RepositoryProvider<SnapshotEvents>.value(value: events),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    router.push('/riddle');
    await tester.pumpAndSettle();
    expect(find.text('Riddle screen'), findsOneWidget);

    final json = snapshotJson();
    json['meltdown'] = {
      'id': 'm-live',
      'state': 'active',
      'expires_at': '2026-12-02T09:08:00Z',
      'penalty_pct': 10,
      'sites': [
        {
          'id': 's1',
          'label': 'North',
          'state': 'red',
          'lat': 12.8429,
          'lng': 80.1531,
        },
        {
          'id': 's2',
          'label': 'South',
          'state': 'red',
          'lat': 12.8438,
          'lng': 80.1548,
        },
      ],
    };
    current = GameSnapshot.fromJson(json);
    events.controller.add(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Riddle screen'), findsOneWidget);
    expect(find.text('REACTOR MELTDOWN'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Meltdown map'), findsOneWidget);

    await source.controller.close();
    await events.controller.close();
  });
}
