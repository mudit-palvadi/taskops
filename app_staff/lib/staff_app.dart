import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'features/home/staff_home_screen.dart';
import 'ui/theme.dart';

enum StaffRole { volunteer, admin }

/// Hosts both staff surfaces. The entrypoint picks the role.
class StaffApp extends StatefulWidget {
  const StaffApp({super.key, required this.role});

  final StaffRole role;

  @override
  State<StaffApp> createState() => _StaffAppState();
}

class _StaffAppState extends State<StaffApp> {
  late final GoRouter _router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => StaffHomeScreen(role: widget.role),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.role == StaffRole.admin;

    return MaterialApp.router(
      title: isAdmin ? 'Task Ops 5 — Admin' : 'Task Ops 5 — Volunteer',
      debugShowCheckedModeBanner: false,
      theme: buildStaffTheme(),
      routerConfig: _router,
    );
  }
}
