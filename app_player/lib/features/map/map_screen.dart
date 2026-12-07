import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/clock/server_clock.dart';
import '../../core/position/arrival_events.dart';
import '../../core/position/location_service.dart';
import '../../core/realtime/snapshot_events.dart';
import '../../domain/game_snapshot.dart';
import '../../domain/position_fix.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets/console_nav_bar.dart';
import '../../ui/widgets/console_panel.dart';
import '../../ui/widgets/sprite_asset.dart';
import '../../ui/widgets/status_pill.dart';
import '../../ui/widgets/top_stat_chips.dart';
import '../home/snapshot_repository.dart';
import '../lootbox/lootbox_repository.dart';
import '../lootbox/lootbox_sheet.dart';
import '../meltdown/meltdown_repository.dart';
import '../meltdown/meltdown_site_sheet.dart';
import '../radar/radar_overlay.dart';
import '../radar/radar_sheet.dart';
import '../shop/shop_repository.dart';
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
    this.meltdownRepository,
    this.meltdownTickInterval = const Duration(seconds: 1),
  });

  final String? mode;
  final int? maxZones;

  /// Radar positions captured by a shop use, shown until their server expiry.
  final RadarOverlay? radar;

  /// Injected by tests; production reads the app provider.
  final MeltdownRepository? meltdownRepository;

  /// The reactor countdown ticker. Tests pass `null` to keep the screen static.
  final Duration? meltdownTickInterval;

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

    final meltdown = snapshot.meltdownActive ? snapshot.meltdown : null;
    final meltdownMode = meltdown != null && !_selectionEnabled;
    final normalMode = widget.mode == null && !meltdownMode;
    final clock = normalMode ? context.read<ServerClock>() : null;
    final teamColor = _parseTeamColor(snapshot.team.color);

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
      onMeltdownSiteTap: _onMeltdownSiteTap,
      onError: cubit.reportBasemapError,
      onReady: cubit.reportBasemapReady,
    );

    return Scaffold(
      backgroundColor: meltdownMode ? OpsColors.redDim : null,
      appBar: AppBar(
        title: Text(
          meltdownMode
              ? 'Reactor meltdown'
              : _selectionEnabled
              ? 'Select zones'
              : 'Map',
        ),
        backgroundColor: meltdownMode ? OpsColors.redDim : null,
        foregroundColor: meltdownMode ? OpsColors.text : null,
        actions: [
          TopStatChips(
            points: snapshot.team.points,
            energy: snapshot.team.energy,
          ),
        ],
      ),
      bottomNavigationBar: normalMode
          ? ConsoleNavBar(
              onHome: () => context.go('/'),
              onMap: () {},
              onShop: () => context.push('/shop'),
              onRanks: () => context.push('/leaderboard'),
            )
          : null,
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
                  if (meltdownMode) ...[
                    const _HazardStripeBand(),
                    _MeltdownBanner(
                      meltdown: meltdown,
                      clock: context.read<ServerClock>(),
                      tickInterval: widget.meltdownTickInterval,
                    ),
                    _MeltdownSitePills(
                      sites: meltdown.sites,
                      onTap: (site) => unawaited(_openMeltdownSite(site)),
                    ),
                  ] else if (state.radar != null)
                    _MapBanner(
                      icon: Icons.radar,
                      text: 'Radar: ${state.radar!.teams.length} teams',
                    ),
                  if (!meltdownMode &&
                      snapshot.lootboxes.any(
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
                      iconColor: OpsColors.muted,
                      text: 'Offline — showing the last known map.',
                    ),
                  if (state.refreshError != null)
                    _MapBanner(
                      icon: Icons.refresh_outlined,
                      iconColor: OpsColors.redText,
                      text: state.refreshError!,
                    ),
                  if (state.locationError)
                    const _MapBanner(
                      icon: Icons.location_off_outlined,
                      iconColor: OpsColors.muted,
                      text: 'Location unavailable. Showing zones only.',
                    ),
                  if (state.basemapError != null)
                    _MapBanner(
                      icon: Icons.layers_clear_outlined,
                      iconColor: OpsColors.redText,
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
          if (normalMode)
            Positioned(
              left: 16,
              bottom: 120,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: ConsolePanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: _MapLegend(teamColor: teamColor),
                ),
              ),
            ),
          if (normalMode)
            Positioned(
              left: 16,
              bottom: 64,
              child: _RadarButton(
                radar: state.radar,
                cost: _radarCost(snapshot),
                owned: _radarOwned(snapshot),
                now: clock!.now,
                onTap: () => unawaited(_openRadar()),
              ),
            ),
          if (_selectionEnabled && !meltdownMode)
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
                backgroundColor: OpsColors.cyan,
                foregroundColor: OpsColors.outline,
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
    required ValueChanged<String> onMeltdownSiteTap,
    required ValueChanged<Object> onError,
    required VoidCallback onReady,
  }) {
    return MapboxMapSurface(
      model: model,
      controller: controller,
      onZoneTap: onZoneTap,
      onLootboxTap: onLootboxTap,
      onMeltdownSiteTap: onMeltdownSiteTap,
      onError: onError,
      onReady: onReady,
      accessToken: mapboxAccessToken,
    );
  }

  void _onZoneTap(String zoneId) {
    final cubit = _cubit;
    if (cubit == null || !_selectionEnabled) return;
    cubit.toggleZone(zoneId);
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

  void _onMeltdownSiteTap(String siteId) {
    final snapshot = _cubit?.state.snapshot;
    if (snapshot == null || _selectionEnabled) return;
    final site = snapshot.meltdownSiteById(siteId);
    if (site == null) return;
    unawaited(_openMeltdownSite(site));
  }

  Future<void> _openMeltdownSite(MeltdownSiteView site) async {
    final repository =
        widget.meltdownRepository ?? context.read<MeltdownRepository>();
    final distance = _distanceM(_cubit?.state.fix, site);
    final result = await showModalBottomSheet<MeltdownFixResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => MeltdownSiteSheet(
        site: site,
        repository: repository,
        distanceM: distance,
      ),
    );
    if (!mounted || result == null) return;
    await _cubit?.refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result.resolved
                ? 'Meltdown resolved — both reactor sites are green.'
                : 'Site cleared. One reactor site is still red.',
          ),
        ),
      );
  }

  Future<void> _openRadar() async {
    final snapshot = _cubit?.state.snapshot;
    if (snapshot == null) return;

    final repository = context.read<ShopRepository>();
    final result = await showModalBottomSheet<ItemUseResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: OpsColors.panel,
      builder: (_) => RadarSheet(
        repository: repository,
        cost: _radarCost(snapshot),
        owned: _radarOwned(snapshot),
        energy: snapshot.team.energy,
      ),
    );
    if (!mounted || result == null) return;

    final overlay = _radarOverlay(result);
    if (overlay == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Radar expired. Try again.')),
        );
      return;
    }
    _cubit?.startRadar(overlay);
  }
}

