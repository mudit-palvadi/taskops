import 'package:flutter/material.dart';

import '../tokens.dart';
import 'astronaut_avatar.dart';
import 'console_panel.dart';
import 'status_pill.dart';

/// Home hero row: crewmate, team name, stat chips, and optional role pills.
class TeamHeader extends StatelessWidget {
  const TeamHeader({
    super.key,
    required this.teamName,
    required this.teamColor,
    this.stats = const <Widget>[],
    this.you = false,
    this.imposter = false,
  });

  final String teamName;
  final Color teamColor;
  final List<Widget> stats;
  final bool you;
  final bool imposter;

  @override
  Widget build(BuildContext context) {
    return ConsolePanel(
      accent: teamColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AstronautAvatar(
                size: 80,
                teamColor: teamColor,
                imposter: imposter,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      teamName,
                      maxLines: 1,
                      style: OpsType.titleLarge,
                    ),
                  ),
                ),
              ),
              if (you || imposter) ...[
                const SizedBox(width: 8),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (you)
                      const StatusPill(
                        label: 'YOU',
                        variant: StatusPillVariant.you,
                      ),
                    if (you && imposter) const SizedBox(height: 6),
                    if (imposter)
                      const StatusPill(
                        label: 'IMPOSTER',
                        variant: StatusPillVariant.imposter,
                      ),
                  ],
                ),
              ],
            ],
          ),
          if (stats.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 6, children: stats),
          ],
        ],
      ),
    );
  }
}
