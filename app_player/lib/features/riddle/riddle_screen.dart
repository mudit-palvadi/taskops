import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/clock/server_clock.dart';
import '../../core/format.dart';
import '../../core/ids.dart';
import '../../core/position/arrival_events.dart';
import '../../core/realtime/snapshot_events.dart';
import '../../core/riddle_clock.dart';
import '../../domain/game_snapshot.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets/arcade_button.dart';
import '../../ui/widgets/console_panel.dart';
import '../../ui/widgets/section_header.dart';
import '../../ui/widgets/status_pill.dart';
import '../home/snapshot_repository.dart';
import '../shop/shop_repository.dart';
import 'riddle_cubit.dart';
import 'riddle_repository.dart';

/// Extra data the home screen hands to the riddle route.
class RiddleRouteArgs {
  const RiddleRouteArgs({
    required this.riddleMd,
    this.arrived = false,
    this.lat,
    this.lng,
    this.eventId,
    this.teamId,
    this.phase,
  });

  final String riddleMd;
  final bool arrived;
  final double? lat;
  final double? lng;
  final String? eventId;
  final String? teamId;
  final String? phase;
}

/// The locked riddle screen: a running clock, the passcode pause, the finish
/// claim QR, and the way back home.
class RiddleScreen extends StatefulWidget {
  const RiddleScreen({
    super.key,
    required this.taskId,
    required this.riddleMd,
    this.arrived = false,
    this.lat,
    this.lng,
    this.eventId,
    this.teamId,
    this.phase,
    this.tickInterval = const Duration(seconds: 1),
  });

  final String taskId;
  final String riddleMd;
  final bool arrived;
  final double? lat;
  final double? lng;
  final String? eventId;
  final String? teamId;
  final String? phase;

  /// The display ticker. Tests pass `null` to keep the screen static.
  final Duration? tickInterval;

  @override
  State<RiddleScreen> createState() => _RiddleScreenState();
}

class _RiddleScreenState extends State<RiddleScreen> {
  late final RiddleCubit _cubit;
  late final ServerClock _serverClock;
  late final ArrivalEvents _arrivals;
  late final SnapshotRepository _snapshots;
  late final SnapshotEvents _events;
  late final ShopRepository _shop;
  StreamSubscription<String>? _arrivalSubscription;
  StreamSubscription<void>? _eventSubscription;
  DateTime? _baseTime;
  late bool _arrived;
  double? _lat;
  double? _lng;
  String? _blockedMessage;
  HintResult? _hint;
  bool _hintBusy = false;

  @override
  void initState() {
    super.initState();
    _serverClock = context.read<ServerClock>();
    _arrivals = context.read<ArrivalEvents>();
    _snapshots = context.read<SnapshotRepository>();
    _events = context.read<SnapshotEvents>();
    _shop = context.read<ShopRepository>();
    _arrived = widget.arrived;
    _lat = widget.lat;
    _lng = widget.lng;
    _blockedMessage = _messageForPhase(widget.phase);

    _arrivalSubscription = _arrivals.arrivals.listen(_onArrival);
    if (_arrivals.hasArrived(widget.taskId)) {
      _arrived = true;
      if (_lat == null || _lng == null) {
        unawaited(_loadCoordinates());
      }
    }

    final eventId = widget.eventId;
    final teamId = widget.teamId;
    if (eventId != null && teamId != null) {
      _eventSubscription = _events
          .watch(eventId: eventId, teamId: teamId)
          .listen((_) => unawaited(_refreshEventState()));
    }

    _cubit = RiddleCubit(context.read<RiddleRepository>())..open(widget.taskId);
  }

  void _onArrival(String taskId) {
    if (taskId != widget.taskId) return;
    if (!_arrived) {
      setState(() => _arrived = true);
    }
    if (_lat == null || _lng == null) {
      unawaited(_loadCoordinates());
    }
  }

  Future<void> _loadCoordinates() async {
    try {
      final snapshot = await _snapshots.fetch();
      final task = snapshot.taskById(widget.taskId);
      if (!mounted || task == null) return;
      if (task.lat == null || task.lng == null) return;
      setState(() {
        _lat = task.lat;
        _lng = task.lng;
      });
    } catch (_) {
      // The banner is already visible; coordinates follow on the next snapshot.
    }
  }

