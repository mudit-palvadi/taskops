import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/lootbox/lootbox_repository.dart';
import 'package:player/features/lootbox/lootbox_sheet.dart';

class _FakeLootboxRepository implements LootboxRepository {
  _FakeLootboxRepository({this.failure, this.gate});

  String? failure;
  int failures = 1;
  final result = LootboxOpenResult(
    lootboxId: 'l1',
    rewardKind: 'energy',
    rewardAmount: 50,
    energy: 150,
    points: 430,
    isImposter: false,
    claimedAt: DateTime.utc(2026, 12, 2, 9, 10),
  );
  Completer<void>? gate;
  final keys = <String?>[];

  @override
  Future<LootboxOpenResult> open(
    String lootboxId, {
    String? idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    if (gate != null) await gate!.future;
    if (failure != null && failures > 0) {
      failures -= 1;
      throw LootboxFailure(failure!, code: failure);
    }
    return result;
  }
}

LootboxView _lootbox({
  String status = 'available',
  bool inRange = true,
  bool gateRequired = false,
  bool gatePassed = false,
  double? distanceM = 10,
  double claimRadiusM = 40,
  String? claimedByTeamId,
  String? claimedByName,
  DateTime? claimedAt,
}) {
  return LootboxView(
    id: 'l1',
    status: status,
    lat: 12.9716,
    lng: 77.5946,
    tier: 'common',
    distanceM: distanceM,
    claimRadiusM: claimRadiusM,
    inRange: inRange,
    gateRequired: gateRequired,
    gatePassed: gatePassed,
    claimedByTeamId: claimedByTeamId,
    claimedByName: claimedByName,
    claimedAt: claimedAt,
  );
}

Future<void> _pump(
  WidgetTester tester,
  LootboxView lootbox,
  LootboxRepository repository,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: LootboxSheet(lootbox: lootbox, repository: repository),
      ),
    ),
  );
}

void main() {
  testWidgets('a distant lootbox says how far to walk', (tester) async {
    final repository = _FakeLootboxRepository();
    await _pump(tester, _lootbox(inRange: false, distanceM: 120), repository);

    expect(find.text('Too far away'), findsOneWidget);
    expect(
      find.text('You are 120 m away. Move within 40 m to open it.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('lootbox-open')), findsNothing);
  });

  testWidgets('a gated lootbox asks for the mini-game first', (tester) async {
    final repository = _FakeLootboxRepository();
    await _pump(tester, _lootbox(gateRequired: true), repository);

    expect(find.text('Gate required'), findsOneWidget);
    expect(
      find.text('Pass the mini-game gate to open this lootbox.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('lootbox-gate')), findsOneWidget);
    expect(find.byKey(const ValueKey('lootbox-open')), findsNothing);
  });

  testWidgets('a looted box names the holder', (tester) async {
    final repository = _FakeLootboxRepository();
    await _pump(
      tester,
      _lootbox(
        status: 'looted',
        claimedByTeamId: 'team-2',
        claimedByName: 'Blue Falcons',
        claimedAt: DateTime.utc(2026, 12, 2, 9, 10),
      ),
      repository,
    );

    expect(find.text('Already looted'), findsOneWidget);
    expect(find.text('Opened by Blue Falcons.'), findsOneWidget);
    expect(find.byKey(const ValueKey('lootbox-open')), findsNothing);
  });

  testWidgets('opening shows a spinner then the reward and balances', (
    tester,
  ) async {
    final repository = _FakeLootboxRepository(gate: Completer<void>());
    await _pump(tester, _lootbox(), repository);

    await tester.tap(find.byKey(const ValueKey('lootbox-open')));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(repository.keys, hasLength(1));
    expect(repository.keys.single, isNotNull);
    expect(repository.keys.single!.length, 26);

    repository.gate!.complete();
    await tester.pumpAndSettle();

    expect(find.text('+50 energy'), findsOneWidget);
    expect(find.text('Common tier'), findsOneWidget);
    expect(find.text('Energy 150 · Points 430'), findsOneWidget);
    expect(find.byKey(const ValueKey('lootbox-done')), findsOneWidget);
  });

  testWidgets('a failed open shows an inline error and reuses its key', (
    tester,
  ) async {
    final repository = _FakeLootboxRepository(failure: 'Connection dropped.');
    await _pump(tester, _lootbox(), repository);

    await tester.tap(find.byKey(const ValueKey('lootbox-open')));
    await tester.pumpAndSettle();

    expect(find.text('Connection dropped.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(repository.keys, hasLength(1));
    final firstKey = repository.keys.single;

    await tester.tap(find.byKey(const ValueKey('lootbox-open')));
    await tester.pumpAndSettle();

    expect(repository.keys, hasLength(2));
    expect(repository.keys.last, firstKey);
    expect(find.text('+50 energy'), findsOneWidget);
  });

  testWidgets('an out-of-range server error stays inline', (tester) async {
    final repository = _FakeLootboxRepository(
      failure: 'Move closer to the lootbox.',
    );
    await _pump(tester, _lootbox(), repository);

    await tester.tap(find.byKey(const ValueKey('lootbox-open')));
    await tester.pumpAndSettle();

    expect(find.text('Move closer to the lootbox.'), findsOneWidget);
    expect(find.byKey(const ValueKey('lootbox-open')), findsOneWidget);
  });
}
