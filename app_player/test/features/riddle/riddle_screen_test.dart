import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/clock/server_clock.dart';
import 'package:player/domain/finish_claim.dart';
import 'package:player/domain/riddle_session.dart';
import 'package:player/features/riddle/riddle_repository.dart';
import 'package:player/features/riddle/riddle_screen.dart';

class _FakeRepository implements RiddleRepository {
  bool failUnlock = false;
  String cancelState = 'voided';
  int cancelCalls = 0;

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
    if (failUnlock) throw const RiddleFailure('Wrong passcode.');
  }
}

Widget _app(_FakeRepository repository) {
  return MultiRepositoryProvider(
    providers: [
      RepositoryProvider<RiddleRepository>.value(value: repository),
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
                  builder: (context) => const RiddleScreen(
                    taskId: 't1',
                    riddleMd: 'Find the red door.',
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

Future<void> _open(WidgetTester tester, _FakeRepository repository) async {
  await tester.pumpWidget(_app(repository));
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

  testWidgets('back on a running riddle asks for the passcode', (tester) async {
    await _open(tester, _FakeRepository());

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Pause this riddle'), findsOneWidget);
    expect(find.text('open riddle'), findsNothing);
  });

  testWidgets('a wrong passcode explains why and keeps the sheet open', (
    tester,
  ) async {
    final repository = _FakeRepository()..failUnlock = true;
    await _open(tester, repository);

    await tester.tap(find.text('Pause with passcode'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tap(find.widgetWithText(FilledButton, 'Pause'));
    await tester.pumpAndSettle();

    expect(find.text('Wrong passcode.'), findsWidgets);
    expect(find.text('Pause this riddle'), findsOneWidget);
  });

  testWidgets('a correct passcode pauses and unlocks the riddle', (
    tester,
  ) async {
    await _open(tester, _FakeRepository());

    await tester.tap(find.text('Pause with passcode'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Pause'));
    await tester.pumpAndSettle();

    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('Back to home'), findsOneWidget);
  });
}
