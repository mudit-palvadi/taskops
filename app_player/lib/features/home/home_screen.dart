import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../domain/game_snapshot.dart';
import '../gate/gate_models.dart';
import '../riddle/riddle_screen.dart';
import 'home_cubit.dart';
import 'zone_sheet.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    this.now,
    this.blackoutTickInterval = const Duration(seconds: 1),
  });

  /// Server-synced clock. Tests can leave this null to use the device clock.
  final DateTime Function()? now;

  /// The blackout countdown ticker. Tests can set this to null to keep it static.
  final Duration? blackoutTickInterval;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HomeCubit, HomeState>(
      builder: (context, state) {
        final snapshot = state is HomeReady ? state.snapshot : null;
        final showMap = snapshot != null && _showsMap(snapshot.event.phase);
        final stale = snapshot?.stale ?? false;

        return Scaffold(
          appBar: AppBar(
            title: Text(snapshot?.team.name ?? 'Task Ops 5'),
            actions: snapshot == null
                ? null
                : [
                    IconButton(
                      tooltip: 'Shop',
                      icon: const Icon(Icons.storefront_outlined),
                      onPressed: () async {
                        await context.push('/shop');
                        if (!context.mounted) return;
                        await context.read<HomeCubit>().refresh();
                      },
                    ),
                    IconButton(
                      tooltip: 'Leaderboard',
                      icon: const Icon(Icons.leaderboard_outlined),
                      onPressed: () => context.push('/leaderboard'),
                    ),
                    IconButton(
                      tooltip: 'Settings',
                      icon: const Icon(Icons.settings_outlined),
                      onPressed: () => context.push('/settings'),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: Center(
                        child: Text(
                          '${snapshot.team.points} pts · '
                          '${snapshot.team.energy} energy',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                    ),
                  ],
          ),
          body: Column(
            children: [
              if (stale)
                Material(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.cloud_off,
                          size: 18,
                          color: Theme.of(context)
                              .colorScheme
                              .onSecondaryContainer,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text('Offline — showing the last update.'),
                        ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: switch (state) {
                  HomeReady(:final snapshot) => _ReadyBody(
                    snapshot: snapshot,
                    now: now,
                    blackoutTickInterval: blackoutTickInterval,
                  ),
                  HomeError(:final message) => _ErrorBody(message: message),
                  _ => const Center(child: CircularProgressIndicator()),
                },
              ),
            ],
          ),
          floatingActionButton: showMap
              ? FloatingActionButton(
                  tooltip: 'Map',
                  onPressed: () => context.push('/map'),
                  child: const Icon(Icons.map_outlined),
                )
              : null,
        );
      },
    );
  }
}

class _ReadyBody extends StatelessWidget {
  const _ReadyBody({
    required this.snapshot,
    required this.now,
    required this.blackoutTickInterval,
  });

  final GameSnapshot snapshot;
  final DateTime Function()? now;
  final Duration? blackoutTickInterval;

  @override
  Widget build(BuildContext context) {
    final phase = snapshot.event.phase;

    if (phase == 'lobby') {
      return const _LobbyBody();
    }

    if (phase == 'published' || phase == 'frozen') {
      return _EndedBody(
        snapshot: snapshot,
        finalStandings: phase == 'published',
      );
    }

    return _PlayBody(
      snapshot: snapshot,
      eventPaused: phase == 'paused',
      now: now,
      blackoutTickInterval: blackoutTickInterval,
    );
  }
}

class _PlayBody extends StatelessWidget {
  const _PlayBody({
    required this.snapshot,
    required this.eventPaused,
    required this.now,
    required this.blackoutTickInterval,
  });

  final GameSnapshot snapshot;
  final bool eventPaused;
  final DateTime Function()? now;
  final Duration? blackoutTickInterval;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeTask = snapshot.session == null
        ? null
        : snapshot.taskById(snapshot.session!.taskId);
    final activeZone = activeTask == null
        ? null
        : snapshot.zoneById(activeTask.zoneId);

