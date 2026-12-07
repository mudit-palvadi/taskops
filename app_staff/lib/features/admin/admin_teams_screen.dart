import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'admin_console_models.dart';
import 'admin_teams_repository.dart';

class AdminTeamsScreen extends StatefulWidget {
  const AdminTeamsScreen({super.key, this.repository});

  final AdminTeamsRepository? repository;

  @override
  State<AdminTeamsScreen> createState() => _AdminTeamsScreenState();
}

class _AdminTeamsScreenState extends State<AdminTeamsScreen> {
  late final AdminTeamsRepository _repository =
      widget.repository ?? AdminTeamsRepository();

  List<AdminEventSummary> _events = const [];
  List<AdminTeamSummary> _teams = const [];
  String? _eventId;
  String? _error;
  String? _actionError;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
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
        _events = events;
        _eventId = selected;
      });
      if (selected != null) {
        await _loadTeams(selected, showSpinner: false);
      } else {
        setState(() => _loading = false);
      }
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
        _error = 'Could not load teams. Check the connection and try again.';
      });
    }
  }

  Future<void> _loadTeams(String eventId, {bool showSpinner = true}) async {
    setState(() {
      if (showSpinner) _loading = true;
      _actionError = null;
    });
    try {
      final teams = await _repository.teams(eventId);
      if (!mounted) return;
      setState(() {
        _teams = teams;
        _loading = false;
      });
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
        _error = 'Could not load teams. Check the connection and try again.';
      });
    }
  }

  Future<void> _selectEvent(String? eventId) async {
    if (eventId == null || eventId == _eventId) return;
    setState(() => _eventId = eventId);
    await _loadTeams(eventId);
  }

  Future<void> _createTeam() async {
    final eventId = _eventId;
    if (eventId == null || _busy) return;
    final draft = await showDialog<_TeamDraft>(
      context: context,
      builder: (context) => const _TeamDialog(),
    );
    if (draft == null || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      final team = await _repository.createTeam(
        eventId: eventId,
        name: draft.name,
        password: draft.password,
        color: draft.color,
      );
      if (!mounted) return;
      await _loadTeams(eventId, showSpinner: false);
      if (!mounted) return;
      await _showPassword(
        title: 'Team created',
        subtitle: '${team.name} · ${team.loginName}',
        password: draft.password,
      );
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not create the team. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetTeamState(AdminTeamSummary team) async {
    if (_busy) return;
    final input = await showDialog<_TeamStateResetInput>(
      context: context,
      builder: (context) => _TeamStateResetDialog(teamName: team.name),
    );
    if (input == null || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      final result = await _repository.resetTeamState(
        teamId: team.id,
        startingEnergy: input.startingEnergy,
        confirm: input.confirm,
      );
      if (!mounted) return;
      await _loadTeams(_eventId!, showSpinner: false);
      if (!mounted) return;
      final released = result['lootboxes_released'];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${team.name} reset to ${input.startingEnergy} energy'
            '${released is num && released > 0 ? '; $released lootbox(es) released' : ''}.',
          ),
        ),
      );
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not reset the team. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editTeam(AdminTeamSummary team) async {
    if (_busy) return;
    final draft = await showDialog<_TeamEditDraft>(
      context: context,
      builder: (context) => _TeamEditDialog(team: team),
    );
    if (draft == null || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      await _repository.updateTeam(
        teamId: team.id,
        name: draft.name,
        color: draft.color,
      );
      if (!mounted) return;
      await _loadTeams(_eventId!, showSpinner: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${draft.name} updated.')));
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not update the team. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteTeam(AdminTeamSummary team) async {
    if (_busy) return;
    final confirm = await showDialog<String>(
      context: context,
      builder: (context) => _DeleteTeamDialog(teamName: team.name),
    );
    if (confirm == null || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      await _repository.deleteTeam(teamId: team.id, confirm: confirm);
      if (!mounted) return;
      await _loadTeams(_eventId!, showSpinner: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${team.name} deleted.')));
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not delete the team. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword(AdminTeamSummary team) async {
    if (_busy) return;
    final password = await showDialog<String>(
      context: context,
      builder: (context) => _ResetPasswordDialog(teamName: team.name),
    );
    if (password == null || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      await _repository.resetTeamPassword(teamId: team.id, password: password);
      if (!mounted) return;
      await _showPassword(
        title: 'Password reset',
        subtitle: team.name,
        password: password,
      );
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not reset the password. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showPassword({
    required String title,
    required String subtitle,
    required String password,
  }) {
    return showDialog<void>(
      context: context,
      builder: (context) => _OneTimePasswordDialog(
        title: title,
        subtitle: subtitle,
        password: password,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canCreate = _eventId != null && !_busy;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Teams'),
        actions: [
          IconButton(
            key: const Key('teams_refresh'),
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('teams_create'),
        onPressed: canCreate ? _createTeam : null,
        icon: const Icon(Icons.add),
        label: const Text('New team'),
      ),
      body: SafeArea(
        child: _loading && _events.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : _error != null && _events.isEmpty
            ? _ErrorState(message: _error!, onRetry: _load)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  if (_events.isEmpty)
                    const Text(
                      'No events found. Create one before adding teams.',
                    )
                  else
                    DropdownButtonFormField<String>(
                      key: const Key('teams_event'),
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
                  if (_actionError != null) ...[
                    const SizedBox(height: 12),
                    _InlineError(
                      key: const Key('teams_action_error'),
                      message: _actionError!,
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _InlineError(
                      key: const Key('teams_error'),
                      message: _error!,
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (_loading && _teams.isEmpty)
                    const Center(child: CircularProgressIndicator())
                  else if (_teams.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Text(
                        'No teams yet. Register the first team.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    )
                  else
                    for (final team in _teams)
                      _TeamCard(
                        team: team,
                        enabled: !_busy,
                        onReset: () => _resetPassword(team),
                        onResetState: () => _resetTeamState(team),
                        onEdit: () => _editTeam(team),
                        onDelete: () => _deleteTeam(team),
                      ),
                ],
              ),
      ),
    );
  }
}

class _TeamCard extends StatelessWidget {
  const _TeamCard({
    required this.team,
    required this.enabled,
    required this.onReset,
    required this.onResetState,
    required this.onEdit,
    required this.onDelete,
  });

  final AdminTeamSummary team;
  final bool enabled;
  final VoidCallback onReset;
  final VoidCallback onResetState;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = parseHexColor(team.color);

    return Card(
      key: Key('team_${team.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(backgroundColor: color, radius: 14),
        title: Row(
          children: [
            Flexible(child: Text(team.name)),
            if (team.isImposter) ...[
              const SizedBox(width: 8),
              Chip(
                label: const Text('Imposter'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ],
        ),
        subtitle: Text(
          '${team.loginName} · ${team.points} pts · ${team.energy} energy',
          style: theme.textTheme.bodySmall,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: Key('team_state_${team.id}'),
              tooltip: 'Reset team state',
              onPressed: enabled ? onResetState : null,
              icon: const Icon(Icons.restart_alt),
            ),
            TextButton(
              key: Key('team_reset_${team.id}'),
              onPressed: enabled ? onReset : null,
              child: const Text('Reset'),
            ),
            PopupMenuButton<String>(
              key: Key('team_menu_${team.id}'),
              enabled: enabled,
              tooltip: 'Team actions',
              onSelected: (value) {
                if (value == 'edit') {
                  onEdit();
                } else if (value == 'delete') {
                  onDelete();
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit details')),
                PopupMenuItem(value: 'delete', child: Text('Delete team')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TeamStateResetInput {
  const _TeamStateResetInput({
    required this.startingEnergy,
    required this.confirm,
  });

  final int startingEnergy;
  final String confirm;
}

class _TeamStateResetDialog extends StatefulWidget {
  const _TeamStateResetDialog({required this.teamName});

  final String teamName;

  @override
  State<_TeamStateResetDialog> createState() => _TeamStateResetDialogState();
}

class _TeamStateResetDialogState extends State<_TeamStateResetDialog> {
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
        _confirm.text.trim() == widget.teamName;
  }

  void _submit() {
    final energy = _energyValue;
    if (!_valid || energy == null) return;
    Navigator.of(context).pop(
      _TeamStateResetInput(
        startingEnergy: energy,
        confirm: _confirm.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Reset ${widget.teamName}?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Clears the team\'s points, progress, sessions, claims, '
              'inventory, reveals, position, and visits. The team login and '
              'name stay. Lootbox claims are released.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('team_state_energy'),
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
              key: const Key('team_state_confirm'),
              controller: _confirm,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Type ${widget.teamName} to confirm',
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
          key: const Key('team_state_submit'),
          onPressed: _valid ? _submit : null,
          child: const Text('Reset team'),
        ),
      ],
    );
  }
}

class _TeamEditDraft {
  const _TeamEditDraft({required this.name, required this.color});

  final String name;
  final String color;
}

class _TeamEditDialog extends StatefulWidget {
  const _TeamEditDialog({required this.team});

  final AdminTeamSummary team;

  @override
  State<_TeamEditDialog> createState() => _TeamEditDialogState();
}

class _TeamEditDialogState extends State<_TeamEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.team.name);
  late final _color = TextEditingController(text: widget.team.color);

  @override
  void dispose() {
    _name.dispose();
    _color.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(
      context,
    ).pop(_TeamEditDraft(name: _name.text.trim(), color: _color.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Edit ${widget.team.name}'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('team_edit_name'),
                controller: _name,
                decoration: const InputDecoration(labelText: 'Team name'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a team name.'
                    : null,
              ),
              TextFormField(
                key: const Key('team_edit_color'),
                controller: _color,
                decoration: const InputDecoration(labelText: 'Colour'),
                validator: (value) => value == null || !_validHex(value.trim())
                    ? 'Use #RRGGBB.'
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('team_edit_submit'),
          onPressed: _submit,
          child: const Text('Save changes'),
        ),
      ],
    );
  }

  static bool _validHex(String value) {
    return RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value);
  }
}

class _DeleteTeamDialog extends StatefulWidget {
  const _DeleteTeamDialog({required this.teamName});

  final String teamName;

  @override
  State<_DeleteTeamDialog> createState() => _DeleteTeamDialogState();
}

class _DeleteTeamDialogState extends State<_DeleteTeamDialog> {
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  bool get _valid => _confirm.text.trim() == widget.teamName;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Delete ${widget.teamName}?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'This permanently deletes the team login, points, energy, '
            'progress, inventory, and history. It cannot be undone.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('team_delete_confirm'),
            controller: _confirm,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Type ${widget.teamName} to confirm',
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('team_delete_submit'),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: _valid
              ? () => Navigator.of(context).pop(_confirm.text.trim())
              : null,
          child: const Text('Delete team'),
        ),
      ],
    );
  }
}

class _TeamDialog extends StatefulWidget {
  const _TeamDialog();

  @override
  State<_TeamDialog> createState() => _TeamDialogState();
}

class _TeamDialogState extends State<_TeamDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _color = TextEditingController(text: '#3FA9F5');

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    _color.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      _TeamDraft(
        name: _name.text.trim(),
        password: _password.text,
        color: _color.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Register team'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('team_name'),
                controller: _name,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Team name'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a team name.'
                    : null,
              ),
              TextFormField(
                key: const Key('team_password'),
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password (one-time display)',
                  helperText: 'At least 6 characters.',
                ),
                validator: (value) => value == null || value.length < 6
                    ? 'Use at least 6 characters.'
                    : null,
              ),
              TextFormField(
                key: const Key('team_color'),
                controller: _color,
                decoration: const InputDecoration(labelText: 'Colour'),
                validator: (value) => value == null || !_validHex(value.trim())
                    ? 'Use #RRGGBB.'
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('team_create_submit'),
          onPressed: _submit,
          child: const Text('Create'),
        ),
      ],
    );
  }

  static bool _validHex(String value) {
    return RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value);
  }
}

class _ResetPasswordDialog extends StatefulWidget {
  const _ResetPasswordDialog({required this.teamName});

  final String teamName;

  @override
  State<_ResetPasswordDialog> createState() => _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends State<_ResetPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(_password.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Reset ${widget.teamName}'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          key: const Key('reset_password'),
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'New password',
            helperText: 'At least 6 characters.',
          ),
          validator: (value) => value == null || value.length < 6
              ? 'Use at least 6 characters.'
              : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('reset_submit'),
          onPressed: _submit,
          child: const Text('Reset password'),
        ),
      ],
    );
  }
}

class _OneTimePasswordDialog extends StatelessWidget {
  const _OneTimePasswordDialog({
    required this.title,
    required this.subtitle,
    required this.password,
  });

  final String title;
  final String subtitle;
  final String password;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(subtitle, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          SelectableText(
            password,
            key: const Key('one_time_password'),
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          Text(
            'This password is shown once. Give it to the team now.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          key: const Key('copy_one_time_password'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: password));
            if (!context.mounted) return;
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Password copied.')));
          },
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Copy'),
        ),
        FilledButton(
          key: const Key('one_time_password_done'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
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
              key: const Key('teams_error'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('teams_retry'),
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TeamDraft {
  const _TeamDraft({
    required this.name,
    required this.password,
    required this.color,
  });

  final String name;
  final String password;
  final String color;
}

Color parseHexColor(String value) {
  final match = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(value.trim());
  if (match == null) return const Color(0xFF3FA9F5);
  return Color(int.parse(match.group(1)!, radix: 16) | 0xFF000000);
}
