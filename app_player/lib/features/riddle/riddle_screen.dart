import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/clock/server_clock.dart';
import '../../core/format.dart';
import '../../core/riddle_clock.dart';
import 'riddle_cubit.dart';
import 'riddle_repository.dart';

/// Extra data the home screen hands to the riddle route.
class RiddleRouteArgs {
  const RiddleRouteArgs({required this.riddleMd});

  final String riddleMd;
}

/// The locked riddle screen: a running clock, the passcode pause, the finish
/// claim QR, and the way back home.
class RiddleScreen extends StatefulWidget {
  const RiddleScreen({
    super.key,
    required this.taskId,
    required this.riddleMd,
    this.tickInterval = const Duration(seconds: 1),
  });

  final String taskId;
  final String riddleMd;

  /// The display ticker. Tests pass `null` to keep the screen static.
  final Duration? tickInterval;

  @override
  State<RiddleScreen> createState() => _RiddleScreenState();
}

class _RiddleScreenState extends State<RiddleScreen> {
  late final RiddleCubit _cubit;
  late final ServerClock _serverClock;
  DateTime? _baseTime;

  @override
  void initState() {
    super.initState();
    _serverClock = context.read<ServerClock>();
    _cubit = RiddleCubit(context.read<RiddleRepository>())..open(widget.taskId);
  }

  @override
  void dispose() {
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
              appBar: AppBar(title: const Text('Riddle')),
              body: switch (state) {
                RiddleActive(:final session) => _ActiveBody(
                  riddleMd: widget.riddleMd,
                  clock: RiddleClock(
                    baseElapsed: session.elapsedSeconds,
                    baseTime: _base,
                  ),
                  now: _serverClock.now,
                  tickInterval: widget.tickInterval,
                  onComplete: _cubit.complete,
                  onPause: _showPasscodeSheet,
                ),
                RiddleUnlockFailed(:final session, :final message) =>
                  _ActiveBody(
                    riddleMd: widget.riddleMd,
                    clock: RiddleClock(
                      baseElapsed: session.elapsedSeconds,
                      baseTime: _base,
                    ),
                    now: _serverClock.now,
                    tickInterval: widget.tickInterval,
                    error: message,
                    onComplete: _cubit.complete,
                    onPause: _showPasscodeSheet,
                  ),
                RiddleClaimReady(:final claim) => _ClaimBody(
                  code: claim.code,
                  qrPayload: claim.qrPayload,
                  elapsedSeconds: claim.elapsedSeconds,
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
    required this.clock,
    required this.now,
    required this.tickInterval,
    required this.onComplete,
    required this.onPause,
    this.error,
  });

  final String riddleMd;
  final RiddleClock clock;
  final DateTime Function() now;
  final Duration? tickInterval;
  final Future<void> Function() onComplete;
  final VoidCallback onPause;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Your riddle', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(riddleMd, style: theme.textTheme.titleLarge),
          ),
        ),
        const SizedBox(height: 20),
        Card(
          color: theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Icon(Icons.timer_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                Text('Elapsed', style: theme.textTheme.titleMedium),
                const Spacer(),
                _ElapsedDisplay(
                  clock: clock,
                  now: now,
                  interval: tickInterval,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ],
            ),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(
            error!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          'The clock runs until a volunteer pauses it with the event passcode.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: onComplete,
          icon: const Icon(Icons.qr_code_2),
          label: const Text('Complete task'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onPause,
          icon: const Icon(Icons.lock_outline),
          label: const Text('Pause with passcode'),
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
    required this.color,
  });

  final RiddleClock clock;
  final DateTime Function() now;
  final Duration? interval;
  final Color color;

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
      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
        color: widget.color,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _ClaimBody extends StatelessWidget {
  const _ClaimBody({
    required this.code,
    required this.qrPayload,
    required this.elapsedSeconds,
    required this.onCancel,
  });

  final String code;
  final String qrPayload;
  final int elapsedSeconds;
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
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: QrImageView(
              data: qrPayload,
              size: 240,
              backgroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          SelectableText(
            code,
            style: theme.textTheme.headlineSmall?.copyWith(
              letterSpacing: 6,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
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
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_open, size: 56, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text('Paused', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'The clock is stopped. You can leave the riddle now.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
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
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text('Task complete', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'Your time is locked in.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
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
            Text(message, textAlign: TextAlign.center),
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

  Future<void> _submit() async {
    final passcode = _controller.text.trim();
    if (passcode.isEmpty) {
      setState(() => _error = 'Enter the event passcode.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    await context.read<RiddleCubit>().unlock(passcode);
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Pause this riddle', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'A volunteer types the event passcode to stop the clock.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: true,
            enabled: !_submitting,
            decoration: InputDecoration(
              labelText: 'Event passcode',
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: const Text('Pause'),
          ),
        ],
      ),
    );
  }
}
