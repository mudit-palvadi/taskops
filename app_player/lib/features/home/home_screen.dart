import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../domain/game_snapshot.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets/console_nav_bar.dart';
import '../../ui/widgets/console_panel.dart';
import '../../ui/widgets/glow_card.dart';
import '../../ui/widgets/podium.dart';
import '../../ui/widgets/section_header.dart';
import '../../ui/widgets/stat_chip.dart';
import '../../ui/widgets/status_pill.dart';
import '../gate/gate_models.dart';
import '../riddle/riddle_screen.dart';
import 'home_cubit.dart';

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
            title: Text.rich(
              const TextSpan(
                text: 'TASK',
                children: [
                  TextSpan(
                    text: 'OPS',
                    style: TextStyle(color: OpsColors.impostor),
                  ),
                ],
              ),
              style: OpsType.headlineSmall.copyWith(
                fontWeight: FontWeight.w700,
                fontVariations: const [FontVariation('wght', 700)],
                letterSpacing: 1.5,
                shadows: [
                  Shadow(
                    color: OpsColors.impostor.withValues(alpha: 0.6),
                    blurRadius: 12,
                  ),
                ],
              ),
            ),
            actions: [
              if (snapshot != null)
                Semantics(
                  label: 'Energy',
                  child: StatChip(
                    icon: Icons.bolt,
                    value: '${snapshot.team.energy}',
                    color: OpsColors.yellow,
                  ),
                ),
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.settings, color: OpsColors.text),
                onPressed: () => context.push('/settings'),
              ),
              const SizedBox(width: 4),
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 128),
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
          GlowCard(
            color: OpsColors.impostor,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const IconTile(icon: Icons.pause, color: OpsColors.impostor),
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
        const SizedBox(height: 8),
        _RiddleList(snapshot: snapshot, enabled: !eventPaused),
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
    final color = active ? OpsColors.impostor : OpsColors.taskStarted;

    return GlowCard(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            IconTile(
              icon: active ? Icons.warning_amber_rounded : Icons.timer_outlined,
              color: color,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    active ? 'Zone blackout active' : 'Next zone blackout',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: active ? OpsColors.impostor : OpsColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    active
                        ? '$count ${count == 1 ? 'zone is' : 'zones are'} locked.'
                        : '4–5 zones lock for a short maintenance window.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: OpsColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              formatElapsed(remaining),
              style: OpsType.timer.copyWith(fontSize: 26, color: color),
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

    return GlowCard(
      color: OpsColors.impostor,
      child: InkWell(
        onTap: () => _openSabotage(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const IconTile(icon: Icons.bolt, color: OpsColors.impostor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Imposter power',
                      maxLines: 2,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: OpsColors.impostor,
                      ),
                    ),
                    const SizedBox(height: 2),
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
              const Icon(Icons.chevron_right, color: OpsColors.impostor),
            ],
          ),
        ),
      ),
    );
  }
}

/// List order and colour. Blackouts are deliberately absent: marking a riddle
/// as blacked out would reveal which zone it is in.
enum _RiddleStatus {
  inProgress('In progress', OpsColors.taskStarted, Icons.timer_outlined),
  paused('Paused', OpsColors.orange, Icons.pause),
  arrived('Arrived', OpsColors.crewmate, Icons.place_outlined),
  todo('Not started', OpsColors.taskTodo, Icons.search),
  completed('Completed', OpsColors.taskDone, Icons.check);

  const _RiddleStatus(this.label, this.color, this.icon);

  final String label;
  final Color color;
  final IconData icon;

  /// Card border/glow. White glows read as noise, so not-started uses purple.
  Color get accent => this == todo ? OpsColors.glow : color;
}

class _RiddleList extends StatelessWidget {
  const _RiddleList({required this.snapshot, required this.enabled});

  final GameSnapshot snapshot;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final active = snapshot.session;
    final paused = {
      for (final session in snapshot.pausedSessions) session.taskId: session,
    };

    final rows = [
      for (final (index, task) in snapshot.tasks.indexed)
        if (task.state == TaskState.completed)
          (
            index: index,
            task: task,
            status: _RiddleStatus.completed,
            session: null,
          )
        else if (task.id == active?.taskId)
          (
            index: index,
            task: task,
            status: _RiddleStatus.inProgress,
            session: active,
          )
        else if (paused[task.id] case final session?)
          (
            index: index,
            task: task,
            status: _RiddleStatus.paused,
            session: session,
          )
        else if (task.state == TaskState.arrived)
          (
            index: index,
            task: task,
            status: _RiddleStatus.arrived,
            session: null,
          )
        else
          (index: index, task: task, status: _RiddleStatus.todo, session: null),
    ];
    // List.sort is not stable, so the original index breaks ties.
    rows.sort(
      (a, b) => a.status.index != b.status.index
          ? a.status.index - b.status.index
          : a.index - b.index,
    );

    final done = rows.where((r) => r.status == _RiddleStatus.completed).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Row(
            children: [
              const Expanded(
                child: Text('Riddles', style: OpsType.titleMedium),
              ),
              Text(
                '$done/${rows.length} done',
                style: OpsType.bodySmall.copyWith(color: OpsColors.muted),
              ),
            ],
          ),
        ),
        if (rows.isEmpty)
          const GlowCard(
            color: OpsColors.glow,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Move into a zone to unlock riddles.',
                style: OpsType.bodyMedium,
              ),
            ),
          ),
        for (final row in rows)
          _RiddleRow(
            task: row.task,
            status: row.status,
            session: row.session,
            enabled: enabled,
          ),
      ],
    );
  }
}

class _RiddleRow extends StatelessWidget {
  const _RiddleRow({
    required this.task,
    required this.status,
    required this.session,
    required this.enabled,
  });

  final TaskView task;
  final _RiddleStatus status;
  final SessionInfo? session;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final gated =
        session == null &&
        status != _RiddleStatus.completed &&
        task.gateRequired &&
        !task.gatePassed;
    final elapsed = session == null
        ? ''
        : ' · ${formatElapsed(session!.elapsedSeconds)}';

    final tappable = enabled && status != _RiddleStatus.completed;

    return GlowCard(
      color: status.accent,
      child: ListTile(
        enabled: enabled,
        contentPadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        leading: IconTile(icon: status.icon, color: status.color),
        title: Text(
          task.displayName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: OpsType.titleSmall.copyWith(color: status.color),
        ),
        subtitle: Text(
          '${status.label}$elapsed',
          style: OpsType.bodySmall.copyWith(
            color: status.color.withValues(alpha: 0.75),
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (gated)
              const StatusPill(label: 'Gate', variant: StatusPillVariant.gate),
            if (tappable) Icon(Icons.chevron_right, color: status.accent),
          ],
        ),
        onTap: !tappable
            ? null
            : gated
            ? () => _openGate(context, task)
            : () => _openRiddle(context, task),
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
