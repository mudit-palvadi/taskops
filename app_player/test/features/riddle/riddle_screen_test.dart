import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/clock/server_clock.dart';
import 'package:player/core/position/arrival_events.dart';
import 'package:player/core/realtime/snapshot_events.dart';
import 'package:player/domain/finish_claim.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/domain/riddle_session.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/features/riddle/riddle_repository.dart';
import 'package:player/features/riddle/riddle_screen.dart';
import 'package:player/features/shop/shop_repository.dart';

import '../../support/fixtures.dart';

class _FakeRepository implements RiddleRepository {
  bool failUnlock = false;
  bool failExit = false;
  String cancelState = 'voided';
  int cancelCalls = 0;
  int unlockCalls = 0;
  int exitCalls = 0;

  final session = const RiddleSession(
    sessionId: 's1',
    taskId: 't1',
    state: 'active',
    enteredAt: null,
    elapsedSeconds: 93,
  );

  final claim = const FinishClaim(
    claimId: 'c1',
    code: 'ABC123',
    qrPayload: 'TO5|c1|team|task|660',
    createdAt: null,
    elapsedSeconds: 660,
  );

  @override
  Future<RiddleSession> open(String taskId) async => session;

  @override
  Future<FinishClaim> complete(String sessionId) async => claim;

  @override
  Future<String> cancelClaim(String claimId) async {
    cancelCalls += 1;
    return cancelState;
  }

  @override
  Future<void> unlock(String sessionId, String passcode) async {
    unlockCalls += 1;
    if (failUnlock) throw const RiddleFailure('Wrong passcode.');
  }

  @override
  Future<void> exit(String sessionId, String passcode) async {
    exitCalls += 1;
    if (failExit) throw const RiddleFailure('Wrong passcode.');
  }
}

class _SnapshotFake implements SnapshotRepository {
  _SnapshotFake({this.phase = 'live', this.taskState});

  final String phase;
  final String? taskState;

  @override
  Future<GameSnapshot> fetch() async {
    final json = snapshotJson();
    (json['event'] as Map)['phase'] = phase;
    final state = taskState;
    if (state != null) {
      for (final task in json['tasks'] as List) {
        (task as Map)['state'] = state;
      }
    }
    return GameSnapshot.fromJson(json);
  }
}

class _FakeSnapshotEvents implements SnapshotEvents {
  final controller = StreamController<void>.broadcast();

  @override
  Stream<void> watch({required String eventId, required String teamId}) {
    return controller.stream;
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}
}

