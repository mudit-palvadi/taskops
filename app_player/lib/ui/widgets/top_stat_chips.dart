import 'package:flutter/material.dart';

import '../tokens.dart';
import 'stat_chip.dart';

/// Compact value-only stats for AppBars. Units stay in the richer body card so
/// existing combined strings are not duplicated.
class TopStatChips extends StatelessWidget {
  const TopStatChips({super.key, required this.points, required this.energy});

  final int points;
  final int energy;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        StatChip(
          icon: Icons.stars_outlined,
          value: '$points',
          color: OpsColors.gold,
        ),
        const SizedBox(width: 6),
        StatChip(
          icon: Icons.bolt_outlined,
          value: '$energy',
          color: OpsColors.cyan,
        ),
      ],
    );
  }
}
