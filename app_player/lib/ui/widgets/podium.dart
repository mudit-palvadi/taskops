import 'package:flutter/material.dart';

import '../../domain/game_snapshot.dart';
import '../tokens.dart';
import 'astronaut_avatar.dart';

/// Static three-place podium for the event-complete body. Only the entries
/// supplied are rendered; masked and frozen rows are shown as-is.
class Podium extends StatelessWidget {
  const Podium({
    super.key,
    required this.entries,
    required this.selfRank,
    required this.teamColor,
  });

  final List<LeaderboardEntry> entries;
  final int selfRank;

  /// The real team colour for the self row; other rows use rank tints.
  final Color teamColor;

  static const _heightForRank = <int, double>{1: 100, 2: 74, 3: 56};

  @override
  Widget build(BuildContext context) {
    final top = entries.toList()..sort((a, b) => a.rank.compareTo(b.rank));
    final byRank = <int, LeaderboardEntry>{};
    for (final entry in top) {
      if (entry.rank >= 1 && entry.rank <= 3) {
        byRank.putIfAbsent(entry.rank, () => entry);
      }
      if (byRank.length == 3) break;
    }

    final first = byRank[1];
    final second = byRank[2];
    final third = byRank[3];
    if (first == null && second == null && third == null) {
      return const SizedBox.shrink();
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (second != null)
          Expanded(
            child: _PodiumPlace(
              entry: second,
              teamColor: teamColor,
              selfRank: selfRank,
            ),
          ),
        if (first != null)
          Expanded(
            child: _PodiumPlace(
              entry: first,
              teamColor: teamColor,
              selfRank: selfRank,
            ),
          ),
        if (third != null)
          Expanded(
            child: _PodiumPlace(
              entry: third,
              teamColor: teamColor,
              selfRank: selfRank,
            ),
          ),
      ],
    );
  }
}

class _PodiumPlace extends StatelessWidget {
  const _PodiumPlace({
    required this.entry,
    required this.teamColor,
    required this.selfRank,
  });

  final LeaderboardEntry entry;
  final Color teamColor;
  final int selfRank;

  Color get _tint => switch (entry.rank) {
    1 => OpsColors.gold,
    2 => OpsColors.muted,
    3 => OpsColors.orange,
    _ => OpsColors.muted,
  };

  @override
  Widget build(BuildContext context) {
    final isSelf = entry.rank == selfRank;
    final tint = _tint;
    final blockHeight = Podium._heightForRank[entry.rank] ?? 56.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AstronautAvatar(size: 44, teamColor: isSelf ? teamColor : tint),
              Positioned(
                right: -3,
                bottom: -3,
                child: Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: tint,
                    shape: BoxShape.circle,
                    border: Border.all(color: OpsColors.outline, width: 1.5),
                  ),
                  child: Text(
                    '${entry.rank}',
                    style: OpsType.labelLarge.copyWith(
                      fontSize: 9,
                      letterSpacing: 0,
                      color: OpsColors.outline,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            entry.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: OpsType.titleSmall,
          ),
          const SizedBox(height: 2),
          Text(
            entry.points == null ? '—' : '${entry.points} pts',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: OpsType.code.copyWith(
              fontSize: 12,
              letterSpacing: 0.6,
              color: entry.points == null ? OpsColors.muted : OpsColors.cyan,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            height: blockHeight,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.18),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
              border: Border.all(color: tint.withValues(alpha: 0.7), width: 2),
            ),
          ),
        ],
      ),
    );
  }
}
