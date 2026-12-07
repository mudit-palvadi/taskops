import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'admin_csv_download.dart' as download;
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
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Slot ${event.currentSlot}',
                  key: const Key('phase_current_slot'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Resetting archives this slot and clears points, energy, '
                  'progress, claims, and lootbox claims. Teams, riddles, zones, '
                  'stations, and lootbox locations stay.',
                  style: theme.textTheme.bodySmall,
                ),
                if (state.notice != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    state.notice!,
                    key: const Key('phase_notice'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton.tonal(
                  key: const Key('phase_reset_slot'),
                  onPressed: state.busy || event.phase == 'lobby'
                      ? null
                      : () => _resetSlot(context, event),
                  child: const Text('Reset for next slot'),
                ),
                if (event.phase == 'lobby') ...[
                  const SizedBox(height: 4),
                  Text(
                    'Start the current slot before resetting.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 8),
                OutlinedButton(
                  key: const Key('phase_slot_archives'),
                  onPressed: state.busy ? null : () => _showArchives(context),
                  child: const Text('Slot archives'),
                ),
              ],
            ),
          ),
        ),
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

  Future<void> _resetSlot(BuildContext context, AdminEvent event) async {
    final input = await showDialog<_SlotResetInput>(
      context: context,
      builder: (_) => _SlotResetDialog(event: event),
    );
    if (input == null || !context.mounted) return;

    await context.read<AdminPhaseCubit>().resetSlot(
      startsAt: input.startsAt,
      startingEnergy: input.startingEnergy,
      confirm: input.confirm,
    );
  }

  Future<void> _showArchives(BuildContext context) async {
    final cubit = context.read<AdminPhaseCubit>();
    await showDialog<void>(
      context: context,
      builder: (_) => _SlotArchivesDialog(
        load: cubit.slotArchives,
        loadOne: cubit.slotArchive,
      ),
    );
  }
}

class _SlotResetInput {
  const _SlotResetInput({
    required this.startsAt,
    required this.startingEnergy,
    required this.confirm,
  });

  final DateTime startsAt;
  final int startingEnergy;
  final String confirm;
}

class _SlotResetDialog extends StatefulWidget {
  const _SlotResetDialog({required this.event});

  final AdminEvent event;

  @override
  State<_SlotResetDialog> createState() => _SlotResetDialogState();
}

class _SlotResetDialogState extends State<_SlotResetDialog> {
  late DateTime _startsAt = DateTime.now().add(const Duration(minutes: 5));
  final _energy = TextEditingController(text: '100');
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _energy.dispose();
    _confirm.dispose();
    super.dispose();
  }

  int? get _energyValue => int.tryParse(_energy.text.trim());

  bool get _valid {
    final energy = _energyValue;
    return energy != null &&
        energy >= 0 &&
        _confirm.text.trim() == widget.event.name;
  }

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _startsAt,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 60)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_startsAt),
    );
    if (time == null || !mounted) return;
    setState(() {
      _startsAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  void _submit() {
    final energy = _energyValue;
    if (!_valid || energy == null) return;
    Navigator.of(context).pop(
      _SlotResetInput(
        startsAt: _startsAt,
        startingEnergy: energy,
        confirm: _confirm.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text('Reset slot ${widget.event.currentSlot}?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'The current slot is archived, then every team returns to '
              '0 points with the starting energy you choose. Lootboxes return '
              'to their fixed locations.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Next slot starts: ${_formatDateTime(_startsAt)}',
                  ),
                ),
                TextButton(
                  key: const Key('slot_start_change'),
                  onPressed: _pickStart,
                  child: const Text('Change'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('slot_starting_energy'),
              controller: _energy,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Starting energy',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('slot_confirm_name'),
              controller: _confirm,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Type ${widget.event.name} to confirm',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('slot_reset_confirm'),
          onPressed: _valid ? _submit : null,
          child: const Text('Archive and reset'),
        ),
      ],
    );
  }
}

class _SlotArchivesDialog extends StatefulWidget {
  const _SlotArchivesDialog({required this.load, required this.loadOne});

  final Future<List<AdminSlotArchive>> Function() load;
  final Future<Map<String, dynamic>> Function(int slotNo) loadOne;

  @override
  State<_SlotArchivesDialog> createState() => _SlotArchivesDialogState();
}

class _SlotArchivesDialogState extends State<_SlotArchivesDialog> {
  late final Future<List<AdminSlotArchive>> _future = widget.load();
  int? _downloading;
  String? _error;

  Future<void> _download(AdminSlotArchive archive) async {
    setState(() {
      _downloading = archive.slotNo;
      _error = null;
    });
    try {
      final payload = await widget.loadOne(archive.slotNo);
      await download.saveJson(
        fileName: 'event-slot-${archive.slotNo}.json',
        json: payload,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _downloading = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Slot archives'),
      content: SizedBox(
        width: 520,
        child: FutureBuilder<List<AdminSlotArchive>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const SizedBox(
                height: 80,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return Text(snapshot.error.toString());
            }
            final archives = snapshot.data ?? const <AdminSlotArchive>[];
            if (archives.isEmpty) {
              return const Text('No slot archives yet.');
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _error!,
                      key: const Key('slot_archive_error'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final archive in archives)
                        ListTile(
                          title: Text('Slot ${archive.slotNo}'),
                          subtitle: Text(
                            'Archived ${_formatDateTime(archive.createdAt)}'
                            '${archive.startingEnergy == null ? '' : ' · starting energy ${archive.startingEnergy}'}',
                          ),
                          trailing: IconButton(
                            key: Key('slot_archive_download_${archive.slotNo}'),
                            tooltip: 'Download JSON',
                            onPressed: _downloading == null
                                ? () => _download(archive)
                                : null,
                            icon: _downloading == archive.slotNo
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.download),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

String _formatDateTime(DateTime? value) {
  if (value == null) return 'unknown';
  final local = value.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')} '
      '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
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