RadarOverlay? _radarOverlay(ItemUseResult result) {
  final expiresAt = result.expiresAt;
  if (expiresAt == null) return null;

  final teams = <RadarTeamPosition>[];
  for (final team in result.teams) {
    final lat = team.lat;
    final lng = team.lng;
    if (lat == null || lng == null) continue;
    teams.add(
      RadarTeamPosition(
        teamId: team.teamId,
        name: team.name,
        color: team.color,
        lat: lat,
        lng: lng,
        accuracyM: team.accuracyM,
        updatedAt: team.updatedAt,
      ),
    );
  }
  return RadarOverlay(teams: teams, expiresAt: expiresAt);
}

int? _radarCost(GameSnapshot snapshot) {
  for (final item in snapshot.shop.items) {
    if (item.code == 'radar') return item.cost;
  }
  return null;
}

int _radarOwned(GameSnapshot snapshot) {
  for (final item in snapshot.shop.owned) {
    if (item.code == 'radar') return item.qty;
  }
  return 0;
}

Color _parseTeamColor(String value) {
  final hex = value.replaceFirst('#', '');
  final parsed = int.tryParse(hex, radix: 16);
  if (parsed == null) return OpsColors.cyan;
  return Color(0xFF000000 | (parsed & 0xFFFFFF));
}

