import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/clock/clock_repository.dart';
import 'package:player/core/clock/server_clock.dart';
import 'package:player/core/position/arrival_events.dart';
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
  int fetches = 0;

  @override
  Future<GameSnapshot> fetch() async {
    fetches += 1;
    return buildSnapshot();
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
  required ServerClock clock,
}) {
  return MultiRepositoryProvider(
    providers: [
      RepositoryProvider<SnapshotRepository>.value(value: snapshots),
      RepositoryProvider<PositionSource>.value(value: source),
      RepositoryProvider<PositionRepository>.value(value: positions),
      RepositoryProvider<ArrivalEvents>.value(value: arrivals),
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
}