    final paused = snapshot.pausedSessions
        .map((session) {
          final task = snapshot.taskById(session.taskId);
          return (
            session: session,
            task: task,
            zone: task == null ? null : snapshot.zoneById(task.zoneId),
          );
        })
        .where((entry) => entry.task != null)
        .toList();

    final zonesWithTasks =
        snapshot.zones
            .where((zone) => snapshot.tasksForZone(zone.id).isNotEmpty)
            .toList()
          ..sort((a, b) => a.label.compareTo(b.label));

    if (snapshot.session == null && paused.isEmpty && zonesWithTasks.isEmpty) {
      return const _EmptyBody();
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!eventPaused)
          _BlackoutCard(
            snapshot: snapshot,
            now: now ?? DateTime.now,
            tickInterval: blackoutTickInterval,
            onExpire: () => context.read<HomeCubit>().refresh(),
          ),
        if (snapshot.team.isImposter) _ImposterCard(snapshot: snapshot),
        if (eventPaused)
          Card(
            color: theme.colorScheme.errorContainer,
            margin: const EdgeInsets.only(bottom: 16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'The event is paused. You cannot start or resume riddles '
                'until it resumes.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ),
        if (snapshot.session != null)
          _ActiveCard(
            session: snapshot.session!,
            task: activeTask,
            zoneLabel: activeZone?.label,
          ),
        if (paused.isNotEmpty) ...[
          const _SectionHeader('Paused riddles'),
          for (final entry in paused)
            _PausedTile(
              session: entry.session,
              task: entry.task!,
              zoneLabel: entry.zone?.label,
              enabled: !eventPaused,
            ),
        ],
        for (final zone in zonesWithTasks)
          _ZoneSection(
            zone: zone,
            tasks: snapshot.tasksForZone(zone.id),
            enabled: !eventPaused,
          ),
      ],
    );
  }
}

class _BlackoutCard extends StatefulWidget {
  const _BlackoutCard({
    required this.snapshot,
    required this.now,
    required this.tickInterval,
    required this.onExpire,
  });

  final GameSnapshot snapshot;
  final DateTime Function() now;
  final Duration? tickInterval;
  final Future<void> Function() onExpire;

  @override
  State<_BlackoutCard> createState() => _BlackoutCardState();
}

class _BlackoutCardState extends State<_BlackoutCard> {
  Timer? _timer;
  bool _expirySent = false;

  static const _rotationInterval = Duration(minutes: 20);

