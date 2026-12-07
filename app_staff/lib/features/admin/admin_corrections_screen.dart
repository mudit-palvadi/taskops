import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'admin_console_models.dart';
import 'admin_corrections_repository.dart';

class AdminCorrectionsScreen extends StatefulWidget {
  const AdminCorrectionsScreen({super.key, this.repository});

  final AdminCorrectionsRepository? repository;

  @override
  State<AdminCorrectionsScreen> createState() => _AdminCorrectionsScreenState();
}

class _AdminCorrectionsScreenState extends State<AdminCorrectionsScreen> {
  late final AdminCorrectionsRepository _repository =
      widget.repository ?? AdminCorrectionsRepository();
  final _delta = TextEditingController();
  final _reason = TextEditingController();
  final _energyDelta = TextEditingController();
  final _energyReason = TextEditingController();

  List<AdminEventSummary> _events = const [];
  List<AdminTeamSummary> _teams = const [];
  List<AdminCheckin> _checkins = const [];
  String? _eventId;
  String? _teamId;
  String? _error;
  String? _actionError;
  bool _loading = true;
  bool _busy = false;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _delta.dispose();
    _reason.dispose();
    _energyDelta.dispose();
    _energyReason.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final events = await _repository.events();
      if (!mounted) return;
      final selected = _eventId != null && events.any((e) => e.id == _eventId)
          ? _eventId
          : events.isEmpty
          ? null
          : events.first.id;
      setState(() {
        if (selected != _eventId) {
          _teams = const [];
          _checkins = const [];
          _teamId = null;
        }
        _events = events;
        _eventId = selected;
      });
      if (selected == null) {
        setState(() => _loading = false);
        return;
      }
      await _loadEvent(selected, showSpinner: false);
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'Could not load corrections. Check the connection and try again.';
      });
    }
  }

  Future<void> _loadEvent(String eventId, {bool showSpinner = true}) async {
    final generation = ++_loadGeneration;
    setState(() {
      if (showSpinner) _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _repository.teams(eventId),
        _repository.checkins(eventId),
      ]);
      if (!mounted || generation != _loadGeneration) return;
      final teams = results[0] as List<AdminTeamSummary>;
      setState(() {
        _teams = teams;
        _checkins = results[1] as List<AdminCheckin>;
        _teamId = teams.any((team) => team.id == _teamId)
            ? _teamId
            : teams.isEmpty
            ? null
            : teams.first.id;
        _loading = false;
      });
    } on AdminConsoleFailure catch (failure) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loading = false;
        _error = failure.message;
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loading = false;
        _error =
            'Could not load corrections. Check the connection and try again.';
      });
    }
  }

  Future<void> _selectEvent(String? eventId) async {
    if (eventId == null || eventId == _eventId) return;
    // Drop the previous event's teams and check-ins before the new request
    // starts; an action must never be applied to the wrong event.
    setState(() {
      _eventId = eventId;
      _teams = const [];
      _checkins = const [];
      _teamId = null;
      _actionError = null;
    });
    await _loadEvent(eventId);
  }

  Future<void> _applyCorrection() async {
    final eventId = _eventId;
    final teamId = _teamId;
    if (eventId == null || teamId == null || _busy || _loading) return;
    final delta = int.tryParse(_delta.text.trim());
    if (delta == null || delta == 0) {
      setState(() => _actionError = 'Enter a non-zero point change.');
      return;
    }
    if (_reason.text.trim().isEmpty) {
      setState(() => _actionError = 'Enter a reason.');
      return;
    }

    final teamName = _teams
        .where((team) => team.id == teamId)
        .map((team) => team.name)
        .firstOrNull;
    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      final result = await _repository.correctPoints(
        teamId: teamId,
        delta: delta,
        reason: _reason.text.trim(),
      );
      if (!mounted) return;
      _delta.clear();
      _reason.clear();
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${teamName ?? 'Team'} ${_signed(result.delta)} → '
            '${result.teamTotal} pts.',
          ),
        ),
      );
      await _loadEvent(eventId, showSpinner: false);
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _actionError = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _actionError = 'Could not apply the correction. Try again.';
      });
    }
  }

  Future<void> _applyEnergyCorrection() async {
    final eventId = _eventId;
    final teamId = _teamId;
    if (eventId == null || teamId == null || _busy || _loading) return;
    final delta = int.tryParse(_energyDelta.text.trim());
    if (delta == null || delta == 0) {
      setState(() => _actionError = 'Enter a non-zero energy change.');
      return;
    }
    if (_energyReason.text.trim().isEmpty) {
      setState(() => _actionError = 'Enter a reason.');
      return;
    }

    final teamName = _teams
        .where((team) => team.id == teamId)
        .map((team) => team.name)
        .firstOrNull;
    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      final result = await _repository.correctEnergy(
        teamId: teamId,
        delta: delta,
        reason: _energyReason.text.trim(),
      );
      if (!mounted) return;
      _energyDelta.clear();
      _energyReason.clear();
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${teamName ?? 'Team'} ${_signed(result.delta)} → '
            '${result.teamEnergy} energy.',
          ),
        ),
      );
      await _loadEvent(eventId, showSpinner: false);
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _actionError = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _actionError = 'Could not apply the energy correction. Try again.';
      });
    }
  }

  Future<void> _voidAward(AdminCheckin checkin) async {
    final eventId = _eventId;
    if (_busy || _loading) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => _VoidDialog(checkin: checkin),
    );
    if (reason == null || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      final result = await _repository.voidAward(
        checkinId: checkin.id,
        reason: reason,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.changed
                ? 'Voided ${result.delta.abs()} pts'
                      '${result.energyDelta != 0 ? ' and ${result.energyDelta.abs()} energy' : ''} '
                      'from ${checkin.teamName}.'
                : 'That award was already voided.',
          ),
        ),
      );
      if (eventId != null) {
        await _loadEvent(eventId, showSpinner: false);
      }
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _actionError = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _actionError = 'Could not void that award. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final team = _teams.where((team) => team.id == _teamId).firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Corrections'),
        actions: [
          IconButton(
            key: const Key('corrections_refresh'),
            tooltip: 'Refresh',
            onPressed: _loading || _busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading && _events.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : _error != null && _events.isEmpty
            ? _ErrorState(message: _error!, onRetry: _load)
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_events.isEmpty)
                    const Text('No events found.')
                  else
                    DropdownButtonFormField<String>(
                      key: const Key('corrections_event'),
                      initialValue: _eventId,
                      decoration: const InputDecoration(
                        labelText: 'Event',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final event in _events)
                          DropdownMenuItem(
                            value: event.id,
                            child: Text(event.name),
                          ),
                      ],
                      onChanged: _busy ? null : _selectEvent,
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _InlineError(
                      key: const Key('corrections_error'),
                      message: _error!,
                    ),
                  ],
                  if (_actionError != null) ...[
                    const SizedBox(height: 12),
                    _InlineError(
                      key: const Key('corrections_action_error'),
                      message: _actionError!,
                    ),
                  ],
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Adjust team points',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            key: const Key('corrections_team'),
                            initialValue: _teamId,
                            decoration: const InputDecoration(
                              labelText: 'Team',
                            ),
                            items: [
                              for (final entry in _teams)
                                DropdownMenuItem(
                                  value: entry.id,
                                  child: Text(
                                    '${entry.name} · ${entry.points} pts',
                                  ),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (value) => setState(() => _teamId = value),
                          ),
                          if (team != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Current total: ${team.points} pts · '
                              '${team.energy} energy',
                              key: const Key('corrections_team_total'),
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('corrections_delta'),
                            controller: _delta,
                            enabled: !_busy,
                            keyboardType: const TextInputType.numberWithOptions(
                              signed: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'^-?\d*$'),
                              ),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Point change',
                              helperText:
                                  'Use a negative number to subtract points.',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('corrections_reason'),
                            controller: _reason,
                            enabled: !_busy,
                            decoration: const InputDecoration(
                              labelText: 'Reason',
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            key: const Key('corrections_apply'),
                            onPressed: _busy || _loading || _teamId == null
                                ? null
                                : _applyCorrection,
                            child: const Text('Apply correction'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Adjust team energy',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            team == null
                                ? 'Select a team above.'
                                : '${team.name} · ${team.energy} energy',
                            key: const Key('corrections_energy_team_total'),
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('corrections_energy_delta'),
                            controller: _energyDelta,
                            enabled: !_busy,
                            keyboardType: const TextInputType.numberWithOptions(
                              signed: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'^-?\d*$'),
                              ),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Energy change',
                              helperText:
                                  'Use a negative number to subtract energy.',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('corrections_energy_reason'),
                            controller: _energyReason,
                            enabled: !_busy,
                            decoration: const InputDecoration(
                              labelText: 'Reason',
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            key: const Key('corrections_energy_apply'),
                            onPressed: _busy || _loading || _teamId == null
                                ? null
                                : _applyEnergyCorrection,
                            child: const Text('Apply energy correction'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('Check-ins', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (_checkins.isEmpty)
                    const Text('No check-ins for this event.')
                  else
                    for (final checkin in _checkins)
                      _CheckinCard(
                        checkin: checkin,
                        busy: _busy || _loading,
                        onVoid: () => _voidAward(checkin),
                      ),
                ],
              ),
      ),
    );
  }
}

