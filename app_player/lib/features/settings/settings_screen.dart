import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../domain/game_snapshot.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets/glow_card.dart';
import '../auth/auth_cubit.dart';
import '../home/snapshot_repository.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final snapshot = context.read<SnapshotRepository>().latestCached;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (snapshot != null) _TeamCard(snapshot: snapshot),
          GlowCard(
            color: OpsColors.bevel,
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.flag_outlined, color: OpsColors.gold),
                  title: Text('Task Ops 5'),
                  subtitle: Text('Campus treasure hunt'),
                ),
                const Divider(height: 1),
                const ListTile(
                  leading: Icon(
                    Icons.privacy_tip_outlined,
                    color: OpsColors.muted,
                  ),
                  title: Text('Privacy policy'),
                  subtitle: Text(
                    'sites.google.com/view/taskops-privacy-policy',
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.logout, color: OpsColors.impostor),
                  title: const Text(
                    'Sign out',
                    style: TextStyle(color: OpsColors.impostor),
                  ),
                  onTap: () async {
                    final auth = context.read<AuthCubit>();
                    final snapshots = context.read<SnapshotRepository>();
                    await auth.signOut();
                    await snapshots.clearSnapshotCache();
                    if (context.mounted) context.go('/');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TeamCard extends StatelessWidget {
  const _TeamCard({required this.snapshot});

  final GameSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final team = snapshot.team;
    final rank = snapshot.leaderboard.selfRank;
    final role = team.isImposter ? 'Imposter' : 'Crewmate';
    final roleColor = team.isImposter ? OpsColors.impostor : OpsColors.crewmate;
    final shieldUntil = team.shieldUntil;
    final shielded = shieldUntil != null && shieldUntil.isAfter(DateTime.now());

    return GlowCard(
      color: roleColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'YOUR TEAM',
              style: OpsType.labelLarge.copyWith(
                fontSize: 11,
                color: OpsColors.muted,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: _parseColor(team.color),
                    shape: BoxShape.circle,
                    border: Border.all(color: OpsColors.text, width: 1.5),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    team.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OpsType.headlineSmall,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  role.toUpperCase(),
                  style: OpsType.labelLarge.copyWith(color: roleColor),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _Stat(label: 'POINTS', value: '${team.points}'),
                _Stat(label: 'ENERGY', value: '${team.energy}'),
                _Stat(label: 'RANK', value: rank > 0 ? '#$rank' : '—'),
              ],
            ),
            if (shielded) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 16,
                    color: OpsColors.crewmate,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Shield active until ${_clock(shieldUntil)}',
                    style: OpsType.bodySmall.copyWith(
                      color: OpsColors.crewmate,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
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
            style: OpsType.timer.copyWith(fontSize: 22, color: OpsColors.text),
          ),
        ],
      ),
    );
  }
}

Color _parseColor(String value) {
  final parsed = int.tryParse(value.replaceFirst('#', ''), radix: 16);
  if (parsed == null) return OpsColors.muted;
  return Color(0xFF000000 | (parsed & 0xFFFFFF));
}

String _clock(DateTime time) {
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}
