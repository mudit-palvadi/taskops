import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:player/core/clock/server_clock.dart';
import 'package:player/core/position/arrival_events.dart';
import 'package:player/core/position/location_service.dart';
import 'package:player/core/realtime/snapshot_events.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/domain/position_fix.dart';
import 'package:player/features/home/snapshot_repository.dart';
import 'package:player/features/lootbox/lootbox_repository.dart';
import 'package:player/features/map/map_render_model.dart';
import 'package:player/features/map/map_screen.dart';
import 'package:player/features/map/map_surface.dart';
import 'package:player/features/meltdown/meltdown_repository.dart';
import 'package:player/features/radar/radar_overlay.dart';
import 'package:player/ui/widgets/console_nav_bar.dart';

import '../../support/fake_map_surface.dart';
import '../../support/fixtures.dart';

class _Snapshots implements SnapshotRepository, SnapshotCacheSource {
  _Snapshots(this._fetch, {this.cached});

  final Future<GameSnapshot> Function(int call) _fetch;
  final GameSnapshot? cached;
  int calls = 0;

  @override
  GameSnapshot? get latest => cached;

  @override
  Future<GameSnapshot?> readCached() async => cached;

  @override
  Future<void> clearCached() async {}

  @override
  Future<GameSnapshot> fetch() => _fetch(calls++);
}

class _Location implements LocationService {
  final _controller = StreamController<PositionFix>.broadcast();
  @override
  PositionFix? latest;

  @override
  Stream<PositionFix> get fixes => _controller.stream;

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

class _Lootboxes implements LootboxRepository {
  final opens = <String>[];
  final keys = <String?>[];

  @override
  Future<LootboxOpenResult> open(
    String lootboxId, {
    String? idempotencyKey,
  }) async {
    opens.add(lootboxId);
    keys.add(idempotencyKey);
    return LootboxOpenResult(
      lootboxId: lootboxId,
      rewardKind: 'energy',
      rewardAmount: 25,
      energy: 145,
      points: 430,
      isImposter: false,
      claimedAt: DateTime.utc(2026, 12, 3, 10),
    );
  }
}

class _Meltdowns implements MeltdownRepository {
  final codes = <String>[];

  @override
  Future<MeltdownFixResult> confirmFix(String siteCode) async {
    codes.add(siteCode);
    return const MeltdownFixResult(
      siteId: 's-red',
      state: 'green',
      meltdownState: 'resolved',
    );
  }
}

Map<String, dynamic> _polygon(double lng, double lat) {
  return {
    'type': 'Polygon',
    'coordinates': [
      [
        [lng, lat],
        [lng + 0.001, lat],
        [lng + 0.001, lat + 0.001],
        [lng, lat + 0.001],
        [lng, lat],
      ],
    ],
  };
}

GameSnapshot _mapSnapshot({
  bool stale = false,
  bool withLootbox = false,
  bool meltdown = false,
}) {
  final json = snapshotJson();
  json['zones'] = [
    {
      'id': 'z1',
      'q': 0,
      'r': 0,
      'label': 'A1',
      'state': 'normal',
      'has_unread_riddle': true,
      'geom': _polygon(77.59, 12.97),
    },
    {
      'id': 'z2',
      'q': 1,
      'r': 0,
      'label': 'A2',
      'state': 'normal',
      'has_unread_riddle': false,
      'geom': _polygon(77.591, 12.97),
    },
    {
      'id': 'z3',
      'q': 2,
      'r': 0,
      'label': 'A3',
      'state': 'normal',
      'has_unread_riddle': false,
      'geom': _polygon(77.592, 12.97),
    },
  ];
  for (final zone in json['zones'] as List) {
    (zone as Map)['explored'] = true;
  }
  json['tasks'] = [
    {
      'id': 't1',
      'zone_id': 'z1',
      'state': 'arrived',
      'riddle_md': 'Find the red door.',
      'base_points': 100,
      'lat': 12.9716,
      'lng': 77.5946,
      'gate_required': false,
      'gate_passed': false,
    },
  ];
  json['lootboxes'] = withLootbox ? [lootboxJson()] : <dynamic>[];
  if (meltdown) {
    json['meltdown'] = {
      'id': 'm1',
      'state': 'active',
      'expires_at': '2026-12-03T10:08:00Z',
      'penalty_pct': 15,
      'sites': [
        {
          'id': 's-red',
          'label': 'North',
          'state': 'red',
          'lat': 12.8429,
          'lng': 80.1531,
        },
        {
          'id': 's-green',
          'label': 'South',
          'state': 'green',
          'lat': 12.8438,
          'lng': 80.1548,
        },
      ],
    };
  }
  final snapshot = GameSnapshot.fromJson(json);
  return stale ? snapshot.copyWith(stale: true) : snapshot;
}

Widget _app({
  required SnapshotRepository snapshots,
  required MapScreen screen,
  LootboxRepository? lootboxes,
}) {
  return MultiRepositoryProvider(
    providers: [
      RepositoryProvider<SnapshotRepository>.value(value: snapshots),
      RepositoryProvider<LocationService>.value(value: _Location()),
      RepositoryProvider<SnapshotEvents>.value(value: _Events()),
      RepositoryProvider<LootboxRepository>.value(
        value: lootboxes ?? _Lootboxes(),
      ),
      RepositoryProvider<ArrivalEvents>(create: (_) => ArrivalEvents()),
      RepositoryProvider<ServerClock>.value(
        value: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 3, 10)),
      ),
    ],
    child: MaterialApp(home: screen),
  );
}

