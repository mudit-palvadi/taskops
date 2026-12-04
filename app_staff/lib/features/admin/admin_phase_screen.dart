import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'admin_phase_cubit.dart';
import 'admin_repository.dart';

class AdminPhaseScreen extends StatelessWidget {
  const AdminPhaseScreen({super.key, this.repository});

  final AdminRepository? repository;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final cubit = AdminPhaseCubit(
          repository ?? const SupabaseAdminRepository(),
        );
        cubit.load();
        return cubit;
      },
      child: const _AdminPhaseView(),
    );
  }
}

class _AdminPhaseView extends StatelessWidget {
  const _AdminPhaseView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Event phase')),
      body: SafeArea(
        child: BlocBuilder<AdminPhaseCubit, AdminPhaseState>(
          builder: (context, state) {
            return switch (state) {
              AdminPhaseLoading() => const Center(
                child: CircularProgressIndicator(),
              ),
              AdminPhaseUnavailable(:final message) => _Unavailable(
                message: message,
                onRetry: context.read<AdminPhaseCubit>().load,
              ),
              AdminPhaseReady() => _Ready(state: state),
            };
          },
        ),
      ),
    );
  }
}

class _Ready extends StatelessWidget {
  const _Ready({required this.state});

  final AdminPhaseReady state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final event = state.selected;
    if (event == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No events found.'),
            const SizedBox(height: 8),
            OutlinedButton(
              key: const Key('phase_refresh'),
              onPressed: context.read<AdminPhaseCubit>().load,
              child: const Text('Refresh'),
            ),
          ],
        ),
      );
    }

    final transitions = phaseTransitions[event.phase] ?? const <String>[];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<String>(
          key: const Key('admin_event'),
          initialValue: event.id,
          decoration: const InputDecoration(
            labelText: 'Event',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final item in state.events)
              DropdownMenuItem(value: item.id, child: Text(item.name)),
          ],
          onChanged: state.busy
              ? null
              : (value) {
                  if (value != null) {
                    context.read<AdminPhaseCubit>().select(value);
                  }
                },
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Current phase', style: theme.textTheme.bodySmall),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Chip(
                      key: const Key('current_phase'),
                      label: Text(phaseLabels[event.phase] ?? event.phase),
                    ),
                    if (state.busy) ...[
                      const SizedBox(width: 12),
                      const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ],
                  ],
                ),
                if (state.message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    state.message!,
                    key: const Key('phase_error'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      key: const Key('phase_reload'),
                      onPressed: state.busy
                          ? null
                          : context.read<AdminPhaseCubit>().load,
                      child: const Text('Refresh phases'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (transitions.isEmpty)
          Text(
            'This event has no further phase changes.',
            style: theme.textTheme.bodyMedium,
          )
        else
          for (final phase in transitions) ...[
            FilledButton(
              key: Key('phase_$phase'),
              onPressed: state.busy
                  ? null
                  : () => _confirm(context, event, phase),
              child: Text(phaseActionLabels[phase] ?? phase),
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 8),
        Text(
          'Phase changes are audited and broadcast to every team.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Future<void> _confirm(
    BuildContext context,
    AdminEvent event,
    String phase,
  ) async {
    final cubit = context.read<AdminPhaseCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Set ${event.name} to ${phaseLabels[phase] ?? phase}?'),
        content: const Text(
          'Teams receive this change immediately. Continue only when the '
          'event is ready.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await cubit.setPhase(phase);
    }
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              key: const Key('phase_error'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('phase_refresh'),
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
