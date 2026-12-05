import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'admin_audit_repository.dart';
import 'admin_console_models.dart';
import 'admin_csv.dart';
import 'admin_csv_download.dart' as download;

class AdminAuditScreen extends StatefulWidget {
  const AdminAuditScreen({super.key, this.repository});

  final AdminAuditRepository? repository;

  @override
  State<AdminAuditScreen> createState() => _AdminAuditScreenState();
}

class _AdminAuditScreenState extends State<AdminAuditScreen> {
  late final AdminAuditRepository _repository =
      widget.repository ?? AdminAuditRepository();

  List<AdminEventSummary> _events = const [];
  List<AdminStanding> _standings = const [];
  List<AdminAuditEntry> _audit = const [];
  String? _eventId;
  String? _error;
  bool _loading = true;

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
      if (selected == null) {
        final audit = await _repository.audit();
        if (!mounted) return;
        setState(() {
          _audit = audit;
          _standings = const [];
          _loading = false;
        });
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
            'Could not load the audit. Check the connection and try again.';
      });
    }
  }

  Future<void> _loadEvent(String eventId, {bool showSpinner = true}) async {
    setState(() {
      if (showSpinner) _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _repository.standings(eventId),
        _repository.audit(),
      ]);
      if (!mounted) return;
      setState(() {
        _standings = results[0] as List<AdminStanding>;
        _audit = results[1] as List<AdminAuditEntry>;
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
        _error =
            'Could not load the audit. Check the connection and try again.';
      });
    }
  }

  Future<void> _selectEvent(String? eventId) async {
    if (eventId == null || eventId == _eventId) return;
    setState(() => _eventId = eventId);
    await _loadEvent(eventId);
  }

  Future<void> _export() async {
    if (_standings.isEmpty) return;
    AdminEventSummary? event;
    for (final candidate in _events) {
      if (candidate.id == _eventId) event = candidate;
    }
    final csv = standingsCsv(_standings);
    final name = standingsFileName(event?.name ?? 'standings');
    await showDialog<void>(
      context: context,
      builder: (context) => _CsvDialog(fileName: name, csv: csv),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Audit & export'),
        actions: [
          IconButton(
            key: const Key('audit_refresh'),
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
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (_events.isEmpty)
                    const Text('No events found.')
                  else
                    DropdownButtonFormField<String>(
                      key: const Key('audit_event'),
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
                      onChanged: _selectEvent,
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _InlineError(
                      key: const Key('audit_error'),
                      message: _error!,
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Standings',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      FilledButton.tonalIcon(
                        key: const Key('audit_export'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: _standings.isEmpty ? null : _export,
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: const Text('Export CSV'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_loading && _standings.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_standings.isEmpty)
                    const Text('No standings for this event.')
                  else
                    Card(
                      child: Column(
                        children: [
                          for (final row in _standings)
                            ListTile(
                              key: Key('standing_${row.teamId}'),
                              dense: true,
                              leading: CircleAvatar(
                                radius: 12,
                                backgroundColor: _color(row.color),
                                child: Text(
                                  '${row.rank}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                              title: Text(row.name),
                              subtitle: Text(
                                '${row.points} pts · ${row.energy} energy',
                              ),
                              trailing: row.isImposter
                                  ? const Chip(
                                      label: Text('Imposter'),
                                      visualDensity: VisualDensity.compact,
                                    )
                                  : null,
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),
                  Text('Audit log', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (_audit.isEmpty)
                    const Text('No audit entries yet.')
                  else
                    for (final entry in _audit)
                      Card(
                        key: Key('audit_${entry.id}'),
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(entry.action),
                          subtitle: Text(
                            '${_formatTime(entry.createdAt)} · '
                            '${entry.actorUid ?? 'system'}\n'
                            '${entry.payloadSummary}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          isThreeLine: true,
                        ),
                      ),
                ],
              ),
      ),
    );
  }
}

class _CsvDialog extends StatelessWidget {
  const _CsvDialog({required this.fileName, required this.csv});

  final String fileName;
  final String csv;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(fileName),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: SelectableText(
            csv,
            key: const Key('csv_preview'),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          key: const Key('csv_copy'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: csv));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('CSV copied.')));
          },
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Copy'),
        ),
        TextButton.icon(
          key: const Key('csv_download'),
          onPressed: () async {
            try {
              await download.saveCsv(fileName: fileName, csv: csv);
            } catch (_) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Download is only available in the web app.'),
                ),
              );
            }
          },
          icon: const Icon(Icons.download_outlined, size: 18),
          label: const Text('Download'),
        ),
        FilledButton(
          key: const Key('csv_close'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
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
              key: const Key('audit_error'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('audit_retry'),
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

Color _color(String value) {
  final match = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(value);
  if (match == null) return const Color(0xFF3FA9F5);
  return Color(int.parse(match.group(1)!, radix: 16) | 0xFF000000);
}

String _formatTime(DateTime? value) {
  if (value == null) return 'unknown time';
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}
