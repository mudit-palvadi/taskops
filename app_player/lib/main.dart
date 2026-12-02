import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'core/clock/clock_repository.dart';
import 'core/clock/server_clock.dart';
import 'core/position/geolocator_position_source.dart';
import 'core/position/position_repository.dart';
import 'core/position/position_source.dart';
import 'core/realtime/snapshot_events.dart';
import 'core/supabase_bootstrap.dart';
import 'features/auth/auth_cubit.dart';
import 'features/auth/auth_gate.dart';
import 'features/auth/auth_repository.dart';
import 'features/home/snapshot_repository.dart';
import 'features/leaderboard/leaderboard_screen.dart';
import 'features/map/map_screen.dart';
import 'features/riddle/riddle_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await bootstrapSupabase();
  runApp(const TaskOpsPlayerApp());
}

class TaskOpsPlayerApp extends StatelessWidget {
  const TaskOpsPlayerApp({
    super.key,
    this.authRepository,
    this.snapshotRepository,
    this.positionSource,
    this.positionRepository,
    this.serverClock,
    this.clockRepository,
    this.snapshotEvents,
  });

  /// Injected by tests. Production uses the Supabase implementations.
  final AuthRepository? authRepository;
  final SnapshotRepository? snapshotRepository;
  final PositionSource? positionSource;
  final PositionRepository? positionRepository;
  final ServerClock? serverClock;
  final ClockRepository? clockRepository;
  final SnapshotEvents? snapshotEvents;

  static final GoRouter _router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (context, state) => const AuthGate()),
      GoRoute(
        path: '/map',
        builder: (context, state) =>
            MapScreen(mode: state.uri.queryParameters['mode']),
      ),
      GoRoute(
        path: '/leaderboard',
        builder: (context, state) => const LeaderboardScreen(),
      ),
      GoRoute(
        path: '/riddle/:taskId',
        builder: (context, state) {
          final extra = state.extra;
          return RiddleScreen(
            taskId: state.pathParameters['taskId']!,
            riddleMd: extra is RiddleRouteArgs ? extra.riddleMd : 'Riddle',
          );
        },
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final hasInjectedRepository =
        authRepository != null ||
        snapshotRepository != null ||
        positionSource != null ||
        positionRepository != null ||
        clockRepository != null ||
        snapshotEvents != null;

    if (!hasInjectedRepository && !isSupabaseConfigured) {
      return const MissingConfigApp();
    }

    final auth = authRepository ?? SupabaseAuthRepository();
    final snapshot = snapshotRepository ?? SupabaseSnapshotRepository();
    final source = positionSource ?? GeolocatorPositionSource();
    final positions = positionRepository ?? SupabasePositionRepository();
    final clock = serverClock ?? ServerClock();
    final clockRepo = clockRepository ?? SupabaseClockRepository();
    final events = snapshotEvents ?? SupabaseSnapshotEvents();

    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>.value(value: auth),
        RepositoryProvider<SnapshotRepository>.value(value: snapshot),
        RepositoryProvider<PositionSource>.value(value: source),
        RepositoryProvider<PositionRepository>.value(value: positions),
        RepositoryProvider<ServerClock>.value(value: clock),
        RepositoryProvider<ClockRepository>.value(value: clockRepo),
        RepositoryProvider<SnapshotEvents>.value(value: events),
      ],
      child: BlocProvider(
        create: (_) => AuthCubit(auth),
        child: MaterialApp.router(
          title: 'Task Ops 5',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          routerConfig: _router,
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
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Supabase is not configured.\n\n'
              'Build with --dart-define=SUPABASE_URL=... and '
              '--dart-define=SUPABASE_ANON_KEY=...',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
