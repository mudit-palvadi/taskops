import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'admin_console_models.dart';
import 'admin_map_repository.dart';
import 'admin_map_surface.dart';

typedef AdminMapSurfaceBuilder = Widget Function(
  BuildContext context,
  List<AdminPosition> positions,
  DateTime now,
);

class AdminMapScreen extends StatefulWidget {
  const AdminMapScreen({
    super.key,
    this.repository,
    this.clock,
    this.surfaceBuilder,
  });

  final AdminMapRepository? repository;
  final DateTime Function()? clock;

  /// Injected by tests, which cannot mount the Mapbox platform view.
  final AdminMapSurfaceBuilder? surfaceBuilder;

  @override
  State<AdminMapScreen> createState() => _AdminMapScreenState();
}

class _AdminMapScreenState extends State<AdminMapScreen> {
  late final AdminMapRepository _repository =
      widget.repository ?? AdminMapRepository();

  List<AdminEventSummary> _events = const [];
  List<AdminTeamSummary> _teams = const [];
  List<AdminPosition> _positions = const [];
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
            'Could not load the live map. Check the connection and try again.';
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
        _repository.teams(eventId),
        _repository.positions(eventId),
      ]);
      if (!mounted) return;
      setState(() {
        _teams = results[0] as List<AdminTeamSummary>;
        _positions = results[1] as List<AdminPosition>;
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
            'Could not load the live map. Check the connection and try again.';
      });
    }
  }

  Future<void> _selectEvent(String? eventId) async {
    if (eventId == null || eventId == _eventId) return;
    setState(() => _eventId = eventId);
    await _loadEvent(eventId);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = widget.clock?.call() ?? DateTime.now();
    final positionsByTeam = {for (final p in _positions) p.teamId: p};

    return Scaffold(
      appBar: AppBar(
        title: const Text('Live map'),
        actions: [
          IconButton(
            key: const Key('map_refresh'),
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
                      key: const Key('map_event'),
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
                    _InlineError(key: const Key('map_error'), message: _error!),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const Key('map_retry'),
                        onPressed: _load,
                        child: const Text('Try again'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    '${_positions.length} of ${_teams.length} team(s) reporting',
                    key: const Key('map_summary'),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_positions.isEmpty)
                    Container(
                      key: const Key('map_empty'),
                      height: 220,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Text('No positions reported yet.'),
                    )
                  else
                    SizedBox(
                      height: 360,
                      width: double.infinity,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: widget.surfaceBuilder != null
                            ? widget.surfaceBuilder!(context, _positions, now)
                            : isMapboxConfigured
                            ? AdminMapboxSurface(
                                positions: _positions,
                                now: now,
                                onError: (message) {
                                  if (!mounted) return;
                                  setState(() => _error = message);
                                },
                              )
                            : CustomPaint(
                                key: const Key('admin_map_canvas'),
                                painter: _MapPainter(
                                  positions: _positions,
                                  now: now,
                                  background:
                                      theme.colorScheme.surfaceContainerHighest,
                                  grid: theme.colorScheme.outlineVariant,
                                  label: theme.colorScheme.onSurface,
                                ),
                              ),
                      ),
                    ),
                  if (!isMapboxConfigured && widget.surfaceBuilder == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Set MAPBOX_ACCESS_TOKEN to show the live map.',
                        key: const Key('map_token_hint'),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text('Teams', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (_teams.isEmpty)
                    const Text('No teams for this event.')
                  else
                    for (final team in _teams)
                      Card(
                        key: Key('map_team_${team.id}'),
                        margin: const EdgeInsets.only(bottom: 6),
                        child: ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            radius: 10,
                            backgroundColor: _color(team.color),
                          ),
                          title: Text(team.name),
                          subtitle: Text(
                            positionsByTeam[team.id] == null
                                ? 'No position yet'
                                : '${_age(positionsByTeam[team.id]!, now)} · '
                                      '${positionsByTeam[team.id]!.lat.toStringAsFixed(5)}, '
                                      '${positionsByTeam[team.id]!.lng.toStringAsFixed(5)}',
                          ),
                          trailing: team.isImposter
                              ? const Icon(Icons.warning_amber, size: 18)
                              : null,
                        ),
                      ),
                ],
              ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.positions,
    required this.now,
    required this.background,
    required this.grid,
    required this.label,
  });

  final List<AdminPosition> positions;
  final DateTime now;
  final Color background;
  final Color grid;
  final Color label;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = background);

    if (positions.isEmpty) return;

    var minLat = positions.first.lat;
    var maxLat = positions.first.lat;
    var minLng = positions.first.lng;
    var maxLng = positions.first.lng;
    for (final position in positions) {
      minLat = math.min(minLat, position.lat);
      maxLat = math.max(maxLat, position.lat);
      minLng = math.min(minLng, position.lng);
      maxLng = math.max(maxLng, position.lng);
    }

    final latSpan = maxLat - minLat;
    final lngSpan = maxLng - minLng;
    final latPad = math.max(latSpan * 0.2, 0.0004);
    final lngPad = math.max(lngSpan * 0.2, 0.0004);
    minLat -= latPad;
    maxLat += latPad;
    minLng -= lngPad;
    maxLng += lngPad;

    final gridPaint = Paint()
      ..color = grid.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final x = size.width * i / 4;
      final y = size.height * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    const padding = 26.0;
    Offset project(double lat, double lng) {
      final x =
          padding +
          (lng - minLng) / (maxLng - minLng) * (size.width - padding * 2);
      final y =
          padding +
          (1 - (lat - minLat) / (maxLat - minLat)) *
              (size.height - padding * 2);
      return Offset(x, y);
    }

    for (final position in positions) {
      final point = project(position.lat, position.lng);
      final color = _color(position.color);
      canvas.drawCircle(
        point,
        9,
        Paint()..color = color.withValues(alpha: 0.25),
      );
      canvas.drawCircle(point, 6, Paint()..color = color);

      final painter = TextPainter(
        text: TextSpan(
          text: '${position.name}\n${_age(position, now)}',
          style: TextStyle(color: label, fontSize: 10, height: 1.2),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 2,
      )..layout(maxWidth: 120);
      painter.paint(canvas, point + const Offset(10, -14));
    }
  }

  @override
  bool shouldRepaint(_MapPainter oldDelegate) => true;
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
              key: const Key('map_error'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('map_retry'),
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

String _age(AdminPosition position, DateTime now) {
  final updated = position.updatedAt;
  if (updated == null) return 'no timestamp';
  final delta = now.toUtc().difference(updated.toUtc());
  if (delta.isNegative || delta.inSeconds < 5) return 'just now';
  if (delta.inSeconds < 60) return '${delta.inSeconds}s ago';
  if (delta.inMinutes < 60) return '${delta.inMinutes}m ago';
  return '${delta.inHours}h ago';
}

Color _color(String value) {
  final match = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(value);
  if (match == null) return const Color(0xFF3FA9F5);
  return Color(int.parse(match.group(1)!, radix: 16) | 0xFF000000);
}
