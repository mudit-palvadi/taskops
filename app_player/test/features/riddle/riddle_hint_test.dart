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
import 'package:player/ui/theme.dart';

import '../../support/fixtures.dart';

class _FakeRiddle implements RiddleRepository {
  @override
  Future<RiddleSession> open(String taskId) async {
    return RiddleSession(
      sessionId: 's1',
      taskId: taskId,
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

class _FakeSnapshots implements SnapshotRepository {
  _FakeSnapshots(this.json);

  final Map<String, dynamic> json;
  int fetches = 0;

  @override
  Future<GameSnapshot> fetch() async {
    fetches += 1;
    return GameSnapshot.fromJson(json);
  }
}

class _FakeShop implements ShopRepository {
  _FakeShop({this.alreadyUsed = false, this.owned = 0});

  bool alreadyUsed;
  int owned;
  int purchaseFailures = 0;
  String? failure;
  final purchases = <String>[];
  final hintTasks = <String>[];
  final purchaseKeys = <String?>[];
  final useKeys = <String?>[];

  @override
  Future<PurchaseResult> purchase(
    String itemCode, {
    String? idempotencyKey,
  }) async {
    purchaseKeys.add(idempotencyKey);
    if (failure != null) throw ShopFailure(failure!);
    if (purchaseFailures > 0) {
      purchaseFailures -= 1;
      throw const ShopFailure('The connection dropped.');
    }
    purchases.add(itemCode);
    owned += 1;
    return PurchaseResult(itemCode: itemCode, qty: owned, energy: 80);
  }

  @override
  Future<HintResult> useHint(String taskId, {String? idempotencyKey}) async {
    useKeys.add(idempotencyKey);
    if (failure != null) throw ShopFailure(failure!);
    if (alreadyUsed) {
      hintTasks.add(taskId);
      return HintResult(
        taskId: taskId,
        hint: 'Look behind the fountain.',
        alreadyUsed: true,
      );
    }
    if (owned <= 0) {
      throw const ShopFailure(
        "You don't own that item.",
        code: 'item_not_owned',
      );
    }
    owned -= 1;
    hintTasks.add(taskId);
    return HintResult(
      taskId: taskId,
      hint: 'Look behind the fountain.',
      alreadyUsed: false,
    );
  }

  @override
  Future<ItemUseResult> useItem(
    String itemCode, {
    String? idempotencyKey,
  }) async {
    return ItemUseResult(itemCode: itemCode, effect: 'active');
  }
}

class _EmptySnapshotEvents implements SnapshotEvents {
  @override
  Stream<void> watch({required String eventId, required String teamId}) {
    return const Stream<void>.empty();
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}
}

Map<String, dynamic> _hintJson({
  int energy = 120,
  int? cost = 40,
  int owned = 0,
}) {
  final json = snapshotJson();
  (json['team'] as Map)['energy'] = energy;
  json['shop'] = {
    'items': [
      {'code': 'hint', 'name': 'Hint', 'cost': cost, 'purchase_limit': null},
    ],
    'owned': [
      if (owned > 0) {'code': 'hint', 'qty': owned},
    ],
  };
  return json;
}

Future<void> _open(
  WidgetTester tester, {
  required _FakeShop shop,
  required _FakeSnapshots snapshots,
  String? zoneLabel,
}) async {
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<RiddleRepository>.value(value: _FakeRiddle()),
        RepositoryProvider<SnapshotRepository>.value(value: snapshots),
        RepositoryProvider<ArrivalEvents>(create: (_) => ArrivalEvents()),
        RepositoryProvider<SnapshotEvents>.value(value: _EmptySnapshotEvents()),
        RepositoryProvider<ServerClock>.value(
          value: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 2, 9)),
        ),
        RepositoryProvider<ShopRepository>.value(value: shop),
      ],
      child: MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (context) => RiddleScreen(
                      taskId: 't1',
                      riddleMd: 'Find the red door.',
                      zoneLabel: zoneLabel,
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
    ),
  );
  await tester.tap(find.text('open riddle'));
  await tester.pumpAndSettle();
}

