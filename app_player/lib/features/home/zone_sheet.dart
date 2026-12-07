import 'package:flutter/material.dart';

import '../../domain/game_snapshot.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets/status_pill.dart';

/// P-06 zone sheet: the riddles in one zone, their state, and the gate rule.
///
/// Reused by the map once Dev B wires zone taps; the home opens it from a zone
/// header today. Coordinates are never shown here.
class ZoneSheet extends StatelessWidget {
  const ZoneSheet({
    super.key,
    required this.zone,
    required this.tasks,
    required this.onOpen,
    this.onGate,
    this.enabled = true,
  });

  final ZoneView zone;
  final List<TaskView> tasks;
  final ValueChanged<TaskView> onOpen;
  final ValueChanged<TaskView>? onGate;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: OpsColors.panel,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('This area', style: theme.textTheme.titleLarge),
                  const SizedBox(width: 8),
                  if (zone.blackedOut)
                    const StatusPill(
                      label: 'Blacked out',
                      variant: StatusPillVariant.imposter,
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Riddles in this area', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              for (final task in tasks)
                _ZoneTaskTile(
                  task: task,
                  enabled: enabled,
                  onOpen: onOpen,
                  onGate: onGate == null ? null : () => onGate!(task),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ZoneTaskTile extends StatelessWidget {
  const _ZoneTaskTile({
    required this.task,
    required this.enabled,
    required this.onOpen,
    required this.onGate,
  });

  final TaskView task;
  final bool enabled;
  final ValueChanged<TaskView> onOpen;
  final VoidCallback? onGate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locked = task.gateRequired && !task.gatePassed;
    final completed = task.state == TaskState.completed;
    final canOpen = enabled && !locked && !completed;

    final icon = switch (task.state) {
      TaskState.completed => Icons.check_circle_outline,
      _ when locked => Icons.lock_outline,
      TaskState.arrived => Icons.location_on_outlined,
      TaskState.unlocked => Icons.travel_explore,
    };

    final subtitle = switch (task.state) {
      TaskState.completed => 'Completed',
      _ when locked => 'Clear the gate first.',
      TaskState.arrived => 'Arrived',
      TaskState.unlocked => 'Unlocked',
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon, color: theme.colorScheme.primary),
        title: Text(task.displayName),
        subtitle: Text(subtitle),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (locked)
              const StatusPill(label: 'Gate', variant: StatusPillVariant.gate),
            if (canOpen)
              Icon(
                Icons.chevron_right,
                color: theme.colorScheme.onSurfaceVariant,
              ),
          ],
        ),
        onTap: canOpen
            ? () => onOpen(task)
            : enabled && locked && !completed && onGate != null
            ? onGate
            : null,
      ),
    );
  }
}
