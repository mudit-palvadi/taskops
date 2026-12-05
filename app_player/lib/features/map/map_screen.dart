import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/clock/server_clock.dart';
import '../../core/position/arrival_events.dart';
import '../../core/position/location_service.dart';
import '../../core/realtime/snapshot_events.dart';
import '../../domain/game_snapshot.dart';
import '../home/snapshot_repository.dart';
import '../home/zone_sheet.dart';
import '../lootbox/lootbox_repository.dart';
import '../lootbox/lootbox_sheet.dart';
import '../radar/radar_overlay.dart';
import '../riddle/riddle_screen.dart';
import 'map_cubit.dart';
import 'map_render_model.dart';
import 'map_surface.dart';
import 'mapbox_map_surface.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    this.mode,
    this.maxZones,
    this.surfaceBuilder,
    this.radar,
  });

  final String? mode;
  final int? maxZones;

  /// Radar positions captured by a shop use, shown until their server expiry.
  final RadarOverlay? radar;

  /// Injected by tests; production uses the Mapbox surface.
  final MapSurfaceBuilder? surfaceBuilder;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _controller = MapRecenterController();
  MapCubit? _cubit;
  late int _maxZones;
  bool _started = false;
  int _mapGeneration = 0;

  bool get _selectionEnabled => widget.mode == 'zone_pick';

  bool get _canBuild => widget.surfaceBuilder != null || isMapboxConfigured;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !_canBuild) return;
    _started = true;
    _maxZones = widget.maxZones ?? _readMaxZones() ?? 3;

    final cubit = MapCubit(
      snapshots: context.read<SnapshotRepository>(),
      location: context.read<LocationService>(),
      events: context.read<SnapshotEvents>(),
      arrivals: context.read<ArrivalEvents>(),
      clock: context.read<ServerClock>(),
      selectionEnabled: _selectionEnabled,
      maxZones: _maxZones,
    );
    _cubit = cubit;
    unawaited(cubit.load());
    cubit.startRadar(widget.radar);
  }

  int? _readMaxZones() {
    if (!_selectionEnabled) return null;
    final raw = GoRouterState.of(context).uri.queryParameters['max'];
    final parsed = int.tryParse(raw ?? '');
    return parsed != null && parsed > 0 ? parsed : null;
  }

  @override
  void dispose() {
    _cubit?.close();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_canBuild) return const _MapPlaceholder();

    final cubit = _cubit;
    if (cubit == null) return const _MapLoading();

    return BlocProvider.value(
      value: cubit,
      child: BlocBuilder<MapCubit, MapState>(
        builder: (context, state) => _buildMap(context, cubit, state),
      ),
    );
  }

  Widget _buildMap(BuildContext context, MapCubit cubit, MapState state) {
    final snapshot = state.snapshot;
    if (snapshot == null) {
      if (state.error != null) {
        return _MapError(message: state.error!, onRetry: cubit.load);
      }
      return const _MapLoading();
    }

    final model = MapRenderModel.from(
      snapshot: snapshot,
      fix: state.fix,
      selectedZoneIds: state.selectedZoneIds,
      selectionEnabled: _selectionEnabled,
      radarTeams: state.radar?.teams ?? const [],
    );
    final surface = (widget.surfaceBuilder ?? _defaultSurface)(
      model: model,
      controller: _controller,
      onZoneTap: _onZoneTap,
      onLootboxTap: _onLootboxTap,
      onError: cubit.reportBasemapError,
      onReady: cubit.reportBasemapReady,
    );

    return Scaffold(
      appBar: AppBar(title: Text(_selectionEnabled ? 'Select zones' : 'Map')),
      body: Stack(
        children: [
          Positioned.fill(
            child: KeyedSubtree(key: ValueKey(_mapGeneration), child: surface),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Column(
                children: [
                  if (state.radar != null)
                    _MapBanner(
                      icon: Icons.radar,
                      text: 'Radar: ${state.radar!.teams.length} teams',
                    ),
                  if (snapshot.lootboxes.any(
                    (lootbox) =>
                        lootbox.status == 'available' && lootbox.inRange,
                  ))
                    const _MapBanner(
                      icon: Icons.inventory_2_outlined,
                      text: 'Lootbox in range — tap the gold marker.',
                    ),
                  if (snapshot.stale)
                    const _MapBanner(
                      icon: Icons.cloud_off_outlined,
                      text: 'Offline — showing the last known map.',
                    ),
                  if (state.refreshError != null)
                    _MapBanner(
                      icon: Icons.refresh_outlined,
                      text: state.refreshError!,
                    ),
                  if (state.locationError)
                    const _MapBanner(
                      icon: Icons.location_off_outlined,
                      text: 'Location unavailable. Showing zones only.',
                    ),
                  if (state.basemapError != null)
                    _MapBanner(
                      icon: Icons.layers_clear_outlined,
                      text: state.basemapError!,
                      onRetry: () {
                        if (state.basemapFatal) {
                          setState(() => _mapGeneration++);
                        } else {
                          unawaited(cubit.refresh());
                        }
                      },
                    ),
                ],
              ),
            ),
          ),
          if (_selectionEnabled)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: _SelectionBar(
                selected: state.selectedZoneIds.length,
                max: _maxZones,
                onCancel: () => context.pop(),
                onConfirm: state.selectedZoneIds.isEmpty
                    ? null
                    : () {
                        final ids = state.selectedZoneIds.toList()..sort();
                        context.pop<List<String>>(ids);
                      },
              ),
            )
          else
            Positioned(
              right: 16,
              bottom: 16,
              child: FloatingActionButton.small(
                tooltip: 'Recenter',
                onPressed: _controller.recenter,
                child: const Icon(Icons.my_location),
              ),
            ),
        ],
      ),
    );
  }

  Widget _defaultSurface({
    required MapRenderModel model,
    required MapRecenterController controller,
    required ValueChanged<String> onZoneTap,
    required ValueChanged<String> onLootboxTap,
    required ValueChanged<Object> onError,
    required VoidCallback onReady,
  }) {
    return MapboxMapSurface(
      model: model,
      controller: controller,
      onZoneTap: onZoneTap,
      onLootboxTap: onLootboxTap,
      onError: onError,
      onReady: onReady,
      accessToken: mapboxAccessToken,
    );
  }

  void _onZoneTap(String zoneId) {
    final cubit = _cubit;
    final snapshot = cubit?.state.snapshot;
    if (cubit == null || snapshot == null) return;
    if (_selectionEnabled) {
      cubit.toggleZone(zoneId);
      return;
    }
    unawaited(_openZone(snapshot, zoneId));
  }

  void _onLootboxTap(String lootboxId) {
    final snapshot = _cubit?.state.snapshot;
    if (snapshot == null || _selectionEnabled) return;
    final lootbox = snapshot.lootboxById(lootboxId);
    if (lootbox == null) return;
    unawaited(_openLootbox(lootbox));
  }

  Future<void> _openLootbox(LootboxView lootbox) async {
    final repository = context.read<LootboxRepository>();
    await showModalBottomSheet<LootboxOpenResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => LootboxSheet(lootbox: lootbox, repository: repository),
    );
    if (!mounted) return;
    await _cubit?.refresh();
  }

  Future<void> _openZone(GameSnapshot snapshot, String zoneId) async {
    final zone = snapshot.zoneById(zoneId);
    if (zone == null) return;

    final enabled =
        snapshot.event.phase == 'live' || snapshot.event.phase == 'rush';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => ZoneSheet(
        zone: zone,
        tasks: snapshot.tasksForZone(zone.id),
        enabled: enabled,
        onOpen: (task) {
          Navigator.of(sheetContext).pop();
          unawaited(_openRiddle(task, snapshot));
        },
      ),
    );
  }

  Future<void> _openRiddle(TaskView task, GameSnapshot snapshot) async {
    final zone = snapshot.zoneById(task.zoneId);
    await context.push<bool>(
      '/riddle/${task.id}',
      extra: RiddleRouteArgs(
        riddleMd: task.riddleMd,
        zoneLabel: zone?.label,
        arrived: task.state == TaskState.arrived,
        lat: task.lat,
        lng: task.lng,
        eventId: snapshot.event.id,
        teamId: snapshot.team.id,
        phase: snapshot.event.phase,
      ),
    );
    if (!mounted) return;
    await _cubit?.refresh();
  }
}

class _MapPlaceholder extends StatelessWidget {
  const _MapPlaceholder();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Map')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.map_outlined, size: 56),
              const SizedBox(height: 16),
              Text('Map placeholder', style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                mapboxAccessToken.isEmpty
                    ? 'Set MAPBOX_ACCESS_TOKEN to show the live map.'
                    : 'Use a public Mapbox token (pk...) to show the live map.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapLoading extends StatelessWidget {
  const _MapLoading();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

class _MapError extends StatelessWidget {
  const _MapError({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Map')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.map_outlined, size: 56),
              const SizedBox(height: 16),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.selected,
    required this.max,
    required this.onCancel,
    required this.onConfirm,
  });

  final int selected;
  final int max;
  final VoidCallback onCancel;
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Expanded(child: Text('$selected/$max zones selected')),
            TextButton(onPressed: onCancel, child: const Text('Cancel')),
            FilledButton(onPressed: onConfirm, child: const Text('Confirm')),
          ],
        ),
      ),
    );
  }
}

class _MapBanner extends StatelessWidget {
  const _MapBanner({required this.icon, required this.text, this.onRetry});

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface.withValues(alpha: 0.94),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