double? _distanceM(PositionFix? fix, MeltdownSiteView site) {
  if (fix == null || site.lat == null || site.lng == null) return null;
  const earthRadius = 6371000.0;
  final lat1 = fix.lat * math.pi / 180;
  final lat2 = site.lat! * math.pi / 180;
  final dLat = (site.lat! - fix.lat) * math.pi / 180;
  final dLng = (site.lng! - fix.lng) * math.pi / 180;
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) * math.cos(lat2) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * earthRadius * math.atan2(math.sqrt(a), math.sqrt(1 - a));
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
              const Icon(Icons.map_outlined, size: 56, color: OpsColors.cyan),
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
              const Icon(
                Icons.map_outlined,
                size: 56,
                color: OpsColors.redText,
              ),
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
    return ConsolePanel(
      padding: EdgeInsets.zero,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '$selected/$max zones selected',
                key: const ValueKey('zone-pick-count'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onCancel,
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: onConfirm,
                      child: const Text('Confirm'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapLegend extends StatelessWidget {
  const _MapLegend({required this.teamColor});

  final Color teamColor;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _LegendItem(
          label: 'YOU',
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: teamColor,
              shape: BoxShape.circle,
              border: Border.all(color: OpsColors.outline, width: 1.5),
            ),
          ),
        ),
        const _LegendItem(
          label: 'COMPLETED',
          child: SpriteAsset(
            'assets/sprites/marker_flag.png',
            size: 16,
            errorBuilder: _legendFallback,
          ),
        ),
        const _LegendItem(
          label: 'LOOTBOX',
          child: SpriteAsset(
            'assets/sprites/marker_crate.png',
            size: 16,
            errorBuilder: _legendFallback,
          ),
        ),
        const _LegendItem(label: 'BLACKOUT', child: _BlackoutSwatch()),
        const _LegendItem(
          label: 'UNEXPLORED',
          child: Icon(Icons.cloud_outlined, size: 16, color: OpsColors.muted),
        ),
      ],
    );
  }
}

Widget _legendFallback(BuildContext context, Object error, StackTrace? stack) {
  return const Icon(
    Icons.inventory_2_outlined,
    size: 16,
    color: OpsColors.muted,
  );
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 16, height: 16, child: Center(child: child)),
        const SizedBox(width: 4),
        Text(
          label,
          style: OpsType.labelLarge.copyWith(
            fontSize: 9,
            letterSpacing: 0.8,
            color: OpsColors.muted,
          ),
        ),
      ],
    );
  }
}

class _BlackoutSwatch extends StatelessWidget {
  const _BlackoutSwatch();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: OpsColors.outline, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(1.5),
        child: CustomPaint(painter: const _BlackoutSwatchPainter()),
      ),
    );
  }
}

class _BlackoutSwatchPainter extends CustomPainter {
  const _BlackoutSwatchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = OpsColors.red);
    final stripe = Paint()
      ..color = OpsColors.yellow
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    for (var x = -size.height; x < size.width + size.height; x += 6) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        stripe,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BlackoutSwatchPainter oldDelegate) => false;
}

class _RadarButton extends StatelessWidget {
  const _RadarButton({
    required this.radar,
    required this.cost,
    required this.owned,
    required this.now,
    required this.onTap,
  });

  final RadarOverlay? radar;
  final int? cost;
  final int owned;
  final DateTime Function() now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = radar != null;
    final remaining = active
        ? radar!.expiresAt.difference(now()).inSeconds.clamp(0, 999999)
        : 0;
    final label = active
        ? 'Radar · ${remaining}s'
        : owned > 0
        ? 'Radar · $owned owned'
        : cost == null
        ? 'Radar'
        : 'Radar · $cost energy';

