import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/cache/snapshot_cache.dart';
import 'package:player/core/clock/clock_repository.dart';
import 'package:player/core/position/location_permissions.dart';
import 'package:player/core/position/position_repository.dart';
import 'package:player/core/position/position_source.dart';
import 'package:player/core/realtime/snapshot_events.dart';
import 'package:player/domain/finish_claim.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/domain/position_fix.dart';
import 'package:player/domain/position_report.dart';
import 'package:player/domain/riddle_session.dart';
import 'package:player/domain/team_header.dart';
import 'package:player/features/auth/auth_repository.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/features/riddle/riddle_repository.dart';
import 'package:player/features/sabotage/sabotage_repository.dart';
import 'package:player/features/shop/shop_repository.dart';
import 'package:player/main.dart';

import 'support/fixtures.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.fail = false, this.signedIn = false});

  final bool fail;
  bool signedIn;
  Completer<TeamHeader>? teamGate;

  @override
  bool get hasSession => signedIn;

  @override
  Future<String> resolveLoginEmail(String teamName) async {
    if (fail) throw const AuthFailure('No team with that name.');
    return 'team@example.test';
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    if (fail) throw const AuthFailure('Wrong password. Try again.');
    signedIn = true;
  }

  @override
  Future<void> signOut() async {
    signedIn = false;
  }

  @override
  Future<TeamHeader> fetchTeam() async {
    final gate = teamGate;
    if (gate != null) return gate.future;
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
  FakeSnapshotRepository({this.json});

  final Map<String, dynamic>? json;

  @override
  Future<GameSnapshot> fetch() async {
    return GameSnapshot.fromJson(json ?? snapshotJson());
  }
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

class FakeSnapshotCache implements SnapshotCache {
  @override
  Future<Map<String, dynamic>?> read(String scope) async => null;

  @override
  Future<void> write(String scope, Map<String, dynamic> data) async {}

  @override
  Future<void> clear(String scope) async {}
}

class FakeLocationPermissions implements LocationPermissions {
  @override
  Future<LocationAccess> check() async => LocationAccess.granted;

  @override
  Future<LocationAccess> request() async => LocationAccess.granted;

  @override
  Future<void> openSettings() async {}
}

class FakeRiddleRepository implements RiddleRepository {
  @override
  Future<RiddleSession> open(String taskId) async {
    return const RiddleSession(
      sessionId: 's1',
      taskId: 't1',
      state: 'active',
      enteredAt: null,
      elapsedSeconds: 93,
    );
  }

  @override
  Future<FinishClaim> complete(String sessionId) async {
    throw UnimplementedError();
  }

  @override
  Future<String> cancelClaim(String claimId) async => 'voided';

  @override
  Future<void> unlock(String sessionId, String passcode) async {}

  @override
  Future<void> exit(String sessionId, String passcode) async {}
}

class FakeShopRepository implements ShopRepository {
  @override
  Future<PurchaseResult> purchase(
    String itemCode, {
    String? idempotencyKey,
  }) async {
    return PurchaseResult(itemCode: itemCode, qty: 1, energy: 80);
  }

  @override
  Future<HintResult> useHint(String taskId, {String? idempotencyKey}) async {
    return HintResult(taskId: taskId, hint: 'A test clue.', alreadyUsed: false);
  }

  @override
  Future<ItemUseResult> useItem(
    String itemCode, {
    String? idempotencyKey,
  }) async {
    return ItemUseResult(itemCode: itemCode, effect: 'active');
  }
}

class FakeSabotageRepository implements SabotageRepository {
  @override
  Future<SabotageResult> useImposter({
    required String kind,
    required List<String> zoneIds,
  }) async {
    return SabotageResult(
      sabotageId: 'sb1',
      kind: kind,
      endsAt: DateTime.utc(2026, 12, 2, 9, 10),
    );
  }
}

void main() {
  testWidgets('a persisted session opens the home without the login form', (
    tester,
  ) async {
    await tester.pumpWidget(
      TaskOpsPlayerApp(
        authRepository: FakeAuthRepository(signedIn: true),
        snapshotRepository: FakeSnapshotRepository(),
        positionSource: EmptyPositionSource(),
        positionRepository: FakePositionRepository(),
        clockRepository: FakeClockRepository(),
        snapshotEvents: EmptySnapshotEvents(),
        riddleRepository: FakeRiddleRepository(),
        shopRepository: FakeShopRepository(),
        sabotageRepository: FakeSabotageRepository(),
        locationPermissions: FakeLocationPermissions(),
        snapshotCache: FakeSnapshotCache(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('team-name')), findsNothing);
    expect(find.text('TASKOPS'), findsOneWidget);
  });

  testWidgets('a persisted session shows a splash while restoring', (
    tester,
  ) async {
    final gate = Completer<TeamHeader>();
    final auth = FakeAuthRepository(signedIn: true)..teamGate = gate;

    await tester.pumpWidget(
      TaskOpsPlayerApp(
        authRepository: auth,
        snapshotRepository: FakeSnapshotRepository(),
        positionSource: EmptyPositionSource(),
        positionRepository: FakePositionRepository(),
        clockRepository: FakeClockRepository(),
        snapshotEvents: EmptySnapshotEvents(),
        riddleRepository: FakeRiddleRepository(),
        shopRepository: FakeShopRepository(),
        sabotageRepository: FakeSabotageRepository(),
        locationPermissions: FakeLocationPermissions(),
        snapshotCache: FakeSnapshotCache(),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('auth_restoring')), findsOneWidget);

    gate.complete(
      const TeamHeader(
        id: 'team-1',
        name: 'Blue Falcons',
        color: '#3FA9F5',
        points: 0,
        energy: 0,
        isImposter: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('auth_restoring')), findsNothing);
    expect(find.text('TASKOPS'), findsOneWidget);
  });

  testWidgets('team signs in and sees the riddle list', (tester) async {
    await tester.pumpWidget(
      TaskOpsPlayerApp(
        authRepository: FakeAuthRepository(),
        snapshotRepository: FakeSnapshotRepository(),
        positionSource: EmptyPositionSource(),
        positionRepository: FakePositionRepository(),
        clockRepository: FakeClockRepository(),
        snapshotEvents: EmptySnapshotEvents(),
        riddleRepository: FakeRiddleRepository(),
        shopRepository: FakeShopRepository(),
        sabotageRepository: FakeSabotageRepository(),
        locationPermissions: FakeLocationPermissions(),
        snapshotCache: FakeSnapshotCache(),
      ),
    );

    expect(find.text('Task Ops 5'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('team-name')), 'Blue Falcons');
    await tester.enterText(find.byKey(const Key('password')), 'secret123');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(find.text('TASKOPS'), findsOneWidget);
    expect(find.text('Find the red door.'), findsWidgets);
    expect(find.text('Paused · 4:00'), findsOneWidget);
  });

  testWidgets('the active riddle opens from home with its zone', (
    tester,
  ) async {
    await tester.pumpWidget(
      TaskOpsPlayerApp(
        authRepository: FakeAuthRepository(),
        snapshotRepository: FakeSnapshotRepository(),
        positionSource: EmptyPositionSource(),
        positionRepository: FakePositionRepository(),
        clockRepository: FakeClockRepository(),
        snapshotEvents: EmptySnapshotEvents(),
        riddleRepository: FakeRiddleRepository(),
        shopRepository: FakeShopRepository(),
        sabotageRepository: FakeSabotageRepository(),
        locationPermissions: FakeLocationPermissions(),
        snapshotCache: FakeSnapshotCache(),
      ),
    );

    await tester.enterText(find.byKey(const Key('team-name')), 'Blue Falcons');
    await tester.enterText(find.byKey(const Key('password')), 'secret123');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('In progress · 1:33'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Your riddle'), findsOneWidget);
    expect(find.textContaining('Zone '), findsNothing);
    expect(find.text("You're here"), findsOneWidget);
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
        riddleRepository: FakeRiddleRepository(),
        shopRepository: FakeShopRepository(),
        sabotageRepository: FakeSabotageRepository(),
        locationPermissions: FakeLocationPermissions(),
        snapshotCache: FakeSnapshotCache(),
      ),
    );

    await tester.enterText(find.byKey(const Key('team-name')), 'Ghost Team');
    await tester.enterText(find.byKey(const Key('password')), 'wrongpass');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(find.text('No team with that name.'), findsOneWidget);
    expect(find.text('Find the red door.'), findsNothing);
  });

  testWidgets('a team signs out from settings', (tester) async {
    await tester.pumpWidget(
      TaskOpsPlayerApp(
        authRepository: FakeAuthRepository(),
        snapshotRepository: FakeSnapshotRepository(),
        positionSource: EmptyPositionSource(),
        positionRepository: FakePositionRepository(),
        clockRepository: FakeClockRepository(),
        snapshotEvents: EmptySnapshotEvents(),
        riddleRepository: FakeRiddleRepository(),
        shopRepository: FakeShopRepository(),
        sabotageRepository: FakeSabotageRepository(),
        locationPermissions: FakeLocationPermissions(),
        snapshotCache: FakeSnapshotCache(),
      ),
    );

    await tester.enterText(find.byKey(const Key('team-name')), 'Blue Falcons');
    await tester.enterText(find.byKey(const Key('password')), 'secret123');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('team-name')), findsOneWidget);
    expect(find.text('Blue Falcons'), findsNothing);
  });

  testWidgets('the home shop button opens the shop', (tester) async {
    await tester.pumpWidget(
      TaskOpsPlayerApp(
        authRepository: FakeAuthRepository(),
        snapshotRepository: FakeSnapshotRepository(),
        positionSource: EmptyPositionSource(),
        positionRepository: FakePositionRepository(),
        clockRepository: FakeClockRepository(),
        snapshotEvents: EmptySnapshotEvents(),
        riddleRepository: FakeRiddleRepository(),
        shopRepository: FakeShopRepository(),
        sabotageRepository: FakeSabotageRepository(),
        locationPermissions: FakeLocationPermissions(),
        snapshotCache: FakeSnapshotCache(),
      ),
    );

    await tester.enterText(find.byKey(const Key('team-name')), 'Blue Falcons');
    await tester.enterText(find.byKey(const Key('password')), 'secret123');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Shop'));
    await tester.pumpAndSettle();

    expect(find.text('Shop'), findsOneWidget);
    expect(find.text('120 energy'), findsOneWidget);
    expect(find.text('The shop is empty right now.'), findsOneWidget);
  });

  testWidgets('an imposter opens sabotage from home', (tester) async {
    final json = snapshotJson();
    (json['team'] as Map)['is_imposter'] = true;

    await tester.pumpWidget(
      TaskOpsPlayerApp(
        authRepository: FakeAuthRepository(),
        snapshotRepository: FakeSnapshotRepository(json: json),
        positionSource: EmptyPositionSource(),
        positionRepository: FakePositionRepository(),
        clockRepository: FakeClockRepository(),
        snapshotEvents: EmptySnapshotEvents(),
        riddleRepository: FakeRiddleRepository(),
        shopRepository: FakeShopRepository(),
        sabotageRepository: FakeSabotageRepository(),
        locationPermissions: FakeLocationPermissions(),
        snapshotCache: FakeSnapshotCache(),
      ),
    );

    await tester.enterText(find.byKey(const Key('team-name')), 'Blue Falcons');
    await tester.enterText(find.byKey(const Key('password')), 'secret123');
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(find.text('Imposter power'), findsOneWidget);

    await tester.tap(find.text('Imposter power'));
    await tester.pumpAndSettle();

    expect(find.text('Sabotage'), findsOneWidget);
    expect(find.text('Imposter power available'), findsOneWidget);
    expect(find.text('Reactor meltdown'), findsOneWidget);
    expect(find.text('Coming soon'), findsNothing);
    expect(
      find.byKey(const ValueKey('sabotage-option-reactor')),
      findsOneWidget,
    );
  });
}