class _CheckinCard extends StatelessWidget {
  const _CheckinCard({
    required this.checkin,
    required this.busy,
    required this.onVoid,
  });

  final AdminCheckin checkin;
  final bool busy;
  final VoidCallback onVoid;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = checkin.createdAt?.toLocal();
    final stamp = time == null
        ? 'unknown time'
        : '${time.hour.toString().padLeft(2, '0')}:'
              '${time.minute.toString().padLeft(2, '0')}';

    return Card(
      key: Key('checkin_${checkin.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text('${checkin.teamName} · ${checkin.stationName}'),
        subtitle: Text(
          '${checkin.taskSummary}\n'
          '$stamp · ${_duration(checkin.elapsedSeconds)} · '
          'quality ${checkin.quality} · +${checkin.total} pts · '
          '+${checkin.energyAwarded} energy',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
        isThreeLine: true,
        trailing: checkin.voided
            ? const Chip(
                key: Key('checkin_voided'),
                label: Text('Voided'),
                visualDensity: VisualDensity.compact,
              )
            : TextButton(
                key: Key('checkin_void_${checkin.id}'),
                onPressed: busy ? null : onVoid,
                child: const Text('Void'),
              ),
      ),
    );
  }
}

class _VoidDialog extends StatefulWidget {
  const _VoidDialog({required this.checkin});

  final AdminCheckin checkin;

  @override
  State<_VoidDialog> createState() => _VoidDialogState();
}

class _VoidDialogState extends State<_VoidDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Void ${widget.checkin.teamName}\'s award?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'This removes ${widget.checkin.total} pts'
            '${widget.checkin.energyAwarded > 0 ? ' and ${widget.checkin.energyAwarded} energy' : ''} '
            'from ${widget.checkin.teamName}. The check-in stays in the audit '
            'log.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('checkin_void_reason'),
            controller: _reason,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Reason'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Back'),
        ),
        FilledButton(
          key: const Key('checkin_void_submit'),
          onPressed: () {
            final reason = _reason.text.trim();
            if (reason.isEmpty) return;
            Navigator.of(context).pop(reason);
          },
          child: const Text('Void award'),
        ),
      ],
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: TextStyle(color: theme.colorScheme.onErrorContainer),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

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
              key: const Key('corrections_error'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('corrections_retry'),
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

String _duration(int seconds) {
  final minutes = seconds ~/ 60;
  final rest = seconds % 60;
  return '${minutes}m ${rest.toString().padLeft(2, '0')}s';
}

String _signed(int value) => value > 0 ? '+$value' : '$value';