  @override
  void initState() {
    super.initState();
    final interval = widget.tickInterval;
    if (interval != null) {
      _timer = Timer.periodic(interval, (_) => _tick());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tick() {
    if (!mounted) return;
    final target = _target;
    if (target != null && target.isAfter(widget.now())) {
      _expirySent = false;
    }
    if (target != null && !_expirySent) {
      final remaining = target.difference(widget.now()).inMilliseconds;
      if (remaining <= 0) {
        _expirySent = true;
        unawaited(widget.onExpire());
      }
    }
    setState(() {});
  }

  List<BlackoutView> get _active => widget.snapshot.blackouts
      .where((blackout) => blackout.reason == 'rotation')
      .toList();

  DateTime? get _target {
    final now = widget.now();
    final active = _active;
    if (active.isNotEmpty) {
      DateTime? end;
      for (final blackout in active) {
        final candidate = blackout.endsAt;
        if (candidate == null || !candidate.isAfter(now)) continue;
        if (end == null || candidate.isAfter(end)) end = candidate;
      }
      if (end != null) return end;
    }

    final startsAt = widget.snapshot.event.startsAt;
    if (startsAt == null) return null;
    if (now.isBefore(startsAt)) {
      return startsAt.add(_rotationInterval);
    }

    final elapsed = now.difference(startsAt);
    final slots =
        elapsed.inMilliseconds ~/ _rotationInterval.inMilliseconds + 1;
    return startsAt.add(_rotationInterval * slots);
  }

  List<String> get _activeLabels {
    final byId = {
      for (final zone in widget.snapshot.zones) zone.id: zone.label,
    };
    final labels = <String>[];
    for (final blackout in _active) {
      for (final id in blackout.zoneIds) {
        final label = byId[id];
        if (label != null && !labels.contains(label)) labels.add(label);
      }
    }
    return labels;
  }

  @override
  Widget build(BuildContext context) {
    final target = _target;
    if (target == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final active = _active.isNotEmpty;
    final remaining = target.difference(widget.now()).inSeconds;
    final labels = _activeLabels;
    final color = active ? scheme.errorContainer : scheme.secondaryContainer;
    final foreground = active
        ? scheme.onErrorContainer
        : scheme.onSecondaryContainer;

    return Card(
      color: color,
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              active ? Icons.warning_amber_rounded : Icons.timer_outlined,
              color: foreground,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    active ? 'Zone blackout active' : 'Next zone blackout',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    active
                        ? '${labels.isEmpty ? 'Some zones are' : labels.join(' · ')} locked.'
                        : '4–5 zones lock for a short maintenance window.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: foreground.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              formatElapsed(remaining),
              style: theme.textTheme.titleMedium?.copyWith(
                color: foreground,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImposterCard extends StatelessWidget {
  const _ImposterCard({required this.snapshot});

  final GameSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sabotage = snapshot.team.sabotage;
    final subtitle = sabotage == null
        ? 'Available · block 1–3 zones'
        : sabotage.state == 'active'
        ? '${_sabotageKind(sabotage.kind)} active · view status'
        : 'Power used · view status';

    return Card(
      color: scheme.tertiaryContainer,
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openSabotage(context),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.tertiary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.flash_on, color: scheme.onTertiary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Imposter power',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onTertiaryContainer),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveCard extends StatelessWidget {
  const _ActiveCard({
    required this.session,
    required this.task,
    required this.zoneLabel,
  });

  final SessionInfo session;
  final TaskView? task;
  final String? zoneLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      color: theme.colorScheme.primaryContainer,
      margin: const EdgeInsets.only(bottom: 20),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: task == null
            ? null
            : () => _openRiddle(context, task!, zoneLabel: zoneLabel),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.timer_outlined, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Riddle in progress',
                    style: theme.textTheme.titleMedium,
                  ),
                  const Spacer(),
                  Text(
                    formatElapsed(session.elapsedSeconds),
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(task?.riddleMd ?? 'Return to your current riddle.'),
            ],
          ),
        ),
      ),
    );
  }
}

class _PausedTile extends StatelessWidget {
  const _PausedTile({
    required this.session,
    required this.task,
    required this.zoneLabel,
    required this.enabled,
  });

  final SessionInfo session;
  final TaskView task;
  final String? zoneLabel;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        enabled: enabled,
        leading: const Icon(Icons.pause_circle_outline),
        title: Text(task.riddleMd),
        subtitle: Text('Paused · ${formatElapsed(session.elapsedSeconds)}'),
        onTap: enabled
            ? () => _openRiddle(context, task, zoneLabel: zoneLabel)
            : null,
      ),
    );
  }
}

class _ZoneSection extends StatelessWidget {
  const _ZoneSection({
    required this.zone,
    required this.tasks,
    required this.enabled,
  });

  final ZoneView zone;
  final List<TaskView> tasks;
  final bool enabled;

