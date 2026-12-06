import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'core/supabase_bootstrap.dart';
import 'domain/staff_identity.dart';
import 'features/auth/staff_auth_cubit.dart';
import 'features/auth/staff_auth_repository.dart';
import 'features/admin/admin_audit_repository.dart';
import 'features/admin/admin_audit_screen.dart';
import 'features/admin/admin_corrections_repository.dart';
import 'features/admin/admin_corrections_screen.dart';
import 'features/admin/admin_map_repository.dart';
import 'features/admin/admin_map_screen.dart';
import 'features/admin/admin_passcode_screen.dart';
import 'features/admin/admin_phase_screen.dart';
import 'features/admin/admin_sabotage_repository.dart';
import 'features/admin/admin_sabotage_screen.dart';
import 'features/admin/admin_staff_repository.dart';
import 'features/admin/admin_staff_screen.dart';
import 'features/admin/admin_teams_repository.dart';
import 'features/admin/admin_teams_screen.dart';
import 'features/auth/staff_login_screen.dart';
import 'features/claims/claim_screen.dart';
import 'features/home/admin_home_screen.dart';
import 'features/home/volunteer_home_screen.dart';
import 'ui/theme.dart';

/// Hosts both staff surfaces. The role comes from the active staff row loaded
/// after auth, so the volunteer and admin entrypoints share one gate.
class StaffApp extends StatefulWidget {
  const StaffApp({
    super.key,
    this.authRepository,
    this.adminTeamsRepository,
    this.adminStaffRepository,
    this.adminAuditRepository,
    this.adminCorrectionsRepository,
    this.adminMapRepository,
    this.adminSabotageRepository,
  });

  /// Injected by tests. Production uses the Supabase implementation.
  final StaffAuthRepository? authRepository;
  final AdminTeamsRepository? adminTeamsRepository;
  final AdminStaffRepository? adminStaffRepository;
  final AdminAuditRepository? adminAuditRepository;
  final AdminCorrectionsRepository? adminCorrectionsRepository;
  final AdminMapRepository? adminMapRepository;
  final AdminSabotageRepository? adminSabotageRepository;

  @override
  State<StaffApp> createState() => _StaffAppState();
}

class _StaffAppState extends State<StaffApp> {
  StaffAuthCubit? _auth;
  _AuthRefresh? _refresh;
  GoRouter? _router;