Future<void> _openHintSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('riddle-hint')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('buying a hint confirms the price and reveals the clue', (
    tester,
  ) async {
    final shop = _FakeShop();
    final snapshots = _FakeSnapshots(_hintJson());
    await _open(tester, shop: shop, snapshots: snapshots);

    await _openHintSheet(tester);

    expect(find.text('Use a hint?'), findsOneWidget);
    expect(find.text('40 energy'), findsOneWidget);
    expect(find.text('120 energy'), findsOneWidget);
    expect(find.text('Buy and use hint'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('riddle-hint-confirm')));
    await tester.pumpAndSettle();

    expect(shop.purchases, ['hint']);
    expect(shop.hintTasks, ['t1']);
    expect(shop.purchaseKeys, hasLength(1));
    expect(shop.purchaseKeys.single, isNotNull);
    expect(shop.useKeys, hasLength(2));
    expect(shop.useKeys.first, shop.useKeys.last);
    expect(shop.useKeys.first, isNot(shop.purchaseKeys.single));
    expect(find.text('Look behind the fountain.'), findsOneWidget);
    expect(find.text('Your hint'), findsOneWidget);
    expect(find.text('Find the red door.'), findsOneWidget);
    expect(find.text('1:33'), findsOneWidget);
    expect(find.text('Use a hint?'), findsNothing);
  });

  testWidgets('an owned hint is used without buying another', (tester) async {
    final shop = _FakeShop(owned: 1);
    final snapshots = _FakeSnapshots(_hintJson(owned: 1));
    await _open(tester, shop: shop, snapshots: snapshots);

    await _openHintSheet(tester);

    expect(find.text('Use hint'), findsOneWidget);
    expect(find.textContaining('Nothing is bought'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('riddle-hint-confirm')));
    await tester.pumpAndSettle();

    expect(shop.purchases, isEmpty);
    expect(shop.purchaseKeys, isEmpty);
    expect(shop.useKeys, hasLength(1));
    expect(shop.useKeys.single, isNotNull);
    expect(shop.hintTasks, ['t1']);
    expect(find.text('Look behind the fountain.'), findsOneWidget);
  });

  testWidgets('an already used hint is labelled and still revealed', (
    tester,
  ) async {
    final shop = _FakeShop(alreadyUsed: true);
    final snapshots = _FakeSnapshots(_hintJson());
    await _open(tester, shop: shop, snapshots: snapshots);
    await _openHintSheet(tester);

    await tester.tap(find.byKey(const ValueKey('riddle-hint-confirm')));
    await tester.pumpAndSettle();

    expect(shop.purchases, isEmpty);
    expect(shop.purchaseKeys, isEmpty);
    expect(shop.useKeys, hasLength(1));
    expect(find.text('Hint already used'), findsOneWidget);
    expect(find.text('You already used a hint on this task.'), findsOneWidget);
    expect(find.text('Look behind the fountain.'), findsOneWidget);
  });

  testWidgets('a short energy balance blocks the hint purchase', (
    tester,
  ) async {
    final shop = _FakeShop();
    final snapshots = _FakeSnapshots(_hintJson(energy: 10));
    await _open(tester, shop: shop, snapshots: snapshots);

    await _openHintSheet(tester);

    expect(find.text('You need 30 more energy.'), findsOneWidget);
    final confirm = tester.widget<FilledButton>(
      find.byKey(const ValueKey('riddle-hint-confirm')),
    );
    expect(confirm.onPressed, isNull);
    expect(shop.purchases, isEmpty);
    expect(shop.purchaseKeys, isEmpty);
    expect(shop.useKeys, isEmpty);
    expect(shop.hintTasks, isEmpty);
  });

  testWidgets('a failed hint purchase retries with the same keys', (
    tester,
  ) async {
    final shop = _FakeShop()..purchaseFailures = 1;
    final snapshots = _FakeSnapshots(_hintJson());
    await _open(tester, shop: shop, snapshots: snapshots);
    await _openHintSheet(tester);

    await tester.tap(find.byKey(const ValueKey('riddle-hint-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('Use a hint?'), findsOneWidget);
    expect(find.text('The connection dropped.'), findsOneWidget);
    expect(shop.purchases, isEmpty);
    expect(shop.purchaseKeys, hasLength(1));
    expect(shop.useKeys, hasLength(1));
    final purchaseKey = shop.purchaseKeys.single;
    final useKey = shop.useKeys.single;
    expect(purchaseKey, isNotNull);
    expect(useKey, isNotNull);

    await tester.tap(find.byKey(const ValueKey('riddle-hint-confirm')));
    await tester.pumpAndSettle();

    expect(shop.purchases, ['hint']);
    expect(shop.purchaseKeys, hasLength(2));
    expect(shop.purchaseKeys.last, purchaseKey);
    expect(shop.useKeys, hasLength(3));
    expect(shop.useKeys[1], useKey);
    expect(shop.useKeys[2], useKey);
    expect(find.text('Look behind the fountain.'), findsOneWidget);
  });

  testWidgets('a rejected hint explains why and keeps the sheet open', (
    tester,
  ) async {
    final shop = _FakeShop()
      ..failure = shopFailureMessage('hint_not_available');
    final snapshots = _FakeSnapshots(_hintJson());
    await _open(tester, shop: shop, snapshots: snapshots);
    await _openHintSheet(tester);

    await tester.tap(find.byKey(const ValueKey('riddle-hint-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('Use a hint?'), findsOneWidget);
    expect(find.text('No hint is available for this riddle.'), findsOneWidget);
  });

  testWidgets('the hint sheet ignores a barrier tap', (tester) async {
    final shop = _FakeShop();
    final snapshots = _FakeSnapshots(_hintJson());
    await _open(tester, shop: shop, snapshots: snapshots);
    await _openHintSheet(tester);

    expect(find.text('Cancel'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(find.text('Use a hint?'), findsOneWidget);
  });

  testWidgets('the hint button and sheet fit a phone screen', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shop = _FakeShop();
    final snapshots = _FakeSnapshots(_hintJson());
    await _open(tester, shop: shop, snapshots: snapshots, zoneLabel: 'A1');
    await _openHintSheet(tester);

    expect(find.text('Use a hint?'), findsOneWidget);
    expect(find.text('Buy and use hint'), findsOneWidget);
  });
}
