import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'admin_console_models.dart';
import 'admin_sabotage_repository.dart';
import 'qr_sheet_data.dart';
import 'qr_sheet_print.dart';

class AdminSabotageScreen extends StatefulWidget {
  const AdminSabotageScreen({super.key, this.repository});

  final AdminSabotageRepository? repository;

  @override
  State<AdminSabotageScreen> createState() => _AdminSabotageScreenState();
}

class _AdminSabotageScreenState extends State<AdminSabotageScreen> {
  late final AdminSabotageRepository _repository =
      widget.repository ?? AdminSabotageRepository();
  final _reason = TextEditingController();

  List<AdminEventSummary> _events = const [];
  List<AdminTeamSummary> _teams = const [];
  List<AdminZone> _zones = const [];
  List<AdminSabotageRow> _sabotages = const [];
  AdminMeltdown? _meltdown;
  String? _eventId;
  String? _teamId;
  String _kind = 'zone_lockout';
  final Set<String> _selectedZones = {};
  String? _error;
  String? _actionError;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reason.dispose();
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
        _error = 'Could not load sabotage. Check the connection and try again.';
      });
    }
  }

  Future<void> _loadEvent(String eventId, {bool showSpinner = true}) async {
    setState(() {
      if (showSpinner) _loading = true;
      _error = null;
      _selectedZones.clear();
    });
    try {
      final results = await Future.wait([
        _repository.teams(eventId),
        _repository.zones(eventId),
        _repository.sabotages(eventId),
      ]);
      final meltdown = await _repository.meltdown(eventId);
      if (!mounted) return;
      final teams = results[0] as List<AdminTeamSummary>;
      setState(() {
        _teams = teams;
        _zones = results[1] as List<AdminZone>;
        _sabotages = results[2] as List<AdminSabotageRow>;
        _meltdown = meltdown;
        _teamId = teams.any((team) => team.id == _teamId)
            ? _teamId
            : teams.isEmpty
            ? null
            : teams.first.id;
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
        _error = 'Could not load sabotage. Check the connection and try again.';
      });
    }
  }

  Future<void> _selectEvent(String? eventId) async {
    if (eventId == null || eventId == _eventId) return;
    setState(() => _eventId = eventId);
    await _loadEvent(eventId);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      await action();
      if (!mounted) return;
      await _loadEvent(_eventId!, showSpinner: false);
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not update sabotage. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _grantImposter() async {
    final teamId = _teamId;
    if (teamId == null) return;
    await _run(() => _repository.grantImposter(teamId));
  }

  Future<void> _revokeImposter() async {
    final teamId = _teamId;
    if (teamId == null) return;
    final team = _teams.where((team) => team.id == teamId).firstOrNull;
    if (team == null || !team.isImposter) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => _ReasonDialog(
        title: 'Remove ${team.name}\'s imposter power?',
        action: 'Remove',
      ),
    );
    if (reason == null || !mounted) return;
    await _run(() => _repository.revokeImposter(teamId, reason: reason));
  }

  Future<void> _inject() async {
    final teamId = _teamId;
    if (teamId == null) return;
    if (_kind == 'zone_lockout' && _selectedZones.isEmpty) {
      setState(() => _actionError = 'Select at least one zone.');
      return;
    }
    if (_kind == 'zone_lockout' && _selectedZones.length > 3) {
      setState(() => _actionError = 'Select at most three zones.');
      return;
    }
    if (_reason.text.trim().isEmpty) {
      setState(() => _actionError = 'Enter a reason.');
      return;
    }

    await _run(
      () => _repository.inject(
        teamId: teamId,
        kind: _kind,
        zoneIds: _selectedZones.toList(),
        reason: _reason.text.trim(),
      ),
    );
    if (mounted && _actionError == null) {
      _reason.clear();
      setState(() => _selectedZones.clear());
    }
  }

  Future<void> _cancel(AdminSabotageRow sabotage) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => _ReasonDialog(
        title: 'Cancel ${sabotage.kind}?',
        action: 'Cancel sabotage',
      ),
    );
    if (reason == null || !mounted) return;
    await _run(
      () => _repository.cancel(sabotageId: sabotage.id, reason: reason),
    );
  }

  Future<void> _showSiteQrs(AdminMeltdown meltdown) async {
    final sites = meltdown.sites
        .where((site) => (site.qrCode ?? '').isNotEmpty)
        .toList();
    if (sites.isEmpty) {
      setState(() => _actionError = 'This meltdown has no site QR codes.');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => _SiteQrDialog(meltdown: meltdown, sites: sites),
    );
  }

  Future<void> _resolve(AdminMeltdown meltdown, String outcome) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          outcome == 'resolved' ? 'Resolve meltdown?' : 'Fail meltdown?',
        ),
        content: Text(
          outcome == 'resolved'
              ? 'Clearing teams receive the payout and the meltdown closes.'
              : 'Every non-imposter team is penalised and the imposter gets the '
                    'bounty.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Back'),
          ),
          FilledButton(
            key: const Key('meltdown_confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(
      () => _repository.resolve(meltdownId: meltdown.id, outcome: outcome),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedTeam = _teams.where((team) => team.id == _teamId).firstOrNull;
    final isImposter = selectedTeam?.isImposter ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sabotage'),
        actions: [
          IconButton(
            key: const Key('sabotage_refresh'),
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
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
                      key: const Key('sabotage_event'),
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
                      key: const Key('sabotage_error'),
                      message: _error!,
                    ),
                  ],
                  if (_actionError != null) ...[
                    const SizedBox(height: 12),
                    _InlineError(
                      key: const Key('sabotage_action_error'),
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
                          Text('Inject', style: theme.textTheme.titleMedium),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            key: const Key('sabotage_team'),
                            initialValue: _teamId,
                            decoration: const InputDecoration(
                              labelText: 'Imposter team',
                            ),
                            items: [
                              for (final team in _teams)
                                DropdownMenuItem(
                                  value: team.id,
                                  child: Text(
                                    team.isImposter
                                        ? '${team.name} (imposter)'
                                        : team.name,
                                  ),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (value) => setState(() => _teamId = value),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  key: const Key('sabotage_grant'),
                                  onPressed:
                                      _busy ||
                                          _teamId == null ||
                                          _teams.isEmpty ||
                                          isImposter
                                      ? null
                                      : _grantImposter,
                                  child: const Text('Grant imposter'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton(
                                  key: const Key('sabotage_revoke'),
                                  onPressed: _busy || !isImposter
                                      ? null
                                      : _revokeImposter,
                                  child: const Text('Remove imposter'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            key: const Key('sabotage_kind'),
                            initialValue: _kind,
                            decoration: const InputDecoration(
                              labelText: 'Kind',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'zone_lockout',
                                child: Text('Zone lockout'),
                              ),
                              DropdownMenuItem(
                                value: 'reactor',
                                child: Text('Reactor / meltdown'),
                              ),
                            ],
                            onChanged: _busy
                                ? null
                                : (value) {
                                    if (value == null) return;
                                    setState(() {
                                      _kind = value;
                                      _selectedZones.clear();
                                    });
                                  },
                          ),
                          if (_kind == 'zone_lockout') ...[
                            const SizedBox(height: 12),
                            Text(
                              'Zones (${_selectedZones.length}/3)',
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final zone in _zones)
                                  FilterChip(
                                    key: Key('sabotage_zone_${zone.id}'),
                                    label: Text(zone.label),
                                    selected: _selectedZones.contains(zone.id),
                                    onSelected: _busy
                                        ? null
                                        : (selected) {
                                            setState(() {
                                              if (selected &&
                                                  _selectedZones.length >= 3) {
                                                return;
                                              }
                                              if (selected) {
                                                _selectedZones.add(zone.id);
                                              } else {
                                                _selectedZones.remove(zone.id);
                                              }
                                            });
                                          },
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('sabotage_reason'),
                            controller: _reason,
                            decoration: const InputDecoration(
                              labelText: 'Reason',
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            key: const Key('sabotage_inject'),
                            onPressed: _busy || _teamId == null
                                ? null
                                : _inject,
                            child: const Text('Inject sabotage'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_meltdown != null) ...[
                    const SizedBox(height: 12),
                    _MeltdownCard(
                      meltdown: _meltdown!,
                      busy: _busy,
                      onResolve: _resolve,
                      onShowQr: _showSiteQrs,
                    ),
                  ],
                  const SizedBox(height: 20),
                  Text('Recent sabotage', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (_sabotages.isEmpty)
                    const Text('No sabotage yet.')
                  else
                    for (final sabotage in _sabotages)
                      _SabotageCard(
                        sabotage: sabotage,
                        busy: _busy,
                        onCancel: () => _cancel(sabotage),
                      ),
                ],
              ),
      ),
    );
  }
}

class _SabotageCard extends StatelessWidget {
  const _SabotageCard({
    required this.sabotage,
    required this.busy,
    required this.onCancel,
  });

  final AdminSabotageRow sabotage;
  final bool busy;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: Key('sabotage_${sabotage.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text('${sabotage.kind} · ${sabotage.teamName}'),
        subtitle: Text(
          '${sabotage.state} · ${sabotage.targetZoneIds.length} zone(s)\n'
          'ends ${_shortTime(sabotage.endsAt)}',
          style: theme.textTheme.bodySmall,
        ),
        isThreeLine: true,
        trailing: sabotage.active
            ? TextButton(
                key: Key('sabotage_cancel_${sabotage.id}'),
                onPressed: busy ? null : onCancel,
                child: const Text('Cancel'),
              )
            : null,
      ),
    );
  }
}

class _MeltdownCard extends StatelessWidget {
  const _MeltdownCard({
    required this.meltdown,
    required this.busy,
    required this.onResolve,
    required this.onShowQr,
  });

  final AdminMeltdown meltdown;
  final bool busy;
  final Future<void> Function(AdminMeltdown, String) onResolve;
  final Future<void> Function(AdminMeltdown) onShowQr;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = meltdown.state == 'active';
    return Card(
      key: const Key('meltdown_card'),
      color: theme.colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Meltdown', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              '${meltdown.state} · penalty ${meltdown.penaltyPct}% · '
              'expires ${_shortTime(meltdown.expiresAt)}',
            ),
            if (meltdown.sites.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                meltdown.sites
                    .map((site) => '${site.label}: ${site.state}')
                    .join(' · '),
              ),
            ],
            if (meltdown.sites.any(
              (site) => (site.qrCode ?? '').isNotEmpty,
            )) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('meltdown_qr'),
                onPressed: busy ? null : () => onShowQr(meltdown),
                icon: const Icon(Icons.qr_code_2, size: 18),
                label: const Text('Site QR codes'),
              ),
            ],
            if (active) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    key: const Key('meltdown_resolve'),
                    onPressed: busy
                        ? null
                        : () => onResolve(meltdown, 'resolved'),
                    child: const Text('Force resolve'),
                  ),
                  OutlinedButton(
                    key: const Key('meltdown_fail'),
                    onPressed: busy
                        ? null
                        : () => onResolve(meltdown, 'failed'),
                    child: const Text('Force fail'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SiteQrDialog extends StatefulWidget {
  const _SiteQrDialog({required this.meltdown, required this.sites});

  final AdminMeltdown meltdown;
  final List<AdminMeltdownSite> sites;

  @override
  State<_SiteQrDialog> createState() => _SiteQrDialogState();
}

class _SiteQrDialogState extends State<_SiteQrDialog> {
  bool _printing = false;

  Future<void> _print() async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      await printQrSheet([
        for (final site in widget.sites)
          QrSheetItem(label: site.label, data: site.qrCode!),
      ]);
      if (!mounted) return;
      setState(() => _printing = false);
    } catch (error) {
      if (!mounted) return;
      setState(() => _printing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is UnsupportedError
                ? error.message ?? 'Printing is only available in the web app.'
                : 'Could not open the print sheet. $error',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text('Site QR codes · ${widget.meltdown.state}'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Wrap(
            spacing: 16,
            runSpacing: 16,
            alignment: WrapAlignment.center,
            children: [
              for (final site in widget.sites)
                Container(
                  key: Key('site_qr_${site.id}'),
                  width: 240,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      QrImageView(
                        data: site.qrCode!,
                        size: 200,
                        backgroundColor: Colors.white,
                        padding: EdgeInsets.zero,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        site.label,
                        style: const TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        site.state,
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Back'),
        ),
        FilledButton.icon(
          key: const Key('meltdown_print'),
          onPressed: _printing ? null : _print,
          icon: const Icon(Icons.print_outlined, size: 18),
          label: Text(_printing ? 'Opening…' : 'Print'),
        ),
      ],
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title, required this.action});

  final String title;
  final String action;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('sabotage_cancel_reason'),
        controller: _reason,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Reason'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Back'),
        ),
        FilledButton(
          key: const Key('sabotage_cancel_submit'),
          onPressed: () {
            final reason = _reason.text.trim();
            if (reason.isEmpty) return;
            Navigator.of(context).pop(reason);
          },
          child: Text(widget.action),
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
              key: const Key('sabotage_error'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('sabotage_retry'),
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

String _shortTime(DateTime? value) {
  if (value == null) return '—';
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}
