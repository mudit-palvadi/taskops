import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'core/cache/snapshot_cache.dart';
import 'core/clock/clock_repository.dart';
import 'core/clock/server_clock.dart';
import 'core/position/arrival_events.dart';
import 'core/position/geolocator_position_source.dart';
import 'core/position/location_permissions.dart';
import 'core/position/location_service.dart';
import 'core/position/position_repository.dart';
import 'core/position/position_source.dart';
import 'core/realtime/snapshot_events.dart';
import 'core/supabase_bootstrap.dart';
import 'features/auth/auth_cubit.dart';
import 'features/auth/auth_gate.dart';
import 'features/auth/auth_repository.dart';
import 'features/gate/gate_models.dart';
import 'features/gate/gate_repository.dart';
import 'features/gate/gate_screen.dart';
import 'features/home/caching_snapshot_repository.dart';
import 'features/home/snapshot_repository.dart';
import 'features/leaderboard/leaderboard_screen.dart';
import 'features/lootbox/lootbox_repository.dart';
import 'features/map/map_screen.dart';
import 'features/meltdown/meltdown_repository.dart';
import 'features/riddle/riddle_repository.dart';
import 'features/riddle/riddle_screen.dart';
import 'features/radar/radar_overlay.dart';
import 'features/sabotage/sabotage_repository.dart';
import 'features/sabotage/sabotage_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/shop/shop_repository.dart';
import 'features/shop/shop_screen.dart';
import 'ui/theme.dart';
import 'ui/tokens.dart';
import 'ui/widgets/starfield_background.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await bootstrapSupabase();
  runApp(const TaskOpsPlayerApp());
}

class TaskOpsPlayerApp extends StatefulWidget {
  const TaskOpsPlayerApp({
    super.key,
    this.authRepository,
    this.snapshotRepository,
    this.positionSource,
    this.positionRepository,
    this.serverClock,
    this.clockRepository,
    this.snapshotEvents,
    this.riddleRepository,
    this.shopRepository,
    this.gateRepository,
    this.sabotageRepository,
    this.lootboxRepository,
    this.meltdownRepository,
    this.locationPermissions,
    this.snapshotCache,
  });

  /// Injected by tests. Production uses the Supabase implementations.
  final AuthRepository? authRepository;
  final SnapshotRepository? snapshotRepository;
  final PositionSource? positionSource;
  final PositionRepository? positionRepository;
  final ServerClock? serverClock;
  final ClockRepository? clockRepository;
  final SnapshotEvents? snapshotEvents;
  final RiddleRepository? riddleRepository;
  final ShopRepository? shopRepository;
  final GateRepository? gateRepository;
  final SabotageRepository? sabotageRepository;
  final LootboxRepository? lootboxRepository;
  final MeltdownRepository? meltdownRepository;
  final LocationPermissions? locationPermissions;
  final SnapshotCache? snapshotCache;

  @override
  State<TaskOpsPlayerApp> createState() => _TaskOpsPlayerAppState();
}

class _TaskOpsPlayerAppState extends State<TaskOpsPlayerApp> {
  // One router per app instance, so tests and a restart start at the root.
  late final PositionSource _positionSource =
      widget.positionSource ?? GeolocatorPositionSource();
  late final LocationService _locationService = SharedLocationService(
    _positionSource,
  );

