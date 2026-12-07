import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'admin_console_models.dart';
import 'admin_map_repository.dart';
import 'admin_map_surface.dart';

typedef AdminMapSurfaceBuilder = Widget Function(
  BuildContext context,
  AdminMapScene scene,
  DateTime now,
);

class AdminMapScreen extends StatefulWidget {
  const AdminMapScreen({
    super.key,
    this.repository,
    this.clock,
    this.surfaceBuilder,
    this.tickInterval = const Duration(seconds: 1),
    this.refreshInterval = const Duration(seconds: 15),
  });

  final AdminMapRepository? repository;
  final DateTime Function()? clock;

  /// Injected by tests, which cannot mount the Mapbox platform view.
  final AdminMapSurfaceBuilder? surfaceBuilder;

  /// Repaints the ages without reloading data. Tests pass `null` to stay
  /// static.
  final Duration? tickInterval;

  /// Reloads positions from the server. Tests pass `null` to stay static.
  final Duration? refreshInterval;

  @override
  State<AdminMapScreen> createState() => _AdminMapScreenState();
}

class _AdminMapScreenState extends State<AdminMapScreen> {
  late final AdminMapRepository _repository =
      widget.repository ?? AdminMapRepository();

  List<AdminEventSummary> _events = const [];
  List<AdminTeamSummary> _teams = const [];
  List<AdminPosition> _positions = const [];
  AdminMapOverlay _overlays = AdminMapOverlay.empty;
  String? _eventId;
  String? _error;
  bool _loading = true;
  bool _mapboxFailed = false;
  int _loadGeneration = 0;
  Timer? _ticker;
  Timer? _refresher;

  bool _showTeams = true;
  bool _showLootboxes = true;
  bool _showTasks = true;
  bool _showStations = true;
  bool _showZones = true;

  @override
  void initState() {
    super.initState();
    _startTimers();
    _load();
  }

  void _startTimers() {
    final tick = widget.tickInterval;
    if (tick != null) {
      _ticker = Timer.periodic(tick, (_) {
        if (mounted) setState(() {});
      });
    }
    final refresh = widget.refreshInterval;
    if (refresh != null) {
      _refresher = Timer.periodic(
        refresh,
        (_) => unawaited(_refreshPositions()),
      );
    }
  }

