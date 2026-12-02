import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/game_snapshot.dart';
import '../home/snapshot_repository.dart';
import 'leaderboard_cubit.dart';

/// The leaderboard is pull, not push: it refreshes on a fixed interval while
/// visible and never receives realtime messages.
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({
    super.key,
    this.refreshInterval = const Duration(seconds: 30),
  });

  /// Tests pass `null` to keep the screen static.
  final Duration? refreshInterval;

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  late final LeaderboardCubit _cubit;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _cubit = LeaderboardCubit(context.read<SnapshotRepository>())..load();

    final interval = widget.refreshInterval;
    if (interval != null) {
      _timer = Timer.periodic(interval, (_) => unawaited(_cubit.refresh()));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _cubit,
      child: Scaffold(
        appBar: AppBar(title: const Text('Leaderboard')),
        body: BlocBuilder<LeaderboardCubit, LeaderboardState>(
          builder: (context, state) {
            return switch (state) {
              LeaderboardReady(:final snapshot) => _Board(
                snapshot: snapshot,
                onRefresh: _cubit.refresh,
              ),
              LeaderboardError(:final message) => _ErrorBody(
                message: message,
                onRetry: _cubit.load,
              ),
              _ => const Center(child: CircularProgressIndicator()),
            };
          },
        ),
      ),
    );
  }
}

class _Board extends StatelessWidget {
  const _Board({required this.snapshot, required this.onRefresh});

  final GameSnapshot snapshot;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final board = snapshot.leaderboard;

    if (board.top.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 96),
            Icon(
              Icons.leaderboard_outlined,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'The leaderboard opens when the event starts.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
          ],
        ),
      );
    }

    final selfIsListed = board.top.any((entry) => entry.rank == board.selfRank);
    final masked =
        snapshot.event.phase == 'rush' ||
        board.top.any((entry) => entry.points == null);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (masked)
            Card(
              color: theme.colorScheme.secondaryContainer,
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Hidden until the finish.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
          for (final entry in board.top)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                key: ValueKey('leaderboard-rank-${entry.rank}'),
                selected: entry.rank == board.selfRank,
                leading: CircleAvatar(radius: 16, child: Text('${entry.rank}')),
                title: Text(entry.name),
                trailing: Text(
                  entry.points == null ? '—' : '${entry.points} pts',
                ),
              ),
            ),
          if (!selfIsListed && board.selfRank > 0) ...[
            const Divider(height: 24),
            Card(
              color: theme.colorScheme.primaryContainer,
              child: ListTile(
                key: const ValueKey('leaderboard-self'),
                leading: CircleAvatar(
                  radius: 16,
                  child: Text('${board.selfRank}'),
                ),
                title: Text(snapshot.team.name),
                trailing: Text('${board.selfPoints} pts'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