class _FakeShopRepository implements ShopRepository {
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

Widget _app(
  _FakeRepository repository, {
  String? zoneLabel,
  bool arrived = false,
  double? lat,
  double? lng,
  ArrivalEvents? arrivals,
  _SnapshotFake? snapshots,
  _FakeSnapshotEvents? events,
  String phase = 'live',
}) {
  return MultiRepositoryProvider(
    providers: [
      RepositoryProvider<RiddleRepository>.value(value: repository),
      RepositoryProvider<SnapshotRepository>.value(
        value: snapshots ?? _SnapshotFake(),
      ),
      RepositoryProvider<ArrivalEvents>.value(
        value: arrivals ?? ArrivalEvents(),
      ),
      RepositoryProvider<SnapshotEvents>.value(
        value: events ?? _FakeSnapshotEvents(),
      ),
      RepositoryProvider<ShopRepository>.value(value: _FakeShopRepository()),
      RepositoryProvider<ServerClock>.value(
        value: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 9)),
      ),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => RiddleScreen(
                    taskId: 't1',
                    riddleMd: 'Find the red door.',
                    zoneLabel: zoneLabel,
                    arrived: arrived,
                    lat: lat,
                    lng: lng,
                    eventId: 'e1',
                    teamId: 'team1',
                    phase: phase,
                    tickInterval: null,
                  ),
                ),
              ),
              child: const Text('open riddle'),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _open(
  WidgetTester tester,
  _FakeRepository repository, {
  String? zoneLabel,
  bool arrived = false,
  double? lat,
  double? lng,
  ArrivalEvents? arrivals,
  _SnapshotFake? snapshots,
  _FakeSnapshotEvents? events,
  String phase = 'live',
}) async {
  await tester.pumpWidget(
    _app(
      repository,
      zoneLabel: zoneLabel,
      arrived: arrived,
      lat: lat,
      lng: lng,
      arrivals: arrivals,
      snapshots: snapshots,
      events: events,
      phase: phase,
    ),
  );
  await tester.tap(find.text('open riddle'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an active riddle shows its text and elapsed time', (
    tester,
  ) async {
    await _open(tester, _FakeRepository());

    expect(find.text('Find the red door.'), findsOneWidget);
    expect(find.text('1:33'), findsOneWidget);
    expect(find.text('Complete task'), findsOneWidget);
  });

  testWidgets('names the zone but hides arrival before it is confirmed', (
    tester,
  ) async {
    await _open(tester, _FakeRepository(), zoneLabel: 'A1');

    expect(find.text('Zone A1'), findsOneWidget);
    expect(find.text("You're here"), findsNothing);
    expect(find.textContaining('12.97160'), findsNothing);
  });

  testWidgets('shows the arrival banner and coordinates after arrival', (
    tester,
  ) async {
    await _open(
      tester,
      _FakeRepository(),
      zoneLabel: 'A1',
      arrived: true,
      lat: 12.9716,
      lng: 77.5946,
    );

    expect(find.text("You're here"), findsOneWidget);
    expect(find.textContaining('12.97160, 77.59460'), findsOneWidget);
    expect(find.textContaining('Find the volunteer'), findsOneWidget);
  });

  testWidgets('an arrival while the riddle is open shows the banner', (
    tester,
  ) async {
    final arrivals = ArrivalEvents();
    await _open(tester, _FakeRepository(), arrivals: arrivals);
    expect(find.text("You're here"), findsNothing);

    arrivals.addAll(['t1']);
    await tester.pumpAndSettle();

    expect(find.text("You're here"), findsOneWidget);
    expect(find.textContaining('12.97160, 77.59460'), findsOneWidget);
  });

  testWidgets('an event close disables completing the riddle', (tester) async {
    final events = _FakeSnapshotEvents();
    await _open(
      tester,
      _FakeRepository(),
      events: events,
      snapshots: _SnapshotFake(phase: 'frozen'),
    );

    final button = find.widgetWithText(FilledButton, 'Complete task');
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);

    events.controller.add(null);
    await tester.pumpAndSettle();

    expect(find.textContaining('The event is closed'), findsOneWidget);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);

    await events.controller.close();
  });

  testWidgets('complete task shows the QR and claim code', (tester) async {
    await _open(tester, _FakeRepository());

    await tester.tap(find.text('Complete task'));
    await tester.pumpAndSettle();

    expect(find.text('ABC123'), findsOneWidget);
    expect(find.text('Show this to a volunteer'), findsOneWidget);
  });

  testWidgets('leaving the QR voided returns to the running riddle', (
    tester,
  ) async {
    final repository = _FakeRepository();
    await _open(tester, repository);
    await tester.tap(find.text('Complete task'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(repository.cancelCalls, 1);
    expect(find.text('Find the red door.'), findsOneWidget);
    expect(find.text('ABC123'), findsNothing);
  });

  testWidgets('leaving a redeemed QR closes the riddle', (tester) async {
    final repository = _FakeRepository()..cancelState = 'redeemed';
    await _open(tester, repository);
    await tester.tap(find.text('Complete task'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(repository.cancelCalls, 1);
    expect(find.text('open riddle'), findsOneWidget);
  });

  testWidgets('a redeemed claim closes the QR when the snapshot completes', (
    tester,
  ) async {
    final events = _FakeSnapshotEvents();
    await _open(
      tester,
      _FakeRepository(),
      events: events,
      snapshots: _SnapshotFake(taskState: 'completed'),
    );
    await tester.tap(find.text('Complete task'));
    await tester.pumpAndSettle();
    expect(find.text('ABC123'), findsOneWidget);

    events.controller.add(null);
    await tester.pumpAndSettle();

    expect(find.text('Task complete'), findsOneWidget);
    expect(find.text('ABC123'), findsNothing);
    await events.controller.close();
  });

  testWidgets('back on a running riddle asks for the passcode', (tester) async {
    await _open(tester, _FakeRepository());

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Leave this riddle'), findsOneWidget);
    expect(find.text('Leave riddle'), findsOneWidget);
    expect(find.text('Pause with station volunteer'), findsOneWidget);
    expect(find.text('open riddle'), findsNothing);
  });

  testWidgets('a wrong passcode explains why and keeps the sheet open', (
    tester,
  ) async {
    final repository = _FakeRepository()..failExit = true;
    await _open(tester, repository);

    await tester.tap(find.text('Leave or pause'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tap(find.widgetWithText(FilledButton, 'Leave riddle'));
    await tester.pumpAndSettle();

    expect(find.text('Wrong passcode.'), findsWidgets);
    expect(find.text('Leave this riddle'), findsOneWidget);
  });

  testWidgets('any volunteer passcode exits the riddle', (tester) async {
    final repository = _FakeRepository();
    await _open(tester, repository);

    await tester.tap(find.text('Leave or pause'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Leave riddle'));
    await tester.pumpAndSettle();

    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('Back to home'), findsOneWidget);
    expect(repository.exitCalls, 1);
    expect(repository.unlockCalls, 0);
  });

  testWidgets('the station pause action still uses the station passcode', (
    tester,
  ) async {
    final repository = _FakeRepository();
    await _open(tester, repository);

    await tester.tap(find.text('Leave or pause'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(
      find.widgetWithText(TextButton, 'Pause with station volunteer'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Paused'), findsOneWidget);
    expect(repository.unlockCalls, 1);
    expect(repository.exitCalls, 0);
  });
}