  Future<void> _refreshPositions() async {
    final eventId = _eventId;
    if (eventId == null || _loading) return;
    await _loadEvent(eventId, showSpinner: false);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _refresher?.cancel();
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
          _positions = const [];
          _overlays = AdminMapOverlay.empty;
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
            'Could not load the live map. Check the connection and try again.';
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
      final results = await Future.wait<Object>([
        _repository.teams(eventId),
        _repository.positions(eventId),
        _repository.overlays(eventId),
      ]);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _teams = results[0] as List<AdminTeamSummary>;
        _positions = results[1] as List<AdminPosition>;
        _overlays = results[2] as AdminMapOverlay;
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
            'Could not load the live map. Check the connection and try again.';
      });
    }
  }

  Future<void> _selectEvent(String? eventId) async {
    if (eventId == null || eventId == _eventId) return;
    // Never show the previous event's pins under the new event's name.
    setState(() {
      _eventId = eventId;
      _teams = const [];
      _positions = const [];
      _overlays = AdminMapOverlay.empty;
    });
    await _loadEvent(eventId);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = widget.clock?.call() ?? DateTime.now();
    final positionsByTeam = {for (final p in _positions) p.teamId: p};
    final scene = AdminMapScene(
      positions: _showTeams ? _positions : const [],
      lootboxes: _showLootboxes ? _overlays.lootboxes : const [],
      tasks: _showTasks ? _overlays.tasks : const [],
      stations: _showStations ? _overlays.stations : const [],
      zones: _showZones ? _overlays.zones : const [],
    );
    final hasData = _positions.isNotEmpty || !_overlays.isEmpty;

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
                        onPressed: () {
                          if (_mapboxFailed) {
                            setState(() => _mapboxFailed = false);
                          }
                          _load();
                        },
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
                  const SizedBox(height: 2),
                  Text(
                    '${_overlays.lootboxes.length} lootbox(es) · '
                    '${_overlays.tasks.length} riddle(s) · '
                    '${_overlays.stations.length} station(s) · '
                    '${_overlays.zones.length} zone(s)',
                    key: const Key('map_counts'),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      _layerChip(
                        key: const Key('map_filter_teams'),
                        label: 'Teams ${_positions.length}',
                        selected: _showTeams,
                        onSelected: (value) =>
                            setState(() => _showTeams = value),
                      ),
                      _layerChip(
                        key: const Key('map_filter_lootboxes'),
                        label: 'Lootboxes ${_overlays.lootboxes.length}',
                        selected: _showLootboxes,
                        onSelected: (value) =>
                            setState(() => _showLootboxes = value),
                      ),
                      _layerChip(
                        key: const Key('map_filter_tasks'),
                        label: 'Riddles ${_overlays.tasks.length}',
                        selected: _showTasks,
                        onSelected: (value) =>
                            setState(() => _showTasks = value),
                      ),
                      _layerChip(
                        key: const Key('map_filter_stations'),
                        label: 'Stations ${_overlays.stations.length}',
                        selected: _showStations,
                        onSelected: (value) =>
                            setState(() => _showStations = value),
                      ),
                      _layerChip(
                        key: const Key('map_filter_zones'),
                        label: 'Zones ${_overlays.zones.length}',
                        selected: _showZones,
                        onSelected: (value) =>
                            setState(() => _showZones = value),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (!isMapboxConfigured && widget.surfaceBuilder == null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Set MAPBOX_ACCESS_TOKEN to show the live map.',
                        key: const Key('map_token_hint'),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (!hasData)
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
                  else if (scene.isEmpty)
                    Container(
                      key: const Key('map_all_hidden'),
                      height: 220,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Text('All map layers are hidden.'),
                    )
                  else
                    SizedBox(
                      height: 420,
                      width: double.infinity,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: widget.surfaceBuilder != null
                            ? widget.surfaceBuilder!(context, scene, now)
                            : isMapboxConfigured && !_mapboxFailed
                            ? AdminMapboxSurface(
                                scene: scene,
                                now: now,
                                onError: (_) {
                                  if (!mounted) return;
                                  setState(() {
                                    _mapboxFailed = true;
                                    _error =
                                        'The Mapbox basemap failed to load. '
                                        'Showing the fallback canvas.';
                                  });
                                },
                              )
                            : CustomPaint(
                                key: const Key('admin_map_canvas'),
                                painter: _MapPainter(
                                  scene: scene,
                                  now: now,
                                  background:
                                      theme.colorScheme.surfaceContainerHighest,
                                  grid: theme.colorScheme.outlineVariant,
                                  label: theme.colorScheme.onSurface,
                                ),
                              ),
                      ),
                    ),
                  if (hasData) ...[
                    const SizedBox(height: 8),
                    const _MapLegend(),
                  ],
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

Widget _layerChip({
  required Key key,
  required String label,
  required bool selected,
  required ValueChanged<bool> onSelected,
}) {
  return FilterChip(
    key: key,
    label: Text(label),
    selected: selected,
    onSelected: onSelected,
  );
}

class _MapLegend extends StatelessWidget {
  const _MapLegend();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        _legendItem(const Color(0xFFF5A623), 'Box', style),
        _legendItem(const Color(0xFFA855F7), 'Rare box', style),
        _legendItem(const Color(0xFF6B7280), 'Looted', style),
        _legendItem(const Color(0xFF22C55E), 'Riddle', style),
        _legendItem(const Color(0xFFF8FAFC), 'Station', style),
        _legendItem(const Color(0xFFEF4444), 'Blackout', style),
      ],
    );
  }

  Widget _legendItem(Color color, String label, TextStyle? style) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFF111827)),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: style),
      ],
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.scene,
    required this.now,
    required this.background,
    required this.grid,
    required this.label,
  });

  final AdminMapScene scene;
  final DateTime now;
  final Color background;
  final Color grid;
  final Color label;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = background);

    final points = <AdminMapPoint>[
      for (final zone in scene.zones)
        for (final ring in zone.rings) ...ring,
      for (final box in scene.lootboxes)
        AdminMapPoint(lat: box.lat, lng: box.lng),
      for (final task in scene.tasks)
        AdminMapPoint(lat: task.lat, lng: task.lng),
      for (final station in scene.stations)
        AdminMapPoint(lat: station.lat, lng: station.lng),
      for (final position in scene.positions)
        AdminMapPoint(lat: position.lat, lng: position.lng),
    ];
    if (points.isEmpty) return;

    var minLat = points.first.lat;
    var maxLat = points.first.lat;
    var minLng = points.first.lng;
    var maxLng = points.first.lng;
    for (final point in points) {
      minLat = math.min(minLat, point.lat);
      maxLat = math.max(maxLat, point.lat);
      minLng = math.min(minLng, point.lng);
      maxLng = math.max(maxLng, point.lng);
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

    for (final zone in scene.zones) {
      final blackedOut = zone.isBlackedOut(now);
      final fill = Paint()
        ..style = PaintingStyle.fill
        ..color = blackedOut
            ? const Color(0x33EF4444)
            : const Color(0x143FA9F5);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = blackedOut
            ? const Color(0xAAEF4444)
            : const Color(0x663FA9F5);
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final ring in zone.rings) {
        if (ring.isEmpty) continue;
        final first = project(ring.first.lat, ring.first.lng);
        path.moveTo(first.dx, first.dy);
        for (final point in ring.skip(1)) {
          final projected = project(point.lat, point.lng);
          path.lineTo(projected.dx, projected.dy);
        }
        path.close();
      }
      canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
    }

    for (final box in scene.lootboxes) {
      final point = project(box.lat, box.lng);
      final color = box.isClaimed
          ? const Color(0xFF6B7280)
          : box.isRare
          ? const Color(0xFFA855F7)
          : const Color(0xFFF5A623);
      canvas.drawCircle(
        point,
        5.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFFFFFFF),
      );
      canvas.drawCircle(point, 4, Paint()..color = color);
    }

    for (final task in scene.tasks) {
      final point = project(task.lat, task.lng);
      final diamond = Path()
        ..moveTo(point.dx, point.dy - 7)
        ..lineTo(point.dx + 7, point.dy)
        ..lineTo(point.dx, point.dy + 7)
        ..lineTo(point.dx - 7, point.dy)
        ..close();
      canvas.drawPath(diamond, Paint()..color = const Color(0xFF22C55E));
      canvas.drawPath(
        diamond,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFFFFFFFF),
      );
    }

    for (final station in scene.stations) {
      final point = project(station.lat, station.lng);
      final box = Rect.fromCenter(center: point, width: 10, height: 10);
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(2)),
        Paint()..color = const Color(0xFFF8FAFC),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(2)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFF0EA5E9),
      );
    }

    for (final position in scene.positions) {
      final point = project(position.lat, position.lng);
      final color = _color(position.color);
      canvas.drawCircle(
        point,
        9,
        Paint()..color = color.withValues(alpha: 0.25),
      );
      canvas.drawCircle(point, 6, Paint()..color = color);
    }

    for (final task in scene.tasks) {
      final point = project(task.lat, task.lng);
      _paintLabel(
        canvas,
        point + const Offset(10, -16),
        'Riddle ${task.zoneLabel}',
        const Color(0xFF22C55E),
      );
    }
    for (final station in scene.stations) {
      final point = project(station.lat, station.lng);
      _paintLabel(
        canvas,
        point + const Offset(10, 4),
        station.name,
        const Color(0xFF0EA5E9),
      );
    }
    for (final position in scene.positions) {
      final point = project(position.lat, position.lng);
      _paintLabel(
        canvas,
        point + const Offset(10, -14),
        '${position.name}\n${_age(position, now)}',
        label,
      );
    }
  }

  void _paintLabel(Canvas canvas, Offset offset, String text, Color color) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: 10, height: 1.2),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 2,
    )..layout(maxWidth: 140);
    painter.paint(canvas, offset);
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
