import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../domain/game_snapshot.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets/console_nav_bar.dart';
import '../../ui/widgets/console_panel.dart';
import '../../ui/widgets/podium.dart';
import '../../ui/widgets/section_header.dart';
import '../../ui/widgets/stat_chip.dart';
import '../../ui/widgets/status_pill.dart';
import '../../ui/widgets/team_header.dart';
import '../../ui/widgets/top_stat_chips.dart';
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
                    TopStatChips(
                      points: snapshot.team.points,
                      energy: snapshot.team.energy,
                    ),
                    IconButton(
                      tooltip: 'Settings',
                      icon: const Icon(Icons.settings_outlined),
                      onPressed: () => context.push('/settings'),
                    ),
                  ],
          ),
          body: Column(
            children: [
              if (stale)
                Material(
                  color: OpsColors.yellowDim,
                  child: Container(
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: OpsColors.bevel,
                          width: OpsRadii.bevelWidth,
                        ),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.cloud_off,
                          size: 18,
                          color: OpsColors.yellow,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Offline — showing the last update.',
                            style: TextStyle(color: OpsColors.text),
                          ),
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
          bottomNavigationBar: showMap
              ? ConsoleNavBar(
                  onHome: () => context.go('/'),
                  onMap: () => context.push('/map'),
                  onShop: () async {
                    await context.push('/shop');
                    if (!context.mounted) return;
                    await context.read<HomeCubit>().refresh();
                  },
                  onRanks: () => context.push('/leaderboard'),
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

    final paused = snapshot.pausedSessions
        .map((session) {
          final task = snapshot.taskById(session.taskId);
          return (session: session, task: task);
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

    final teamColor = _parseTeamColor(snapshot.team.color);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 128),
      children: [
        const SectionHeader(title: 'MISSION LOG'),
        const SizedBox(height: 12),
        TeamHeader(
          teamName: snapshot.team.name,
          teamColor: teamColor,
          you: true,
          imposter: snapshot.team.isImposter,
          stats: [
            StatChip(
              icon: Icons.stars_outlined,
              value:
                  '${snapshot.team.points} pts · '
                  '${snapshot.team.energy} energy',
              color: OpsColors.gold,
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (!eventPaused)
          _BlackoutCard(
            snapshot: snapshot,
            now: now ?? DateTime.now,
            tickInterval: blackoutTickInterval,
            onExpire: () => context.read<HomeCubit>().refresh(),
          ),
        if (snapshot.team.isImposter) _ImposterCard(snapshot: snapshot),
        if (eventPaused)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: ConsolePanel(
              backgroundColor: OpsColors.redDim,
              accent: OpsColors.red,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.pause_circle_outline,
                    color: OpsColors.redText,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'The event is paused. You cannot start or resume riddles '
                      'until it resumes.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (snapshot.session != null)
          _ActiveCard(session: snapshot.session!, task: activeTask),
        if (paused.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: SectionHeader(title: 'Paused riddles'),
          ),
          for (final entry in paused)
            _PausedTile(
              session: entry.session,
              task: entry.task!,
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

  List<String> get _activeZoneIds {
    final ids = <String>{};
    for (final blackout in _active) {
      ids.addAll(blackout.zoneIds);
    }
    return ids.toList();
  }

  @override
  Widget build(BuildContext context) {
    final target = _target;
    if (target == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final active = _active.isNotEmpty;
    final remaining = target.difference(widget.now()).inSeconds;
    final count = _activeZoneIds.length;
    final foreground = active ? OpsColors.redText : OpsColors.text;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ConsolePanel(
        backgroundColor: active ? OpsColors.redDim : OpsColors.panel,
        accent: active ? OpsColors.red : OpsColors.yellow,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              active ? Icons.warning_amber_rounded : Icons.timer_outlined,
              color: active ? OpsColors.redText : OpsColors.yellow,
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
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    active
                        ? '$count ${count == 1 ? 'zone is' : 'zones are'} locked.'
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
              style: OpsType.timer.copyWith(fontSize: 28),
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
    final sabotage = snapshot.team.sabotage;
    final subtitle = sabotage == null
        ? 'Available · block 1–3 zones'
        : sabotage.state == 'active'
        ? '${_sabotageKind(sabotage.kind)} active · view status'
        : 'Power used · view status';

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ConsolePanel(
        backgroundColor: OpsColors.purpleDim,
        accent: OpsColors.purple,
        onTap: () => _openSabotage(context),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: OpsColors.purple,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.bolt, color: OpsColors.gold),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Imposter power',
                          maxLines: 2,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const StatusPill(
                        label: 'IMPOSTER',
                        variant: StatusPillVariant.imposter,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: OpsColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right, color: OpsColors.muted),
          ],
        ),
      ),
    );
  }
}

class _ActiveCard extends StatelessWidget {
  const _ActiveCard({required this.session, required this.task});

  final SessionInfo session;
  final TaskView? task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ConsolePanel(
        accent: OpsColors.cyan,
        onTap: task == null ? null : () => _openRiddle(context, task!),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.timer_outlined, color: OpsColors.cyan),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Riddle in progress',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatElapsed(session.elapsedSeconds),
                  style: OpsType.timer.copyWith(fontSize: 22),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(task?.riddleMd ?? 'Return to your current riddle.'),
          ],
        ),
      ),
    );
  }
}

class _PausedTile extends StatelessWidget {
  const _PausedTile({
    required this.session,
    required this.task,
    required this.enabled,
  });

  final SessionInfo session;
  final TaskView task;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        enabled: enabled,
        leading: const Icon(Icons.pause_circle_outline, color: OpsColors.cyan),
        title: Text(task.riddleMd),
        subtitle: Text('Paused · ${formatElapsed(session.elapsedSeconds)}'),
        onTap: enabled ? () => _openRiddle(context, task) : null,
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
          _openRiddle(context, task);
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
            borderRadius: BorderRadius.circular(12),
            onTap: () => _openSheet(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Riddles here',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (zone.blackedOut)
                    const StatusPill(
                      label: 'Blacked out',
                      variant: StatusPillVariant.imposter,
                    ),
                  const SizedBox(width: 8),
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
                    ? const StatusPill(
                        label: 'Gate',
                        variant: StatusPillVariant.gate,
                      )
                    : null,
                onTap: !enabled || task.state == TaskState.completed
                    ? null
                    : task.gateRequired && !task.gatePassed
                    ? () => _openGate(context, task)
                    : () => _openRiddle(context, task),
              ),
            ),
        ],
      ),
    );
  }
}

