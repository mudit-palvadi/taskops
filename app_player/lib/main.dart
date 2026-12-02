import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'core/supabase_bootstrap.dart';
import 'features/auth/auth_cubit.dart';
import 'features/auth/auth_gate.dart';
import 'features/auth/auth_repository.dart';
import 'features/home/snapshot_repository.dart';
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
  });

  /// Injected by tests. Production uses the Supabase implementations.
  final AuthRepository? authRepository;
  final SnapshotRepository? snapshotRepository;

  static final GoRouter _router = GoRouter(
    routes: [GoRoute(path: '/', builder: (context, state) => const AuthGate())],
  );

  @override
  Widget build(BuildContext context) {
    if (authRepository == null &&
        snapshotRepository == null &&
        !isSupabaseConfigured) {
      return const MissingConfigApp();
    }

    final auth = authRepository ?? SupabaseAuthRepository();
    final snapshot = snapshotRepository ?? SupabaseSnapshotRepository();

    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>.value(value: auth),
        RepositoryProvider<SnapshotRepository>.value(value: snapshot),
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