  @override
  void initState() {
    super.initState();
    if (widget.authRepository == null && !isSupabaseConfigured) return;

    final auth = StaffAuthCubit(
      widget.authRepository ?? SupabaseStaffAuthRepository(),
    );
    _auth = auth;
    _refresh = _AuthRefresh(auth);
    _router = GoRouter(
      initialLocation: '/',
      refreshListenable: _refresh,
      redirect: (context, state) =>
          _redirect(auth.state, state.matchedLocation),
      routes: [
        GoRoute(path: '/', builder: (context, state) => const _Splash()),
        GoRoute(path: '/splash', builder: (context, state) => const _Splash()),
        GoRoute(
          path: '/login',
          builder: (context, state) => const StaffLoginScreen(),
        ),
        GoRoute(
          path: '/admin',
          builder: (context, state) {
            final current = auth.state;
            if (current is! StaffSignedIn ||
                current.identity.role != StaffRole.admin) {
              return const _Splash();
            }
            return AdminHomeScreen(
              displayName: current.identity.displayName,
              onSignOut: () => auth.signOut(),
              onEventPhase: () => context.push('/admin/phase'),
              onClaimScan: () => context.push('/claim?mode=scan'),
              onPasscode: () => context.push('/admin/passcode'),
              onTeams: () => context.push('/admin/teams'),
              onStaff: () => context.push('/admin/staff'),
              onStations: () => context.push('/admin/stations'),
              onLiveMap: () => context.push('/admin/map'),
              onSabotage: () => context.push('/admin/sabotage'),
              onCorrections: () => context.push('/admin/corrections'),
              onAudit: () => context.push('/admin/audit'),
            );
          },
        ),
        GoRoute(
          path: '/volunteer',
          builder: (context, state) {
            final current = auth.state;
            if (current is! StaffSignedIn ||
                current.identity.role != StaffRole.volunteer) {
              return const _Splash();
            }
            return VolunteerHomeScreen(
              displayName: current.identity.displayName,
              stationName: current.identity.stationName,
              onSignOut: () => auth.signOut(),
              onScanClaim: () => context.push('/claim?mode=scan'),
              onTypeClaim: () => context.push('/claim?mode=code'),
            );
          },
        ),
        GoRoute(
          path: '/claim',
          builder: (context, state) {
            final current = auth.state;
            if (current is! StaffSignedIn) return const _Splash();
            final mode = state.uri.queryParameters['mode'] == 'code'
                ? ClaimEntryMode.code
                : ClaimEntryMode.scan;
            return ClaimScreen(initialMode: mode);
          },
        ),
        GoRoute(
          path: '/admin/phase',
          builder: (context, state) {
            final current = auth.state;
            if (current is! StaffSignedIn ||
                current.identity.role != StaffRole.admin) {
              return const _Splash();
            }
            return const AdminPhaseScreen();
          },
        ),
        GoRoute(
          path: '/admin/passcode',
          builder: (context, state) {
            final current = auth.state;
            if (current is! StaffSignedIn ||
                current.identity.role != StaffRole.admin) {
              return const _Splash();
            }
            return const AdminPasscodeScreen();
          },
        ),
        GoRoute(
          path: '/admin/teams',
          builder: (context, state) {
            final current = auth.state;
            if (current is! StaffSignedIn ||
                current.identity.role != StaffRole.admin) {
              return const _Splash();
            }
            return AdminTeamsScreen(repository: widget.adminTeamsRepository);
          },
        ),
        GoRoute(
          path: '/admin/staff',
          builder: (context, state) {
            final current = auth.state;
            if (current is! StaffSignedIn ||
                current.identity.role != StaffRole.admin) {
              return const _Splash();
            }
            return AdminStaffScreen(
              repository: widget.adminStaffRepository,
              initialTab: StaffTab.volunteers,
            );
          },
        ),
        GoRoute(
          path: '/admin/stations',
          builder: (context, state) {
            final current = auth.state;
            if (current is! StaffSignedIn ||
                current.identity.role != StaffRole.admin) {
              return const _Splash();
            }
            return AdminStaffScreen(repository: widget.adminStaffRepository);
          },
        ),
        GoRoute(
          path: '/admin/map',
          builder: (context, state) {
            final current = auth.state;
            if (current is! StaffSignedIn ||
                current.identity.role != StaffRole.admin) {
              return const _Splash();
            }
            return AdminMapScreen(repository: widget.adminMapRepository);
          },
        ),
        GoRoute(
          path: '/admin/sabotage',
          builder: (context, state) {
            final current = auth.state;
            if (current is! StaffSignedIn ||
                current.identity.role != StaffRole.admin) {
              return const _Splash();
            }
            return AdminSabotageScreen(
              repository: widget.adminSabotageRepository,
            );
          },
        ),
        GoRoute(
          path: '/admin/audit',
          builder: (context, state) {
            final current = auth.state;
            if (current is! StaffSignedIn ||
                current.identity.role != StaffRole.admin) {
              return const _Splash();
            }
            return AdminAuditScreen(repository: widget.adminAuditRepository);
          },
        ),
        GoRoute(
          path: '/admin/corrections',
          builder: (context, state) {
            final current = auth.state;
            if (current is! StaffSignedIn ||
                current.identity.role != StaffRole.admin) {
              return const _Splash();
            }
            return AdminCorrectionsScreen(
              repository: widget.adminCorrectionsRepository,
            );
          },
        ),
      ],
    );
    unawaited(auth.restore());
  }

  String? _redirect(StaffAuthState auth, String location) {
    final atLogin = location == '/login';
    final atSplash = location == '/splash';
    final atRoot = location == '/';

    if (auth is StaffRestoring) return atSplash ? null : '/splash';
    if (auth is StaffSignedIn) {
      final home = auth.identity.role == StaffRole.admin
          ? '/admin'
          : '/volunteer';
      if (atLogin || atSplash || atRoot) return home;

      // Keep each role on its own surface. Server RPCs enforce the same rule;
      // this only prevents a staff member from landing on the wrong shell.
      if (home == '/volunteer' && location.startsWith('/admin')) {
        return '/volunteer';
      }
      if (home == '/admin' && location == '/volunteer') return '/admin';
      return null;
    }
    return atLogin ? null : '/login';
  }

  @override
  void dispose() {
    _router?.dispose();
    _refresh?.dispose();
    _auth?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = _auth;
    if (auth == null) return const MissingConfigApp();

    return BlocProvider.value(
      value: auth,
      child: MaterialApp.router(
        title: 'Task Ops 5 — Staff',
        debugShowCheckedModeBanner: false,
        theme: buildStaffTheme(),
        routerConfig: _router!,
      ),
    );
  }
}

class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(StaffAuthCubit cubit) {
    _subscription = cubit.stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<StaffAuthState> _subscription;

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

class MissingConfigApp extends StatelessWidget {
  const MissingConfigApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Task Ops 5 — Staff',
      debugShowCheckedModeBanner: false,
      theme: buildStaffTheme(),
      home: const Scaffold(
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