  late final GoRouter _router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (context, state) => const AuthGate()),
      GoRoute(
        path: '/map',
        builder: (context, state) {
          final extra = state.extra;
          return MapScreen(
            mode: state.uri.queryParameters['mode'],
            locked: state.uri.queryParameters['locked'] == '1',
            radar: extra is RadarOverlay ? extra : null,
          );
        },
      ),
      GoRoute(
        path: '/leaderboard',
        builder: (context, state) => const LeaderboardScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(path: '/shop', builder: (context, state) => const ShopScreen()),
      GoRoute(
        path: '/gate',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is GateArgs) return GateScreen(args: extra);
          return const Scaffold(body: Center(child: Text('Gate unavailable.')));
        },
      ),
      GoRoute(
        path: '/sabotage',
        builder: (context, state) => const SabotageScreen(),
      ),
      GoRoute(
        path: '/riddle/:taskId',
        builder: (context, state) {
          final extra = state.extra;
          final args = extra is RiddleRouteArgs ? extra : null;
          return RiddleScreen(
            taskId: state.pathParameters['taskId']!,
            riddleMd: args?.riddleMd ?? 'Riddle',
            arrived: args?.arrived ?? false,
            lat: args?.lat,
            lng: args?.lng,
            eventId: args?.eventId,
            teamId: args?.teamId,
            phase: args?.phase,
          );
        },
      ),
    ],
  );

  @override
  void dispose() {
    unawaited(_locationService.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasInjectedRepository =
        widget.authRepository != null ||
        widget.snapshotRepository != null ||
        widget.positionSource != null ||
        widget.positionRepository != null ||
        widget.clockRepository != null ||
        widget.snapshotEvents != null ||
        widget.riddleRepository != null ||
        widget.shopRepository != null ||
        widget.gateRepository != null ||
        widget.sabotageRepository != null ||
        widget.lootboxRepository != null ||
        widget.meltdownRepository != null ||
        widget.locationPermissions != null;

    if (!hasInjectedRepository && !isSupabaseConfigured) {
      return const MissingConfigApp();
    }

    final auth = widget.authRepository ?? SupabaseAuthRepository();
    final cache = widget.snapshotCache ?? PreferencesSnapshotCache();
    final snapshot =
        widget.snapshotRepository ??
        CachingSnapshotRepository(
          SupabaseSnapshotRepository(),
          cache,
          scope: () => supabaseClient.auth.currentUser?.id ?? 'signed-out',
        );
    final positions = widget.positionRepository ?? SupabasePositionRepository();
    final clock = widget.serverClock ?? ServerClock();
    final clockRepo = widget.clockRepository ?? SupabaseClockRepository();
    final events = widget.snapshotEvents ?? SupabaseSnapshotEvents();
    final riddles = widget.riddleRepository ?? SupabaseRiddleRepository();
    final shop = widget.shopRepository ?? SupabaseShopRepository();
    final gates = widget.gateRepository ?? SupabaseGateRepository();
    final sabotage = widget.sabotageRepository ?? SupabaseSabotageRepository();
    final lootboxes = widget.lootboxRepository ?? SupabaseLootboxRepository();
    final meltdowns = widget.meltdownRepository ?? SupabaseMeltdownRepository();
    final permissions = widget.locationPermissions ?? GeolocatorPermissions();

    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>.value(value: auth),
        RepositoryProvider<SnapshotRepository>.value(value: snapshot),
        RepositoryProvider<SnapshotCache>.value(value: cache),
        RepositoryProvider<LocationService>.value(value: _locationService),
        RepositoryProvider<PositionRepository>.value(value: positions),
        RepositoryProvider<ArrivalEvents>(create: (_) => ArrivalEvents()),
        RepositoryProvider<ServerClock>.value(value: clock),
        RepositoryProvider<ClockRepository>.value(value: clockRepo),
        RepositoryProvider<SnapshotEvents>.value(value: events),
        RepositoryProvider<RiddleRepository>.value(value: riddles),
        RepositoryProvider<ShopRepository>.value(value: shop),
        RepositoryProvider<GateRepository>.value(value: gates),
        RepositoryProvider<SabotageRepository>.value(value: sabotage),
        RepositoryProvider<LootboxRepository>.value(value: lootboxes),
        RepositoryProvider<MeltdownRepository>.value(value: meltdowns),
        RepositoryProvider<LocationPermissions>.value(value: permissions),
      ],
      child: BlocProvider(
        create: (_) => AuthCubit(auth),
        child: MaterialApp.router(
          title: 'Task Ops 5',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          routerConfig: _router,
          builder: (context, child) =>
              StarfieldBackground(child: child ?? const SizedBox.shrink()),
        ),
      ),
    );
  }
}

class MissingConfigApp extends StatelessWidget {
  const MissingConfigApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Task Ops 5',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const Scaffold(
        backgroundColor: OpsColors.space,
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Supabase is not configured.\n\n'
              'Build with --dart-define=SUPABASE_URL=... and '
              '--dart-define=SUPABASE_PUBLISHABLE_KEY=...',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