class _LobbyBody extends StatelessWidget {
  const _LobbyBody();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.hourglass_empty, size: 64, color: OpsColors.cyan),
            const SizedBox(height: 16),
            Text(
              'The event starts soon',
              textAlign: TextAlign.center,
              style: OpsType.headlineMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Riddles open when the organiser starts the event.',
              textAlign: TextAlign.center,
              style: OpsType.bodyLarge,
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
    final board = snapshot.leaderboard;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SizedBox(height: 12),
        const Icon(
          Icons.emoji_events_outlined,
          size: 64,
          color: OpsColors.gold,
        ),
        const SizedBox(height: 12),
        Text(
          finalStandings ? 'Event ended' : 'Play closed',
          textAlign: TextAlign.center,
          style: OpsType.headlineMedium,
        ),
        const SizedBox(height: 8),
        Text(
          finalStandings
              ? 'The event is over. These are the final standings.'
              : 'The results freeze is in progress. Standings are provisional.',
          textAlign: TextAlign.center,
          style: OpsType.bodyLarge,
        ),
        if (board.selfRank > 0) ...[
          const SizedBox(height: 16),
          ConsolePanel(
            backgroundColor: OpsColors.cyanDim,
            accent: OpsColors.cyan,
            child: Text(
              'You finished #${board.selfRank} with '
              '${board.selfPoints} pts',
              textAlign: TextAlign.center,
              style: OpsType.titleMedium,
            ),
          ),
        ],
        if (board.top.isNotEmpty) ...[
          const SizedBox(height: 16),
          Podium(
            entries: board.top,
            selfRank: board.selfRank,
            teamColor: _parseTeamColor(snapshot.team.color),
          ),
        ],
        const SizedBox(height: 20),
        SectionHeader(
          title: finalStandings ? 'Final standings' : 'Provisional standings',
        ),
        const SizedBox(height: 8),
        if (board.top.isEmpty)
          Text('Standings will appear here.', style: OpsType.bodyMedium)
        else
          for (final entry in board.top)
            Card(
              color: entry.name == snapshot.team.name
                  ? OpsColors.cyanDim
                  : OpsColors.panel,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  radius: 16,
                  backgroundColor: OpsColors.raised,
                  child: Text(
                    '${entry.rank}',
                    style: OpsType.labelLarge.copyWith(letterSpacing: 0),
                  ),
                ),
                title: Text(entry.name),
                trailing: Text(
                  entry.points == null ? '—' : '${entry.points} pts',
                  style: OpsType.code.copyWith(
                    fontSize: 14,
                    letterSpacing: 1,
                    color: OpsColors.cyan,
                  ),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.travel_explore, size: 64, color: OpsColors.cyan),
            const SizedBox(height: 16),
            Text(
              'Move into a zone to unlock riddles.',
              textAlign: TextAlign.center,
              style: OpsType.bodyLarge,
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
            const Icon(Icons.error_outline, size: 64, color: OpsColors.redText),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: OpsType.bodyLarge,
            ),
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

Color _parseTeamColor(String value) {
  final hex = value.replaceFirst('#', '');
  final parsed = int.tryParse(hex, radix: 16);
  if (parsed == null) return OpsColors.cyan;
  return Color(0xFF000000 | (parsed & 0xFFFFFF));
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

Future<void> _openRiddle(BuildContext context, TaskView task) async {
  final homeState = context.read<HomeCubit>().state;
  final snapshot = homeState is HomeReady ? homeState.snapshot : null;

  await context.push<bool>(
    '/riddle/${task.id}',
    extra: RiddleRouteArgs(
      riddleMd: task.riddleMd,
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
