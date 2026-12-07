import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../domain/game_snapshot.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets/astronaut_avatar.dart';
import '../../ui/widgets/console_nav_bar.dart';
import '../../ui/widgets/console_panel.dart';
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
    final teamColor = _parseTeamColor(snapshot.team.color);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (snapshot.event.phase == 'rush')
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: StatusPill(
                  label: 'RUSH FEVER',
                  variant: StatusPillVariant.shield,
                  icon: Icons.bolt,
                ),
              ),
            ),
          if (masked) ...[
            const ConsolePanel(
              backgroundColor: OpsColors.yellowDim,
              accent: OpsColors.yellow,
              padding: EdgeInsets.all(12),
              child: Text('Hidden until the finish.'),
            ),
            const SizedBox(height: 12),
          ],
          for (final entry in board.top)
            _RankRow(
              tileKey: ValueKey('leaderboard-rank-${entry.rank}'),
              rank: entry.rank,
              name: entry.name,
              points: entry.points,
              teamColor: entry.rank == board.selfRank
                  ? teamColor
                  : _rankColor(entry.rank),
              isSelf: entry.rank == board.selfRank,
            ),
          if (!selfIsListed && board.selfRank > 0) ...[
            const Divider(height: 24),
            _RankRow(
              tileKey: const ValueKey('leaderboard-self'),
              rank: board.selfRank,
              name: snapshot.team.name,
              points: board.selfPoints,
              teamColor: teamColor,
              isSelf: true,
            ),
          ],
        ],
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
    required this.teamColor,
    required this.isSelf,
  });

  final Key tileKey;
  final int rank;
  final String name;
  final int? points;
  final Color teamColor;
  final bool isSelf;

  @override
  Widget build(BuildContext context) {
    final badgeTint = _rankBadgeTint(rank);

    return Card(
      color: isSelf ? OpsColors.cyanDim : OpsColors.panel,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        key: tileKey,
        selected: isSelf,
        selectedTileColor: Colors.transparent,
        leading: AstronautAvatar(size: 32, teamColor: teamColor),
        title: Row(
          children: [
            if (badgeTint != null)
              _RankBadge(rank: rank, color: badgeTint)
            else
              Text(
                '$rank',
                style: OpsType.labelLarge.copyWith(
                  letterSpacing: 0,
                  color: OpsColors.text,
                ),
              ),
            const SizedBox(width: 8),
            Expanded(child: Text(name)),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSelf) ...[
              const StatusPill(label: 'YOU', variant: StatusPillVariant.you),
              const SizedBox(width: 8),
            ],
            Text(
              points == null ? '—' : '$points pts',
              style: OpsType.code.copyWith(
                fontSize: 14,
                letterSpacing: 1,
                color: points == null ? OpsColors.muted : OpsColors.cyan,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.rank, required this.color});

  final int rank;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.8), width: 1.2),
      ),
      child: Text(
        '$rank',
        style: OpsType.labelLarge.copyWith(
          fontSize: 9,
          letterSpacing: 0,
          color: color,
        ),
      ),
    );
  }
}

Color? _rankBadgeTint(int rank) {
  return switch (rank) {
    1 => OpsColors.gold,
    2 => OpsColors.muted,
    3 => OpsColors.orange,
    _ => null,
  };
}

Color _rankColor(int rank) {
  const colors = [
    OpsColors.cyan,
    OpsColors.pink,
    OpsColors.orange,
    OpsColors.lime,
    OpsColors.purple,
  ];
  if (rank <= 0) return OpsColors.muted;
  return colors[(rank - 1) % colors.length];
}

Color _parseTeamColor(String value) {
  final hex = value.replaceFirst('#', '');
  final parsed = int.tryParse(hex, radix: 16);
  if (parsed == null) return OpsColors.cyan;
  return Color(0xFF000000 | (parsed & 0xFFFFFF));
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