  Future<void> _refreshEventState() async {
    try {
      final snapshot = await _snapshots.fetch();
      if (!mounted) return;
      final task = snapshot.taskById(widget.taskId);
      if (task != null &&
          task.state == TaskState.completed &&
          _cubit.state is RiddleClaimReady) {
        _cubit.markScored();
      }
      setState(() {
        _blockedMessage = _messageForPhase(snapshot.event.phase);
        if (task != null && task.state == TaskState.arrived) {
          _arrived = true;
          _lat = task.lat ?? _lat;
          _lng = task.lng ?? _lng;
        }
      });
    } catch (_) {
      // Keep the current state; the next event retries.
    }
  }

  @override
  void dispose() {
    unawaited(_arrivalSubscription?.cancel());
    unawaited(_eventSubscription?.cancel());
    _cubit.close();
    super.dispose();
  }

  DateTime get _base {
    return _baseTime ??= _serverClock.now();
  }

  Future<void> _showPasscodeSheet() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: OpsColors.panel,
      builder: (_) =>
          BlocProvider.value(value: _cubit, child: const _PasscodeSheet()),
    );
  }

  Future<void> _cancelClaim() async {
    await _cubit.cancelClaim();
    if (!mounted) return;
    if (_cubit.state is RiddleFinished) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _showHintSheet() async {
    if (_hintBusy) return;
    setState(() => _hintBusy = true);

    GameSnapshot snapshot;
    try {
      snapshot = await _snapshots.fetch();
    } on SnapshotFailure catch (error) {
      if (!mounted) return;
      setState(() => _hintBusy = false);
      _toast(error.message);
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() => _hintBusy = false);
      _toast('Could not check the hint price. Try again.');
      return;
    }

    if (!mounted) return;
    setState(() => _hintBusy = false);

    final result = await showModalBottomSheet<HintResult>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: OpsColors.panel,
      builder: (_) => _HintSheet(
        energy: snapshot.team.energy,
        cost: _hintCost(snapshot),
        owned: _hintCount(snapshot),
        taskId: widget.taskId,
        repository: _shop,
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _hint = result);
  }

  int? _hintCost(GameSnapshot snapshot) {
    for (final item in snapshot.shop.items) {
      if (item.code == 'hint') return item.cost;
    }
    return null;
  }

  int _hintCount(GameSnapshot snapshot) {
    for (final item in snapshot.shop.owned) {
      if (item.code == 'hint') return item.qty;
    }
    return 0;
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _cubit,
      child: BlocConsumer<RiddleCubit, RiddleState>(
        listener: (context, state) {
          if (state is RiddleActive) {
            _baseTime ??= _serverClock.now();
          }
        },
        builder: (context, state) {
          final canPop =
              state is RiddleUnlocked ||
              state is RiddleFinished ||
              state is RiddleError;

          final activeSession = switch (state) {
            RiddleActive(:final session) => session,
            RiddleUnlockFailed(:final session) => session,
            _ => null,
          };

          return PopScope(
            canPop: canPop,
            onPopInvokedWithResult: (didPop, result) async {
              if (didPop) return;
              final current = _cubit.state;
              if (current is RiddleClaimReady) {
                await _cancelClaim();
              } else if (current is RiddleActive ||
                  current is RiddleUnlockFailed) {
                await _showPasscodeSheet();
              }
            },
            child: Scaffold(
              appBar: AppBar(
                title: const Text('Riddle'),
                actions: activeSession == null
                    ? null
                    : [
                        Padding(
                          padding: const EdgeInsets.only(right: 16),
                          child: Center(
                            child: _ElapsedDisplay(
                              clock: RiddleClock(
                                baseElapsed: activeSession.elapsedSeconds,
                                baseTime: _base,
                              ),
                              now: _serverClock.now,
                              interval: widget.tickInterval,
                            ),
                          ),
                        ),
                      ],
              ),
              body: switch (state) {
                RiddleActive() => _ActiveBody(
                  riddleMd: widget.riddleMd,
                  arrived: _arrived,
                  lat: _lat,
                  lng: _lng,
                  blockedMessage: _blockedMessage,
                  hint: _hint,
                  hintBusy: _hintBusy,
                  onHint: _showHintSheet,
                  onComplete: _cubit.complete,
                  onPause: _showPasscodeSheet,
                ),
                RiddleUnlockFailed(:final message) => _ActiveBody(
                  riddleMd: widget.riddleMd,
                  arrived: _arrived,
                  lat: _lat,
                  lng: _lng,
                  blockedMessage: _blockedMessage,
                  error: message,
                  hint: _hint,
                  hintBusy: _hintBusy,
                  onHint: _showHintSheet,
                  onComplete: _cubit.complete,
                  onPause: _showPasscodeSheet,
                ),
                RiddleClaimReady(:final claim) => _ClaimBody(
                  code: claim.code,
                  qrPayload: claim.qrPayload,
                  elapsedSeconds: claim.elapsedSeconds,
                  teamName: _snapshots.latestCached?.team.name,
                  riddleMd: widget.riddleMd,
                  onCancel: _cancelClaim,
                ),
                RiddleUnlocked() => _UnlockedBody(
                  onDone: () => Navigator.of(context).pop(true),
                ),
                RiddleFinished() => _FinishedBody(
                  onDone: () => Navigator.of(context).pop(true),
                ),
                RiddleError(:final message) => _ErrorBody(
                  message: message,
                  onRetry: () => _cubit.open(widget.taskId),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          );
        },
      ),
    );
  }
}

class _ActiveBody extends StatelessWidget {
  const _ActiveBody({
    required this.riddleMd,
    required this.arrived,
    required this.lat,
    required this.lng,
    required this.blockedMessage,
    required this.hint,
    required this.hintBusy,
    required this.onHint,
    required this.onComplete,
    required this.onPause,
    this.error,
  });

  final String riddleMd;
  final bool arrived;
  final double? lat;
  final double? lng;
  final String? blockedMessage;
  final HintResult? hint;
  final bool hintBusy;
  final VoidCallback onHint;
  final Future<void> Function() onComplete;
  final VoidCallback onPause;
  final String? error;

  String? get _coordinates {
    if (lat == null || lng == null) return null;
    return '${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final coordinates = _coordinates;
    final arrivedSurface = Color.alphaBlend(
      OpsColors.lime.withValues(alpha: 0.14),
      OpsColors.panel,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
      children: [
        SectionHeader(
          title: 'Your riddle',
          trailing: hint == null
              ? TextButton.icon(
                  key: const ValueKey('riddle-hint'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: hintBusy ? null : onHint,
                  icon: hintBusy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.lightbulb_outline, size: 18),
                  label: const Text('Hint'),
                )
              : const StatusPill(
                  label: 'Hint shown',
                  variant: StatusPillVariant.cleared,
                ),
        ),
        const SizedBox(height: 12),
        ConsolePanel(
          accent: OpsColors.cyan,
          child: Text(
            riddleMd,
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
          ),
        ),
        if (hint != null) ...[
          const SizedBox(height: 12),
          _HintCard(hint: hint!),
        ],
        if (arrived) ...[
          const SizedBox(height: 12),
          ConsolePanel(
            backgroundColor: arrivedSurface,
            accent: OpsColors.lime,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.place, color: OpsColors.lime),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("You're here", style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        coordinates == null
                            ? 'Find the volunteer.'
                            : '$coordinates · Find the volunteer.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        if (blockedMessage != null) ...[
          const SizedBox(height: 12),
          ConsolePanel(
            backgroundColor: OpsColors.redDim,
            accent: OpsColors.red,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: OpsColors.redText,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    blockedMessage!,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(
            error!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: OpsColors.redText,
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          'Timer keeps running. Ask staff to pause.',
          style: theme.textTheme.bodySmall?.copyWith(color: OpsColors.muted),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: ArcadeButton(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: OpsColors.lime,
                    foregroundColor: OpsColors.outline,
                    disabledBackgroundColor: OpsColors.disabled,
                    disabledForegroundColor: OpsColors.disabledText,
                    side: const BorderSide(
                      color: OpsColors.outline,
                      width: OpsRadii.outlineWidth,
                    ),
                  ),
                  onPressed: blockedMessage == null ? onComplete : null,
                  icon: const Icon(Icons.qr_code_2),
                  label: const Text('Complete task'),
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox.square(
              dimension: 52,
              child: Tooltip(
                message: 'Map',
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size.square(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(OpsRadii.button),
                    ),
                  ),
                  onPressed: () => context.push('/map?locked=1'),
                  child: const Icon(Icons.map_outlined),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onPause,
          icon: const Icon(Icons.lock_outline),
          label: const Text('Leave or pause'),
        ),
      ],
    );
  }
}

class _ElapsedDisplay extends StatefulWidget {
  const _ElapsedDisplay({
    required this.clock,
    required this.now,
    required this.interval,
  });

  final RiddleClock clock;
  final DateTime Function() now;
  final Duration? interval;

  @override
  State<_ElapsedDisplay> createState() => _ElapsedDisplayState();
}

class _ElapsedDisplayState extends State<_ElapsedDisplay> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final interval = widget.interval;
    if (interval != null) {
      _timer = Timer.periodic(interval, (_) => setState(() {}));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      formatElapsed(widget.clock.elapsedAt(widget.now())),
      style: OpsType.timer.copyWith(fontSize: 22, letterSpacing: 0.5),
    );
  }
}

class _ClaimBody extends StatelessWidget {
  const _ClaimBody({
    required this.code,
    required this.qrPayload,
    required this.elapsedSeconds,
    required this.teamName,
    required this.riddleMd,
    required this.onCancel,
  });

  final String code;
  final String qrPayload;
  final int elapsedSeconds;
  final String? teamName;
  final String riddleMd;
  final Future<void> Function() onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text('Show this to a volunteer', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'They scan it and enter your task points.',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ConsolePanel(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (teamName != null && teamName!.isNotEmpty)
                  Text(
                    'Team $teamName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                if (teamName != null && teamName!.isNotEmpty)
                  const SizedBox(height: 4),
                Text(
                  riddleMd,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: OpsColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(OpsRadii.button),
              border: Border.all(
                color: OpsColors.outline,
                width: OpsRadii.outlineWidth,
              ),
              boxShadow: OpsShadows.hard,
            ),
            child: QrImageView(
              data: qrPayload,
              size: 240,
              backgroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          SelectableText(code, style: OpsType.code),
          const SizedBox(height: 8),
          Text(
            'Time ${formatElapsed(elapsedSeconds)}',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          Text(
            'Leaving this screen cancels the code. The clock keeps running.',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: onCancel,
            child: const Text('Cancel and return'),
          ),
        ],
      ),
    );
  }
}

class _UnlockedBody extends StatelessWidget {
  const _UnlockedBody({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_open, size: 64, color: OpsColors.cyan),
            const SizedBox(height: 16),
            Text('Paused', style: OpsType.headlineMedium),
            const SizedBox(height: 8),
            Text(
              'The clock is stopped. You can leave the riddle now.',
              textAlign: TextAlign.center,
              style: OpsType.bodyLarge,
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: onDone, child: const Text('Back to home')),
          ],
        ),
      ),
    );
  }
}

