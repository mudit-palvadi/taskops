import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/clock/clock_repository.dart';
import 'package:player/core/clock/server_clock.dart';
import 'package:player/core/position/position_repository.dart';
import 'package:player/core/position/position_source.dart';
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
  int reports = 0;

  @override
  Future<PositionReport> report(List<PositionFix> fixes) async {
    reports += 1;
    return PositionReport(
      accepted: fixes.length,
      zoneId: 'z1',
      unlockedTaskIds: const ['t1'],
      arrivedTaskIds: const [],
      sessionElapsedSeconds: null,
    );
  }
}

void main() {
  testWidgets('a reveal report reloads the snapshot', (tester) async {
    final snapshots = _FakeSnapshotRepository();
    final source = _FakeSource();
    final positions = _FakePositionRepository();
    final clock = ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 8));

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<SnapshotRepository>.value(value: snapshots),
          RepositoryProvider<PositionSource>.value(value: source),
          RepositoryProvider<PositionRepository>.value(value: positions),
          RepositoryProvider<ServerClock>.value(value: clock),
          RepositoryProvider<ClockRepository>.value(
            value: _FakeClockRepository(),
          ),
        ],
        child: const MaterialApp(home: AuthenticatedHome()),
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
  });
}