    return Tooltip(
      message: 'Radar',
      child: OutlinedButton.icon(
        key: const ValueKey('map-radar'),
        onPressed: active ? null : onTap,
        icon: const Icon(Icons.radar, size: 18),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        style: OutlinedButton.styleFrom(
          backgroundColor: OpsColors.panel,
          foregroundColor: OpsColors.cyan,
          disabledBackgroundColor: OpsColors.raised,
          disabledForegroundColor: OpsColors.yellow,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(0, 44),
          side: const BorderSide(color: OpsColors.outline, width: 2.5),
          textStyle: OpsType.labelLarge.copyWith(
            fontSize: 12,
            letterSpacing: 0.6,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

class _HazardStripeBand extends StatelessWidget {
  const _HazardStripeBand();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 8,
      width: double.infinity,
      child: CustomPaint(painter: const _HazardStripePainter()),
    );
  }
}

class _HazardStripePainter extends CustomPainter {
  const _HazardStripePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = OpsColors.red);
    final stripe = Paint()
      ..color = OpsColors.yellow
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    for (var x = -size.height; x < size.width + size.height; x += 10) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        stripe,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HazardStripePainter oldDelegate) => false;
}

class _MeltdownSitePills extends StatelessWidget {
  const _MeltdownSitePills({required this.sites, required this.onTap});

  final List<MeltdownSiteView> sites;
  final ValueChanged<MeltdownSiteView> onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final site in sites)
            InkWell(
              key: ValueKey('meltdown-site-pill-${site.id}'),
              borderRadius: BorderRadius.circular(OpsRadii.pill),
              onTap: () => onTap(site),
              child: StatusPill(
                label:
                    '${site.label} · '
                    '${site.state == 'green' ? 'CLEARED' : 'NOT CLEARED'}',
                variant: site.state == 'green'
                    ? StatusPillVariant.cleared
                    : StatusPillVariant.imposter,
              ),
            ),
        ],
      ),
    );
  }
}

class _MeltdownBanner extends StatefulWidget {
  const _MeltdownBanner({
    required this.meltdown,
    required this.clock,
    required this.tickInterval,
  });

  final MeltdownView meltdown;
  final ServerClock clock;
  final Duration? tickInterval;

  @override
  State<_MeltdownBanner> createState() => _MeltdownBannerState();
}

class _MeltdownBannerState extends State<_MeltdownBanner> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final interval = widget.tickInterval;
    if (interval != null) {
      _timer = Timer.periodic(interval, (_) => setState(() {}));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _remainingLabel() {
    final expiresAt = widget.meltdown.expiresAt;
    if (expiresAt == null) return 'active';
    final remaining = expiresAt.difference(widget.clock.now());
    if (remaining.isNegative) return '0:00';
    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds.remainder(60);
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fixed = widget.meltdown.sites
        .where((site) => site.state == 'green')
        .length;
    final total = widget.meltdown.sites.length;
    final penalty = widget.meltdown.penaltyPct;

    return Padding(
      key: const ValueKey('meltdown-banner'),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: OpsColors.red,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: OpsColors.outline, width: 2),
          boxShadow: const [
            BoxShadow(
              color: OpsColors.shadow,
              offset: Offset(0, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: OpsColors.text,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'REACTOR MELTDOWN',
                      style: OpsType.titleMedium.copyWith(
                        color: OpsColors.text,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$fixed/$total sites fixed · ${_remainingLabel()} left',
                      style: OpsType.code.copyWith(
                        fontSize: 12,
                        letterSpacing: 0.4,
                        color: OpsColors.yellow,
                      ),
                    ),
                    if (penalty != null && penalty > 0)
                      Text(
                        'Penalty if it fails: $penalty% of points',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: OpsColors.text.withValues(alpha: 0.82),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                _remainingLabel(),
                style: OpsType.timer.copyWith(fontSize: 32),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapBanner extends StatelessWidget {
  const _MapBanner({
    required this.icon,
    required this.text,
    this.iconColor = OpsColors.cyan,
    this.onRetry,
  });

  final IconData icon;
  final String text;
  final Color iconColor;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: OpsColors.raised.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: OpsColors.outline, width: 2),
          boxShadow: const [
            BoxShadow(
              color: OpsColors.shadow,
              offset: Offset(0, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: OpsColors.text,
                    ),
                  ),
                ),
                if (onRetry != null)
                  TextButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
