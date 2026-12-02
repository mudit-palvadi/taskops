import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/clock/clock_repository.dart';
import '../../core/clock/server_clock.dart';
import '../../core/position/location_tracker.dart';
import '../../core/position/position_repository.dart';
import '../../core/position/position_source.dart';
import 'home_cubit.dart';
import 'home_screen.dart';
import 'snapshot_repository.dart';

/// Owns the home cubit, the location tracker, and the server clock for the
/// signed-in team.
class AuthenticatedHome extends StatefulWidget {
  const AuthenticatedHome({super.key});

  @override
  State<AuthenticatedHome> createState() => _AuthenticatedHomeState();
}

class _AuthenticatedHomeState extends State<AuthenticatedHome> {
  late final HomeCubit _home;
  late final LocationTracker _tracker;
  late final ServerClock _clock;

  @override
  void initState() {
    super.initState();

    _clock = context.read<ServerClock>();
    unawaited(_syncClock());

    _home = HomeCubit(context.read<SnapshotRepository>())..load();
    _tracker = LocationTracker(
      source: context.read<PositionSource>(),
      repository: context.read<PositionRepository>(),
      onReported: (report) {
        if (!mounted) return;
        if (report.unlockedTaskIds.isNotEmpty ||
            report.arrivedTaskIds.isNotEmpty) {
          unawaited(_home.load());
        }
      },
    )..start();
  }

  Future<void> _syncClock() async {
    try {
      await _clock.sync(context.read<ClockRepository>());
    } catch (_) {
      // The device clock is the fallback; the next snapshot does not block.
    }
  }

  @override
  void dispose() {
    unawaited(_tracker.stop().catchError((Object _) {}));
    _home.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(value: _home, child: const HomeScreen());
  }
}
