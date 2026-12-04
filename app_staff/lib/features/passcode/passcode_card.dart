import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'passcode_cubit.dart';
import 'passcode_events.dart';
import 'passcode_models.dart';
import 'passcode_repository.dart';

class PasscodeCard extends StatefulWidget {
  const PasscodeCard({
    super.key,
    this.repository,
    this.events,
    this.canRotate = false,
    this.enableTicker = true,
  });

  final PasscodeRepository? repository;
  final PasscodeEvents? events;
  final bool canRotate;
  final bool enableTicker;

  @override
  State<PasscodeCard> createState() => _PasscodeCardState();
}

class _PasscodeCardState extends State<PasscodeCard>
    with WidgetsBindingObserver {
  late final PasscodeCubit _cubit = PasscodeCubit(
    widget.repository ?? const SupabasePasscodeRepository(),
    ticker: widget.enableTicker,
    events:
        widget.events ??
        (widget.repository == null ? SupabasePasscodeEvents() : null),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_cubit.load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_cubit.refresh());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cubit.close();
    super.dispose();
  }

  Future<void> _rotate() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rotate every staff passcode?'),
        content: const Text(
          'This invalidates the code currently shown to every volunteer and '
          'admin. Use it only if a code leaked.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Rotate now'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _cubit.rotate();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PasscodeCubit, PasscodeState>(
      bloc: _cubit,
      builder: (context, state) {
        return Card(
          key: const Key('staff_passcode_card'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: switch (state) {
              PasscodeLoading() => const _LoadingBody(),
              PasscodeUnavailable(:final message) => _UnavailableBody(
                message: message,
                onRetry: _cubit.load,
              ),
              PasscodeReady(:final passcode, :final remaining) => _ReadyBody(
                passcode: passcode,
                remaining: remaining,
                canRotate: widget.canRotate,
                onRefresh: _cubit.load,
                onRotate: _rotate,
              ),
            },
          ),
        );
      },
    );
  }
}

class _ReadyBody extends StatelessWidget {
  const _ReadyBody({
    required this.passcode,
    required this.remaining,
    required this.canRotate,
    required this.onRefresh,
    required this.onRotate,
  });

  final StaffPasscode passcode;
  final Duration remaining;
  final bool canRotate;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onRotate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.password_outlined, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Your staff passcode',
                style: theme.textTheme.titleMedium,
              ),
            ),
            IconButton(
              key: const Key('passcode_refresh'),
              tooltip: 'Refresh passcode',
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (passcode.eventName.isNotEmpty)
          Text(passcode.eventName, style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        SelectableText(
          passcode.code,
          key: const Key('passcode_code'),
          style: theme.textTheme.displaySmall?.copyWith(
            letterSpacing: 8,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Expires in ${_format(remaining)}',
          key: const Key('passcode_countdown'),
          style: theme.textTheme.bodyMedium,
        ),
        if (canRotate) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('passcode_rotate'),
            onPressed: onRotate,
            icon: const Icon(Icons.autorenew),
            label: const Text('Force rotation'),
          ),
        ],
      ],
    );
  }
}

class _LoadingBody extends StatelessWidget {
  const _LoadingBody();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        SizedBox(width: 12),
        Text('Loading your passcode…'),
      ],
    );
  }
}

class _UnavailableBody extends StatelessWidget {
  const _UnavailableBody({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.password_outlined,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Text('Your staff passcode', style: theme.textTheme.titleMedium),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          message,
          key: const Key('passcode_unavailable'),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('passcode_retry'),
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text('Try again'),
        ),
      ],
    );
  }
}

String _format(Duration remaining) {
  final seconds = remaining.inSeconds;
  final minutes = seconds ~/ 60;
  final rest = seconds % 60;
  return '${minutes.toString().padLeft(2, '0')}:'
      '${rest.toString().padLeft(2, '0')}';
}
