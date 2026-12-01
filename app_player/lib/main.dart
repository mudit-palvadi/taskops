import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'features/home/home_screen.dart';
import 'ui/theme.dart';

void main() {
  runApp(const TaskOpsPlayerApp());
}

/// Entry point for the team surface. Phase 0 shell only.
class TaskOpsPlayerApp extends StatelessWidget {
  const TaskOpsPlayerApp({super.key});

  static final GoRouter _router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const HomeScreen(),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Task Ops 5',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      routerConfig: _router,
    );
  }
}