  void _openSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => ZoneSheet(
        zone: zone,
        tasks: tasks,
        enabled: enabled,
        onOpen: (task) {
          Navigator.of(sheetContext).pop();
          _openRiddle(context, task, zoneLabel: zone.label);
        },
        onGate: (task) {
          Navigator.of(sheetContext).pop();
          _openGate(context, task);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _openSheet(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Text(
                    'Zone ${zone.label}',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(width: 8),
                  if (zone.blackedOut)
                    Chip(
                      label: const Text('Blacked out'),
                      backgroundColor: theme.colorScheme.errorContainer,
                    ),
                  const Spacer(),
                  Icon(
                    Icons.chevron_right,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final task in tasks)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(task.riddleMd),
                subtitle: Text(_stateLabel(task.state)),
                trailing: task.gateRequired && !task.gatePassed
                    ? const Chip(label: Text('Gate'))
                    : null,
                onTap: !enabled || task.state == TaskState.completed
                    ? null
                    : task.gateRequired && !task.gatePassed
                    ? () => _openGate(context, task)
                    : () => _openRiddle(context, task, zoneLabel: zone.label),
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(label, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

class _LobbyBody extends StatelessWidget {
  const _LobbyBody();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.hourglass_empty,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'The event starts soon',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Riddles open when the organiser starts the event.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}

class _EndedBody extends StatelessWidget {
  const _EndedBody({required this.snapshot, required this.finalStandings});

  final GameSnapshot snapshot;
  final bool finalStandings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final board = snapshot.leaderboard;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SizedBox(height: 12),
        Icon(
          Icons.emoji_events_outlined,
          size: 56,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Text(
          finalStandings ? 'Event ended' : 'Play closed',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          finalStandings
              ? 'The event is over. These are the final standings.'
              : 'The results freeze is in progress. Standings are provisional.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        if (board.selfRank > 0) ...[
          const SizedBox(height: 16),
          Card(
            color: theme.colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'You finished #${board.selfRank} with '
                '${board.selfPoints} pts',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        _SectionHeader(
          finalStandings ? 'Final standings' : 'Provisional standings',
        ),
        if (board.top.isEmpty)
          Text('Standings will appear here.', style: theme.textTheme.bodyMedium)
        else
          for (final entry in board.top)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(radius: 16, child: Text('${entry.rank}')),
                title: Text(entry.name),
                trailing: Text(
                  entry.points == null ? '—' : '${entry.points} pts',
                ),
              ),
            ),
      ],
    );
  }
}

class _EmptyBody extends StatelessWidget {
  const _EmptyBody();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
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
            Text(
              'Move into a zone to unlock riddles.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message});

  final String message;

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
            FilledButton(
              onPressed: () => context.read<HomeCubit>().load(),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

String _stateLabel(TaskState state) {
  return switch (state) {
    TaskState.unlocked => 'Unlocked',
    TaskState.arrived => 'Arrived',
    TaskState.completed => 'Completed',
  };
}

bool _showsMap(String phase) {
  return phase == 'live' || phase == 'rush' || phase == 'paused';
}

String _sabotageKind(String kind) {
  return switch (kind) {
    'zone_lockout' => 'Zone block',
    'reactor' => 'Reactor meltdown',
    _ => 'Sabotage',
  };
}

Future<void> _openSabotage(BuildContext context) async {
  await context.push('/sabotage');
  if (!context.mounted) return;
  await context.read<HomeCubit>().refresh();
}

Future<void> _openGate(BuildContext context, TaskView task) async {
  final passed = await context.push<bool>(
    '/gate',
    extra: GateArgs(
      targetType: GateTargetType.task,
      targetId: task.id,
      title: task.riddleMd,
      seed: task.id,
    ),
  );
  if (!context.mounted) return;
  if (passed == true) await context.read<HomeCubit>().refresh();
}

Future<void> _openRiddle(
  BuildContext context,
  TaskView task, {
  String? zoneLabel,
}) async {
  final homeState = context.read<HomeCubit>().state;
  final snapshot = homeState is HomeReady ? homeState.snapshot : null;

  await context.push<bool>(
    '/riddle/${task.id}',
    extra: RiddleRouteArgs(
      riddleMd: task.riddleMd,
      zoneLabel: zoneLabel,
      arrived: task.state == TaskState.arrived,
      lat: task.lat,
      lng: task.lng,
      eventId: snapshot?.event.id,
      teamId: snapshot?.team.id,
      phase: snapshot?.event.phase,
    ),
  );
  if (!context.mounted) return;
  await context.read<HomeCubit>().load();
}
