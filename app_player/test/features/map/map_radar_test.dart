import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/clock/server_clock.dart';
import 'package:player/core/position/arrival_events.dart';
import 'package:player/core/position/location_service.dart';
import 'package:player/core/realtime/snapshot_events.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/domain/position_fix.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/features/map/map_screen.dart';
import 'package:player/features/radar/radar_overlay.dart';
import 'package:player/features/shop/shop_repository.dart';

import '../../support/fake_map_surface.dart';
import '../../support/fixtures.dart';

class _Snapshots implements SnapshotRepository {
  _Snapshots(this.snapshot);

  final GameSnapshot snapshot;

  @override
  Future<GameSnapshot> fetch() async => snapshot;
}

class _Location implements LocationService {
  @override
  PositionFix? latest;

  @override
  Stream<PositionFix> get fixes => const Stream.empty();

  @override
  void start() {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

class _Events implements SnapshotEvents {
  @override
  Stream<void> watch({required String eventId, required String teamId}) {
    return const Stream.empty();
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}
}

class _RadarShop implements ShopRepository {
  _RadarShop({this.failUseCode});

  final String? failUseCode;
  final purchaseKeys = <String?>[];
  final useKeys = <String?>[];

  @override
  Future<PurchaseResult> purchase(
    String itemCode, {
    String? idempotencyKey,
  }) async {
    purchaseKeys.add(idempotencyKey);
    return PurchaseResult(itemCode: itemCode, qty: 1, energy: 90);
  }

  @override
  Future<ItemUseResult> useItem(
    String itemCode, {
    String? idempotencyKey,
  }) async {
    useKeys.add(idempotencyKey);
    final fail = failUseCode;
    if (fail != null) {
      throw ShopFailure(shopFailureMessage(fail), code: fail);
    }
    return ItemUseResult(
      itemCode: itemCode,
      effect: 'radar',
      expiresAt: DateTime.utc(2026, 12, 3, 10, 0, 30),
      teams: const [
        RadarTeamView(
          teamId: 'team-2',
          name: 'Blue Falcons',
          color: '#3FA9F5',
          lat: 12.9716,
          lng: 77.5946,
        ),
      ],
    );
  }

  @override
  Future<HintResult> useHint(String taskId, {String? idempotencyKey}) {
    throw UnimplementedError();
  }
}

GameSnapshot _snapshot({int energy = 120, int radarOwned = 0}) {
  final json = snapshotJson();
  (json['team'] as Map)['energy'] = energy;
  json['shop'] = {
    'items': [
      {'code': 'radar', 'name': 'Radar', 'cost': 30, 'purchase_limit': null},
    ],
    'owned': radarOwned > 0
        ? [
            {'code': 'radar', 'qty': radarOwned},
          ]
        : <dynamic>[],
  };
  return GameSnapshot.fromJson(json);
}

Widget _app({
  required GameSnapshot snapshot,
  required ShopRepository shop,
  RadarOverlay? radar,
  DateTime Function()? now,
  Duration? radarTickInterval,
}) {
  return MultiRepositoryProvider(
    providers: [
      RepositoryProvider<SnapshotRepository>.value(value: _Snapshots(snapshot)),
      RepositoryProvider<LocationService>.value(value: _Location()),
      RepositoryProvider<SnapshotEvents>.value(value: _Events()),
      RepositoryProvider<ArrivalEvents>(create: (_) => ArrivalEvents()),
      RepositoryProvider<ServerClock>.value(
        value: ServerClock(
          deviceNow: now ?? () => DateTime.utc(2026, 12, 3, 10),
        ),
      ),
      RepositoryProvider<ShopRepository>.value(value: shop),
    ],
    child: MaterialApp(
      home: MapScreen(
        radar: radar,
        radarTickInterval: radarTickInterval,
        surfaceBuilder: fakeMapSurfaceBuilder,
      ),
    ),
  );
}

void main() {
  testWidgets('the radar button opens its confirmation sheet', (tester) async {
    await tester.pumpWidget(_app(snapshot: _snapshot(), shop: _RadarShop()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('map-radar')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('radar-sheet')), findsOneWidget);
    expect(
      find.text("Reveal every team's position for 30 seconds. Unlimited uses."),
      findsOneWidget,
    );
  });

  testWidgets('buying and using a radar starts the overlay with one key', (
    tester,
  ) async {
    final shop = _RadarShop();
    await tester.pumpWidget(_app(snapshot: _snapshot(), shop: shop));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('map-radar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('radar-confirm')));
    await tester.pumpAndSettle();

    expect(shop.purchaseKeys, hasLength(1));
    expect(shop.useKeys, hasLength(1));
    expect(shop.purchaseKeys.single, shop.useKeys.single);
    expect(find.text('Radar: 1 teams'), findsOneWidget);
    expect(find.byKey(const ValueKey('radar-sheet')), findsNothing);
  });

  testWidgets('a radar error shows the shop failure snackbar', (tester) async {
    final shop = _RadarShop(failUseCode: 'radar_active');
    await tester.pumpWidget(_app(snapshot: _snapshot(), shop: shop));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('map-radar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('radar-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('A radar is already active.'), findsWidgets);
    expect(find.byKey(const ValueKey('radar-sheet')), findsOneWidget);
  });

  testWidgets('the radar button is disabled while a radar is active', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        snapshot: _snapshot(),
        shop: _RadarShop(),
        radar: RadarOverlay(
          teams: const [],
          expiresAt: DateTime.utc(2026, 12, 3, 10, 0, 30),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final button = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('map-radar')),
    );
    expect(button.onPressed, isNull);
    expect(find.text('Radar · 30s'), findsOneWidget);
  });

  testWidgets('the radar countdown ticks while a radar is active', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 3, 10);
    await tester.pumpWidget(
      _app(
        snapshot: _snapshot(),
        shop: _RadarShop(),
        radar: RadarOverlay(
          teams: const [],
          expiresAt: now.add(const Duration(seconds: 30)),
        ),
        now: () => now,
        radarTickInterval: const Duration(seconds: 1),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }

    expect(find.text('Radar · 30s'), findsOneWidget);

    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Radar · 29s'), findsOneWidget);
  });
}
