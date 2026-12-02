import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/clock/clock_repository.dart';
import 'package:player/core/position/position_repository.dart';
import 'package:player/core/position/position_source.dart';
import 'package:player/core/realtime/snapshot_events.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/domain/position_fix.dart';
import 'package:player/domain/position_report.dart';
import 'package:player/domain/team_header.dart';
import 'package:player/features/auth/auth_repository.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/main.dart';

import 'support/fixtures.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.fail = false});

  final bool fail;

  @override
  Future<String> resolveLoginEmail(String teamName) async {
    if (fail) throw const AuthFailure('No team with that name.');
    return 'team@example.test';
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    if (fail) throw const AuthFailure('Wrong password. Try again.');
  }

  @override
  Future<TeamHeader> fetchTeam() async {
    return const TeamHeader(
      id: 'team-1',
      name: 'Blue Falcons',
      color: '#3FA9F5',
      points: 0,
      energy: 0,
      isImposter: false,
    );
  }
}

class FakeSnapshotRepository implements SnapshotRepository {
  @override
  Future<GameSnapshot> fetch() async => buildSnapshot();
}

class EmptyPositionSource implements PositionSource {
  @override
  Stream<PositionFix> watch() => const Stream.empty();
}

class FakePositionRepository implements PositionRepository {
  @override
  Future<PositionReport> report(List<PositionFix> fixes) async {
    return PositionReport(
      accepted: fixes.length,
      zoneId: null,
      unlockedTaskIds: const [],
      arrivedTaskIds: const [],
      sessionElapsedSeconds: null,
    );
  }
}

class FakeClockRepository implements ClockRepository {
  @override
  Future<DateTime> serverTime() async => DateTime.utc(2026, 12, 2, 9);
}

class EmptySnapshotEvents implements SnapshotEvents {
  @override
  Stream<void> watch({required String eventId, required String teamId}) {
    return const Stream<void>.empty();
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}
}

void main() {
  testWidgets('team signs in and sees the riddle list', (tester) async {
    await tester.pumpWidget(
      TaskOpsPlayerApp(
        authRepository: FakeAuthRepository(),
        snapshotRepository: FakeSnapshotRepository(),
        positionSource: EmptyPositionSource(),
        positionRepository: FakePositionRepository(),
        clockRepository: FakeClockRepository(),
        snapshotEvents: EmptySnapshotEvents(),
      ),
    );

    expect(find.text('Task Ops 5'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('team-name')), 'Blue Falcons');
    await tester.enterText(find.byKey(const Key('password')), 'secret123');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(find.text('Blue Falcons'), findsWidgets);
    expect(find.text('Find the red door.'), findsWidgets);
    expect(find.text('Paused riddles'), findsOneWidget);
  });

  testWidgets('wrong credentials show a specific error', (tester) async {
    await tester.pumpWidget(
      TaskOpsPlayerApp(
        authRepository: FakeAuthRepository(fail: true),
        snapshotRepository: FakeSnapshotRepository(),
        positionSource: EmptyPositionSource(),
        positionRepository: FakePositionRepository(),
        clockRepository: FakeClockRepository(),
        snapshotEvents: EmptySnapshotEvents(),
      ),
    );

    await tester.enterText(find.byKey(const Key('team-name')), 'Ghost Team');
    await tester.enterText(find.byKey(const Key('password')), 'wrongpass');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(find.text('No team with that name.'), findsOneWidget);
    expect(find.text('Find the red door.'), findsNothing);
  });
}
