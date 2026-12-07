import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../domain/game_snapshot.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets/console_nav_bar.dart';
import '../../ui/widgets/glow_card.dart';
import '../../ui/widgets/status_pill.dart';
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
        bottomNavigationBar: ConsoleNavBar(
          onHome: () => context.go('/'),
          onMap: () => context.push('/map'),
          onShop: () => context.push('/shop'),
          onRanks: () {},
        ),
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
            const Icon(
              Icons.emoji_events_outlined,
              size: 64,
              color: OpsColors.gold,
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
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (snapshot.event.phase == 'rush')
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: StatusPill(
                  label: 'RUSH FEVER',
                  variant: StatusPillVariant.shield,
                  icon: Icons.bolt,
                ),
              ),
            ),
          if (board.selfRank > 0)
            _SelfSummary(rank: board.selfRank, points: board.selfPoints),
          if (masked)
            const GlowCard(
              color: OpsColors.yellow,
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(
                      Icons.visibility_off_outlined,
                      color: OpsColors.yellow,
                    ),
                    SizedBox(width: 12),
                    Expanded(child: Text('Hidden until the finish.')),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
            child: Text(
              'STANDINGS',
              style: theme.textTheme.labelLarge?.copyWith(
                color: OpsColors.muted,
              ),
            ),
          ),
          for (final entry in board.top)
            _RankRow(
              tileKey: ValueKey('leaderboard-rank-${entry.rank}'),
              rank: entry.rank,
              name: entry.name,
              points: entry.points,
              isSelf: entry.rank == board.selfRank,
            ),
          if (!selfIsListed && board.selfRank > 0) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Center(
                child: Icon(Icons.more_vert, color: OpsColors.muted, size: 18),
              ),
            ),
            _RankRow(
              tileKey: const ValueKey('leaderboard-self'),
              rank: board.selfRank,
              name: snapshot.team.name,
              points: board.selfPoints,
              isSelf: true,
            ),
          ],
        ],
      ),
    );
  }
}

class _SelfSummary extends StatelessWidget {
  const _SelfSummary({required this.rank, required this.points});

  final int rank;
  final int points;

  @override
  Widget build(BuildContext context) {
    Widget stat(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: OpsType.labelLarge.copyWith(
            fontSize: 11,
            color: OpsColors.muted,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: OpsType.timer.copyWith(fontSize: 28, color: OpsColors.text),
        ),
      ],
    );

    return GlowCard(
      color: OpsColors.crewmate,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const IconTile(
              icon: Icons.emoji_events_outlined,
              color: OpsColors.crewmate,
              size: 52,
            ),
            const SizedBox(width: 16),
            Expanded(child: stat('YOUR RANK', '#$rank')),
            Expanded(child: stat('POINTS', '$points')),
          ],
        ),
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({
    required this.tileKey,
    required this.rank,
    required this.name,
    required this.points,
    required this.isSelf,
  });

  final Key tileKey;
  final int rank;
  final String name;
  final int? points;
  final bool isSelf;

  @override
  Widget build(BuildContext context) {
    final medal = _medalTint(rank);
    final accent = isSelf ? OpsColors.crewmate : medal ?? OpsColors.bevel;

    return GlowCard(
      color: accent,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        key: tileKey,
        selected: isSelf,
        selectedTileColor: Colors.transparent,
        contentPadding: const EdgeInsets.fromLTRB(12, 2, 16, 2),
        leading: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: medal == null
              ? null
              : BoxDecoration(
                  color: medal.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                  border: Border.all(color: medal.withValues(alpha: 0.7)),
                ),
          child: Text(
            '$rank',
            style: OpsType.code.copyWith(
              fontSize: 15,
              letterSpacing: 0,
              color: medal ?? OpsColors.muted,
            ),
          ),
        ),
        title: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: OpsType.titleSmall.copyWith(
            color: isSelf ? OpsColors.crewmate : OpsColors.text,
          ),
        ),
        subtitle: isSelf
            ? Text(
                'Your team',
                style: OpsType.bodySmall.copyWith(color: OpsColors.muted),
              )
            : null,
        trailing: Text(
          points == null ? '—' : '$points pts',
          style: OpsType.code.copyWith(
            fontSize: 14,
            letterSpacing: 0.5,
            color: points == null ? OpsColors.muted : OpsColors.text,
          ),
        ),
      ),
    );
  }
}

Color? _medalTint(int rank) {
  return switch (rank) {
    1 => OpsColors.gold,
    2 => const Color(0xFFC0C7D6),
    3 => const Color(0xFFCD7F32),
    _ => null,
  };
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
