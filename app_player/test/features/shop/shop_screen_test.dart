import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/features/radar/radar_overlay.dart';
import 'package:player/features/shop/shop_repository.dart';
import 'package:player/features/shop/shop_screen.dart';
import 'package:player/ui/theme.dart';

import '../../support/fixtures.dart';

class _FakeSnapshots implements SnapshotRepository, SnapshotCacheSource {
  _FakeSnapshots(this.json, {this.cached});

  final Map<String, dynamic> json;
  final GameSnapshot? cached;
  Completer<GameSnapshot>? gate;
  int fetches = 0;

  @override
  GameSnapshot? get latest => cached;

  @override
  Future<GameSnapshot?> readCached() async => cached;

  @override
  Future<void> clearCached() async {}

  @override
  Future<GameSnapshot> fetch() async {
    fetches += 1;
    if (gate != null) return gate!.future;
    return GameSnapshot.fromJson(json);
  }
}

class _FakeShop implements ShopRepository {
  _FakeShop({this.failure, this.onPurchase});

  String? failure;
  int failures = 1;
  Completer<void>? purchaseGate;
  void Function(String itemCode)? onPurchase;
  final purchases = <String>[];
  final purchaseKeys = <String?>[];
  final uses = <String>[];

  @override
  Future<PurchaseResult> purchase(
    String itemCode, {
    String? idempotencyKey,
  }) async {
    purchaseKeys.add(idempotencyKey);
    if (purchaseGate != null) await purchaseGate!.future;
    if (failure != null && failures > 0) {
      failures -= 1;
      throw ShopFailure(failure!);
    }
    purchases.add(itemCode);
    onPurchase?.call(itemCode);
    return PurchaseResult(itemCode: itemCode, qty: 1, energy: 60);
  }

  @override
  Future<HintResult> useHint(String taskId, {String? idempotencyKey}) async {
    return HintResult(taskId: taskId, hint: 'Clue.', alreadyUsed: false);
  }

  @override
  Future<ItemUseResult> useItem(
    String itemCode, {
    String? idempotencyKey,
  }) async {
    uses.add(itemCode);
    if (itemCode == 'radar') {
      return ItemUseResult(
        itemCode: itemCode,
        effect: 'radar',
        expiresAt: DateTime.now().add(const Duration(seconds: 30)),
        teams: const [
          RadarTeamView(
            teamId: 'team-1',
            name: 'Blue Falcons',
            color: '#3FA9F5',
            lat: 12.9716,
            lng: 77.5946,
          ),
        ],
      );
    }
    return ItemUseResult(
      itemCode: itemCode,
      effect: 'active',
      shieldUntil: DateTime.now().add(const Duration(minutes: 10)),
    );
  }
}

Map<String, dynamic> _shopJson({
  int energy = 120,
  int shieldOwned = 0,
  int radarOwned = 1,
}) {
  final json = snapshotJson();
  (json['team'] as Map)['energy'] = energy;
  json['shop'] = {
    'items': [
      {'code': 'shield', 'name': 'Shield', 'cost': 60, 'purchase_limit': 1},
      {'code': 'radar', 'name': 'Radar', 'cost': 40, 'purchase_limit': null},
      {'code': 'hint', 'name': 'Hint', 'cost': null, 'purchase_limit': null},
    ],
    'owned': [
      if (shieldOwned > 0) {'code': 'shield', 'qty': shieldOwned},
      if (radarOwned > 0) {'code': 'radar', 'qty': radarOwned},
    ],
  };
  return json;
}