class _FinishedBody extends StatelessWidget {
  const _FinishedBody({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.check_circle_outline,
              size: 64,
              color: OpsColors.lime,
            ),
            const SizedBox(height: 16),
            Text('Task complete', style: OpsType.headlineMedium),
            const SizedBox(height: 8),
            Text(
              'The volunteer scored your task. Check your points on the home '
              'screen.',
              textAlign: TextAlign.center,
              style: OpsType.bodyLarge,
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: onDone, child: const Text('Back to home')),
          ],
        ),
      ),
    );
  }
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
            const Icon(Icons.error_outline, size: 64, color: OpsColors.redText),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: OpsType.bodyLarge,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

class _PasscodeSheet extends StatefulWidget {
  const _PasscodeSheet();

  @override
  State<_PasscodeSheet> createState() => _PasscodeSheetState();
}

class _PasscodeSheetState extends State<_PasscodeSheet> {
  final _controller = TextEditingController();
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool leave}) async {
    final passcode = _controller.text.trim();
    if (passcode.isEmpty) {
      setState(() => _error = 'Enter the volunteer passcode.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final cubit = context.read<RiddleCubit>();
    if (leave) {
      await cubit.exit(passcode);
    } else {
      await cubit.unlock(passcode);
    }
    if (!mounted) return;

    final state = context.read<RiddleCubit>().state;
    if (state is RiddleUnlocked) {
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _submitting = false;
      _error = state is RiddleUnlockFailed ? state.message : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: 24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Leave this riddle', style: OpsType.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'Any volunteer can type their passcode to stop the clock and let '
              'you try another riddle.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: OpsColors.muted,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              autofocus: true,
              obscureText: true,
              enabled: !_submitting,
              decoration: InputDecoration(
                labelText: 'Volunteer passcode',
                errorText: _error,
              ),
              onSubmitted: (_) => _submit(leave: true),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _submitting ? null : () => _submit(leave: true),
              child: const Text('Leave riddle'),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _submitting ? null : () => _submit(leave: false),
              child: const Text('Pause with station volunteer'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({required this.hint});

  final HintResult hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ConsolePanel(
      backgroundColor: OpsColors.yellowDim,
      accent: OpsColors.gold,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lightbulb, color: OpsColors.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hint.alreadyUsed ? 'Hint already used' : 'Your hint',
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
          if (hint.alreadyUsed) ...[
            const SizedBox(height: 4),
            Text(
              'You already used a hint on this task.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: OpsColors.muted,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(hint.hint, style: theme.textTheme.bodyLarge),
        ],
      ),
    );
  }
}

class _HintSheet extends StatefulWidget {
  const _HintSheet({
    required this.energy,
    required this.cost,
    required this.owned,
    required this.taskId,
    required this.repository,
  });

  final int energy;
  final int? cost;
  final int owned;
  final String taskId;
  final ShopRepository repository;

  @override
  State<_HintSheet> createState() => _HintSheetState();
}

class _HintSheetState extends State<_HintSheet> {
  // One purchase key and one use key per hint attempt. Retries reuse both so a
  // lost response cannot buy or consume a second hint.
  late final String _purchaseKey;
  late final String _useKey;
  bool _submitting = false;
  bool _bought = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _purchaseKey = newIdempotencyKey();
    _useKey = newIdempotencyKey();
  }

  bool get _needsPurchase => widget.owned <= 0 && !_bought;

  bool get _unavailable => _needsPurchase && widget.cost == null;

  bool get _insufficient =>
      _needsPurchase && widget.cost != null && widget.energy < widget.cost!;

  Future<void> _confirm() async {
    if (_submitting || _unavailable || _insufficient) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      HintResult result;
      try {
        // Try an owned hint first. The server returns an existing hint for
        // this task before checking stock, so this also avoids buying one
        // when the clue was already unlocked.
        result = await widget.repository.useHint(
          widget.taskId,
          idempotencyKey: _useKey,
        );
      } on ShopFailure catch (error) {
        if (error.code != 'item_not_owned' || !_needsPurchase) rethrow;
        await widget.repository.purchase('hint', idempotencyKey: _purchaseKey);
        _bought = true;
        result = await widget.repository.useHint(
          widget.taskId,
          idempotencyKey: _useKey,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on ShopFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Could not get a hint. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cost = widget.cost;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: OpsColors.yellowDim,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.lightbulb_outline,
                    color: OpsColors.gold,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Use a hint?', style: OpsType.headlineSmall),
                      const SizedBox(height: 2),
                      Text(
                        'An extra clue for this riddle. The clock keeps running.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: OpsColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _HintSummaryRow(
              label: 'Hint cost',
              value: cost == null ? 'Not priced' : '$cost energy',
            ),
            const SizedBox(height: 8),
            _HintSummaryRow(
              label: 'Your energy',
              value: '${widget.energy} energy',
            ),
            const SizedBox(height: 8),
            _HintSummaryRow(label: 'You own', value: '${widget.owned}'),
            const SizedBox(height: 16),
            Text(
              widget.owned > 0
                  ? 'One of your hints will be used. Nothing is bought.'
                  : 'This buys a hint and uses it straight away.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: OpsColors.muted,
              ),
            ),
            if (_unavailable) ...[
              const SizedBox(height: 12),
              Text(
                'Hints are not priced yet.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: OpsColors.redText,
                ),
              ),
            ],
            if (_insufficient) ...[
              const SizedBox(height: 12),
              Text(
                'You need ${cost! - widget.energy} more energy.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: OpsColors.redText,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: OpsColors.redText,
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              key: const ValueKey('riddle-hint-confirm'),
              onPressed: _submitting || _unavailable || _insufficient
                  ? null
                  : _confirm,
              child: _submitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      _unavailable
                          ? 'Not available'
                          : _needsPurchase
                          ? 'Buy and use hint'
                          : 'Use hint',
                    ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _submitting ? null : () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HintSummaryRow extends StatelessWidget {
  const _HintSummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(color: OpsColors.muted),
        ),
        const Spacer(),
        Text(
          value,
          style: OpsType.code.copyWith(fontSize: 14, letterSpacing: 0.5),
        ),
      ],
    );
  }
}

String? _messageForPhase(String? phase) {
  if (phase == null || phase == 'live' || phase == 'rush') return null;
  if (phase == 'paused') {
    return 'The event is paused. You cannot complete this task right now.';
  }
  return 'The event is closed. You can no longer complete this task.';
}
