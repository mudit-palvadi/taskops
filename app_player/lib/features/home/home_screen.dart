import 'package:flutter/material.dart';

import '../../domain/team_header.dart';

/// Placeholder for the participant home. Screen design arrives in Phase 1.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.team});

  final TeamHeader team;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(team.name),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                '${team.points} pts · ${team.energy} energy',
                style: theme.textTheme.labelLarge,
              ),
            ),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.travel_explore,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text('Phase 0 scaffold', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                'Signed in as ${team.name}. The participant surface is wired '
                'to the router, theme, and credential flow.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              if (team.isImposter) ...[
                const SizedBox(height: 12),
                Chip(
                  avatar: const Icon(Icons.theater_comedy, size: 18),
                  label: const Text('Imposter'),
                  backgroundColor: theme.colorScheme.errorContainer,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