Future<void> _pump(
  WidgetTester tester,
  _FakeSnapshots snapshots,
  _FakeShop shop,
) async {
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<SnapshotRepository>.value(value: snapshots),
        RepositoryProvider<ShopRepository>.value(value: shop),
      ],
      child: MaterialApp(theme: buildAppTheme(), home: const ShopScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the energy balance and each item', (tester) async {
    final snapshots = _FakeSnapshots(_shopJson());
    await _pump(tester, snapshots, _FakeShop());

    expect(find.text('Energy balance'), findsOneWidget);
    expect(find.text('120 energy'), findsOneWidget);
    expect(find.text('Shield'), findsOneWidget);
    expect(find.text('60 energy'), findsOneWidget);
    expect(
      find.text('Immune to imposter zone blocks while active.'),
      findsOneWidget,
    );
    expect(
      find.text(
        "Reveals every team's position for 30 seconds. Unlimited uses.",
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('shop-item-shield')),
        matching: find.text('Owned 0'),
      ),
      findsOneWidget,
    );
    expect(find.text('Limit 1'), findsOneWidget);
    expect(find.text('Radar'), findsOneWidget);
    expect(find.text('40 energy'), findsOneWidget);
    expect(find.text('Owned 1'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('shop-item-radar')),
        matching: find.text('Unlimited uses'),
      ),
      findsOneWidget,
    );

    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();

    expect(find.text('Hint'), findsOneWidget);
    expect(find.text('Not priced'), findsOneWidget);
    expect(
      find.text(
        'Energy comes from tasks and lootboxes. Purchases are final.',
        skipOffstage: false,
      ),
      findsOneWidget,
    );

    final hintBuy = tester.widget<FilledButton>(
      find.byKey(const ValueKey('shop-buy-hint')),
    );
    expect(hintBuy.onPressed, isNull);
  });

  testWidgets('confirming a purchase spends energy and refreshes', (
    tester,
  ) async {
    final snapshots = _FakeSnapshots(_shopJson());
    final shop = _FakeShop(
      onPurchase: (code) {
        final team = snapshots.json['team'] as Map;
        team['energy'] = 60;
        (snapshots.json['shop'] as Map)['owned'] = [
          {'code': 'shield', 'qty': 1},
        ];
      },
    );
    await _pump(tester, snapshots, shop);

    await tester.tap(find.byKey(const ValueKey('shop-buy-shield')));
    await tester.pumpAndSettle();

    expect(find.text('Buy Shield?'), findsOneWidget);
    expect(find.text('Buy for 60 energy'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('shop-confirm-buy')));
    await tester.pumpAndSettle();

    expect(shop.purchases, ['shield']);
    expect(shop.purchaseKeys, hasLength(1));
    expect(shop.purchaseKeys.single, isNotNull);
    expect(shop.purchaseKeys.single!.length, 26);
    expect(snapshots.fetches, 2);
    expect(find.textContaining('Shield bought'), findsOneWidget);
    expect(find.text('60 energy'), findsWidgets);
    expect(find.text('Limit reached'), findsOneWidget);
    final shieldBuy = tester.widget<FilledButton>(
      find.byKey(const ValueKey('shop-buy-shield')),
    );
    expect(shieldBuy.onPressed, isNull);
  });

  testWidgets('cannot confirm when energy is short', (tester) async {
    final snapshots = _FakeSnapshots(_shopJson(energy: 20));
    final shop = _FakeShop();
    await _pump(tester, snapshots, shop);

    expect(find.text('Need 40 more'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('shop-buy-shield')));
    await tester.pumpAndSettle();

    expect(find.text('You need 40 more energy.'), findsOneWidget);
    final confirm = tester.widget<FilledButton>(
      find.byKey(const ValueKey('shop-confirm-buy')),
    );
    expect(confirm.onPressed, isNull);
    expect(shop.purchases, isEmpty);
  });

  testWidgets('a limit-reached item cannot be bought', (tester) async {
    final snapshots = _FakeSnapshots(_shopJson(shieldOwned: 1, radarOwned: 0));
    final shop = _FakeShop();
    await _pump(tester, snapshots, shop);

    expect(find.text('Limit reached'), findsOneWidget);
    final shieldBuy = tester.widget<FilledButton>(
      find.byKey(const ValueKey('shop-buy-shield')),
    );
    expect(shieldBuy.onPressed, isNull);
    expect(shop.purchases, isEmpty);
  });

  testWidgets('a failed purchase retries with the same key', (tester) async {
    final snapshots = _FakeSnapshots(_shopJson());
    final shop = _FakeShop(failure: 'The connection dropped.');
    await _pump(tester, snapshots, shop);

    await tester.tap(find.byKey(const ValueKey('shop-buy-shield')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-confirm-buy')));
    await tester.pumpAndSettle();

    expect(shop.purchases, isEmpty);
    expect(find.text('The connection dropped.'), findsOneWidget);
    expect(find.text('Buy Shield?'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(shop.purchaseKeys, hasLength(1));
    final firstKey = shop.purchaseKeys.single;
    expect(firstKey, isNotNull);

    await tester.tap(find.byKey(const ValueKey('shop-confirm-buy')));
    await tester.pumpAndSettle();

    expect(shop.purchases, ['shield']);
    expect(shop.purchaseKeys, hasLength(2));
    expect(shop.purchaseKeys.last, firstKey);
    expect(find.textContaining('Shield bought'), findsOneWidget);
  });

  testWidgets('cancelling a failed purchase starts a new key next time', (
    tester,
  ) async {
    final snapshots = _FakeSnapshots(_shopJson());
    final shop = _FakeShop(failure: 'The connection dropped.');
    await _pump(tester, snapshots, shop);

    await tester.tap(find.byKey(const ValueKey('shop-buy-shield')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-confirm-buy')));
    await tester.pumpAndSettle();
    final firstKey = shop.purchaseKeys.single;

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-buy-shield')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-confirm-buy')));
    await tester.pumpAndSettle();

    expect(shop.purchases, ['shield']);
    expect(shop.purchaseKeys, hasLength(2));
    expect(shop.purchaseKeys.last, isNot(firstKey));
  });

  testWidgets('a barrier tap cannot dismiss the sheet while buying', (
    tester,
  ) async {
    final snapshots = _FakeSnapshots(_shopJson());
    final gate = Completer<void>();
    final shop = _FakeShop()..purchaseGate = gate;
    await _pump(tester, snapshots, shop);

    await tester.tap(find.byKey(const ValueKey('shop-buy-shield')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-confirm-buy')));
    await tester.pump();

    expect(find.text('Buy Shield?'), findsOneWidget);
    final cancel = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Cancel'),
    );
    expect(cancel.onPressed, isNull);

    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Buy Shield?'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.text('Buy Shield?'), findsNothing);
    expect(find.textContaining('Shield bought'), findsOneWidget);
  });

  testWidgets('the shop and its confirmation fit a phone screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pump(tester, _FakeSnapshots(_shopJson()), _FakeShop());

    expect(find.text('Shield'), findsOneWidget);
    expect(find.text('Limit 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('shop-buy-shield')));
    await tester.pumpAndSettle();

    expect(find.text('Buy Shield?'), findsOneWidget);
    expect(find.text('Buy for 60 energy'), findsOneWidget);
  });

  testWidgets('an owned shield can be used', (tester) async {
    final shop = _FakeShop();
    await _pump(
      tester,
      _FakeSnapshots(_shopJson(shieldOwned: 1, radarOwned: 0)),
      shop,
    );

    await tester.tap(find.byKey(const ValueKey('shop-use-shield')));
    await tester.pumpAndSettle();

    expect(shop.uses, ['shield']);
    expect(find.textContaining('Shield active until'), findsOneWidget);
  });

  testWidgets('using radar opens the map with the captured teams', (
    tester,
  ) async {
    Object? extra;
    final router = GoRouter(
      initialLocation: '/shop',
      routes: [
        GoRoute(path: '/shop', builder: (context, state) => const ShopScreen()),
        GoRoute(
          path: '/map',
          builder: (context, state) {
            extra = state.extra;
            return const Scaffold(body: Text('map screen'));
          },
        ),
      ],
    );
    final snapshots = _FakeSnapshots(_shopJson());

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<SnapshotRepository>.value(value: snapshots),
          RepositoryProvider<ShopRepository>.value(value: _FakeShop()),
        ],
        child: MaterialApp.router(theme: buildAppTheme(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('shop-use-radar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-use-radar')));
    await tester.pumpAndSettle();

    expect(find.text('map screen'), findsOneWidget);
    expect(extra, isA<RadarOverlay>());
    final overlay = extra as RadarOverlay;
    expect(overlay.teams, hasLength(1));
    expect(overlay.teams.single.name, 'Blue Falcons');
    expect(overlay.teams.single.lat, closeTo(12.9716, 0.000001));
  });

  testWidgets('paints the cached shop while the refresh is still running', (
    tester,
  ) async {
    final cached = GameSnapshot.fromJson(_shopJson(energy: 55));
    final snapshots = _FakeSnapshots(_shopJson(energy: 120), cached: cached);
    snapshots.gate = Completer<GameSnapshot>();

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<SnapshotRepository>.value(value: snapshots),
          RepositoryProvider<ShopRepository>.value(value: _FakeShop()),
        ],
        child: MaterialApp(theme: buildAppTheme(), home: const ShopScreen()),
      ),
    );
    await tester.pump();

    expect(find.text('55 energy'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    snapshots.gate!.complete(GameSnapshot.fromJson(_shopJson(energy: 120)));
    await tester.pumpAndSettle();

    expect(find.text('120 energy'), findsOneWidget);
    expect(snapshots.fetches, 1);
  });
}