void main() {
  testWidgets('shows the missing-token placeholder without providers', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MapScreen()));

    expect(find.text('Map placeholder'), findsOneWidget);
    expect(
      find.text('Set MAPBOX_ACCESS_TOKEN to show the live map.'),
      findsOneWidget,
    );
  });

  testWidgets('loads the snapshot into the injected surface', (tester) async {
    final snapshots = _Snapshots((_) async => _mapSnapshot());
    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: const MapScreen(surfaceBuilder: fakeMapSurfaceBuilder),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('fake_map_surface')), findsOneWidget);
    expect(find.text('Fake map'), findsOneWidget);
  });

  testWidgets('shows the console nav for a normal map', (tester) async {
    final snapshots = _Snapshots((_) async => _mapSnapshot());
    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: const MapScreen(surfaceBuilder: fakeMapSurfaceBuilder),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ConsoleNavBar), findsOneWidget);
  });

  testWidgets('a map opened from a locked riddle hides the console nav', (
    tester,
  ) async {
    final snapshots = _Snapshots((_) async => _mapSnapshot());
    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: const MapScreen(
          locked: true,
          surfaceBuilder: fakeMapSurfaceBuilder,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('fake_map_surface')), findsOneWidget);
    expect(find.byType(ConsoleNavBar), findsNothing);
  });

  testWidgets('paints the cached map while the refresh is still running', (
    tester,
  ) async {
    final gate = Completer<GameSnapshot>();
    final snapshots = _Snapshots((_) => gate.future, cached: _mapSnapshot());
    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: const MapScreen(surfaceBuilder: fakeMapSurfaceBuilder),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('fake_map_surface')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    gate.complete(_mapSnapshot());
    await tester.pumpAndSettle();

    expect(snapshots.calls, 1);
  });

  testWidgets('shows an error and retries', (tester) async {
    final snapshots = _Snapshots((call) async {
      if (call == 0) throw const SnapshotFailure('Map unavailable.');
      return _mapSnapshot();
    });
    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: const MapScreen(surfaceBuilder: fakeMapSurfaceBuilder),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Map unavailable.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('fake_map_surface')), findsOneWidget);
  });

  testWidgets('shows the offline banner from a stale snapshot', (tester) async {
    final snapshots = _Snapshots((_) async => _mapSnapshot(stale: true));
    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: const MapScreen(surfaceBuilder: fakeMapSurfaceBuilder),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Offline — showing the last known map.'), findsOneWidget);
  });

  testWidgets('tapping a zone does nothing in normal mode', (tester) async {
    final snapshots = _Snapshots((_) async => _mapSnapshot());
    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: const MapScreen(surfaceBuilder: fakeMapSurfaceBuilder),
      ),
    );
    await tester.pumpAndSettle();

    final surface = tester.widget<FakeMapSurface>(find.byType(FakeMapSurface));
    surface.onZoneTap('z1');
    await tester.pumpAndSettle();

    expect(find.text('Zone A1'), findsNothing);
    expect(find.text('Find the red door.'), findsNothing);
  });

  testWidgets('a basemap error is a non-blocking banner', (tester) async {
    final snapshots = _Snapshots((_) async => _mapSnapshot());
    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: const MapScreen(surfaceBuilder: fakeMapSurfaceBuilder),
      ),
    );
    await tester.pumpAndSettle();

    final surface = tester.widget<FakeMapSurface>(find.byType(FakeMapSurface));
    surface.onError(Exception('tiles unavailable'));
    await tester.pumpAndSettle();

    expect(find.text('Some map layers could not be loaded.'), findsOneWidget);
    expect(find.byKey(const Key('fake_map_surface')), findsOneWidget);
  });

  testWidgets('shows a banner when an available lootbox is in range', (
    tester,
  ) async {
    final snapshots = _Snapshots((_) async => _mapSnapshot(withLootbox: true));
    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: const MapScreen(surfaceBuilder: fakeMapSurfaceBuilder),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Lootbox in range — tap the gold marker.'),
      findsOneWidget,
    );
  });

  testWidgets('tapping a lootbox opens its sheet and refreshes on close', (
    tester,
  ) async {
    final snapshots = _Snapshots((_) async => _mapSnapshot(withLootbox: true));
    final lootboxes = _Lootboxes();
    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: const MapScreen(surfaceBuilder: fakeMapSurfaceBuilder),
        lootboxes: lootboxes,
      ),
    );
    await tester.pumpAndSettle();

    final surface = tester.widget<FakeMapSurface>(find.byType(FakeMapSurface));
    surface.onLootboxTap('l1');
    await tester.pumpAndSettle();

    expect(find.text('Lootbox'), findsOneWidget);
    expect(find.text('Common tier'), findsOneWidget);
    expect(find.byKey(const ValueKey('lootbox-open')), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(lootboxes.opens, isEmpty);
    expect(snapshots.calls, 2);
  });

  testWidgets('zone picker enforces the maximum and returns sorted ids', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final snapshots = _Snapshots((_) async => _mapSnapshot());
    List<String>? result;
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await context.push<List<String>>(
                    '/map?mode=zone_pick&max=2',
                  );
                },
                child: const Text('open map'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/map',
          builder: (context, state) => MapScreen(
            mode: state.uri.queryParameters['mode'],
            surfaceBuilder: fakeMapSurfaceBuilder,
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<SnapshotRepository>.value(value: snapshots),
          RepositoryProvider<LocationService>.value(value: _Location()),
          RepositoryProvider<SnapshotEvents>.value(value: _Events()),
          RepositoryProvider<ArrivalEvents>(create: (_) => ArrivalEvents()),
          RepositoryProvider<ServerClock>.value(
            value: ServerClock(deviceNow: () => DateTime.utc(2026, 12, 3, 10)),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    await tester.tap(find.text('open map'));
    await tester.pumpAndSettle();
    expect(find.text('0/2 zones selected'), findsOneWidget);

    final surface = tester.widget<FakeMapSurface>(find.byType(FakeMapSurface));
    surface.onZoneTap('z2');
    await tester.pump();
    surface.onZoneTap('z1');
    await tester.pump();
    surface.onZoneTap('z3');
    await tester.pump();
    expect(find.text('2/2 zones selected'), findsOneWidget);

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(result, ['z1', 'z2']);
  });

  testWidgets('shows the radar banner and passes radar points to the map', (
    tester,
  ) async {
    final snapshots = _Snapshots((_) async => _mapSnapshot());
    MapRenderModel? captured;
    Widget builder({
      required MapRenderModel model,
      required MapRecenterController controller,
      required ValueChanged<String> onZoneTap,
      required ValueChanged<String> onLootboxTap,
      required ValueChanged<String> onMeltdownSiteTap,
      required ValueChanged<Object> onError,
      required VoidCallback onReady,
    }) {
      captured = model;
      return const SizedBox(key: Key('fake_map_surface'));
    }

    final overlay = RadarOverlay(
      teams: const [
        RadarTeamPosition(
          teamId: 'team-1',
          name: 'Blue Falcons',
          color: '#3FA9F5',
          lat: 12.9716,
          lng: 77.5946,
        ),
      ],
      expiresAt: DateTime.utc(2026, 12, 3, 10, 0, 30),
    );

    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: MapScreen(radar: overlay, surfaceBuilder: builder),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Radar: 1 teams'), findsOneWidget);
    expect(captured, isNotNull);
    final decoded = jsonDecode(captured!.radarGeoJson) as Map<String, dynamic>;
    final features = decoded['features'] as List;
    expect(features, hasLength(1));
    final properties = (features.first as Map)['properties'] as Map;
    expect(properties['team_id'], 'team-1');
  });

  testWidgets('a reactor meltdown opens a red map with both sites', (
    tester,
  ) async {
    final snapshots = _Snapshots((_) async => _mapSnapshot(meltdown: true));
    final meltdowns = _Meltdowns();
    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: MapScreen(
          surfaceBuilder: fakeMapSurfaceBuilder,
          meltdownRepository: meltdowns,
          meltdownTickInterval: null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reactor meltdown'), findsOneWidget);
    expect(find.text('REACTOR MELTDOWN'), findsOneWidget);
    expect(find.text('1/2 sites fixed · 8:00 left'), findsOneWidget);

    final surface = tester.widget<FakeMapSurface>(find.byType(FakeMapSurface));
    expect(surface.model.meltdownMode, isTrue);
    expect(
      (jsonDecode(surface.model.meltdownGeoJson) as Map)['features'],
      hasLength(3),
    );

    surface.onMeltdownSiteTap('s-red');
    await tester.pumpAndSettle();
    expect(find.text('Reactor site North'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('meltdown-site-code')),
      'TO5M|TEST',
    );
    await tester.tap(find.byKey(const ValueKey('meltdown-site-fix')));
    await tester.pumpAndSettle();

    expect(meltdowns.codes, ['TO5M|TEST']);
    expect(
      find.text('Meltdown resolved — both reactor sites are green.'),
      findsOneWidget,
    );
    expect(snapshots.calls, 2);
  });

  testWidgets('the reactor meltdown chrome fits a 360 phone', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final snapshots = _Snapshots((_) async => _mapSnapshot(meltdown: true));
    await tester.pumpWidget(
      _app(
        snapshots: snapshots,
        screen: MapScreen(
          surfaceBuilder: fakeMapSurfaceBuilder,
          meltdownTickInterval: null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('REACTOR MELTDOWN'), findsOneWidget);
    expect(find.text('1/2 sites fixed · 8:00 left'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('meltdown-site-pill-s-red')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('meltdown-site-pill-s-green')),
      findsOneWidget,
    );
  });
}
