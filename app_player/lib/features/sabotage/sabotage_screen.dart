import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../domain/game_snapshot.dart';
import '../../domain/team_header.dart';
import '../../ui/tokens.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/console_panel.dart';
import '../../ui/widgets/status_pill.dart';
import '../home/snapshot_repository.dart';
import 'sabotage_repository.dart';

/// P-16: the imposter's one power. The zone block and reactor meltdown flows
/// use the same single-use power gate.
class SabotageScreen extends StatefulWidget {
  const SabotageScreen({super.key});

  @override
  State<SabotageScreen> createState() => _SabotageScreenState();
}

enum _SabotageKind {
  zoneLockout('zone_lockout', 'Zone block'),
  reactor('reactor', 'Reactor meltdown');

  const _SabotageKind(this.apiValue, this.label);

  final String apiValue;
  final String label;
}

class _SabotageScreenState extends State<SabotageScreen> {
  late final SnapshotRepository _snapshots;
  late final SabotageRepository _sabotage;

  GameSnapshot? _snapshot;
  SabotageResult? _result;
  String? _error;
  String? _zonePickError;
  bool _loading = true;
  _SabotageKind _kind = _SabotageKind.zoneLockout;
  final Set<String> _selectedZoneIds = {};

  @override
  void initState() {
    super.initState();
    _snapshots = context.read<SnapshotRepository>();
    _sabotage = context.read<SabotageRepository>();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snapshot = await _snapshots.fetch();
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _loading = false;
      });
    } on SnapshotFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your imposter power. Try again.';
        _loading = false;
      });
    }
  }

  Future<void> _refreshSnapshot() async {
    try {
      final snapshot = await _snapshots.fetch();
      if (!mounted) return;
      setState(() => _snapshot = snapshot);
    } catch (_) {
      // The result on screen is still valid; the next load catches up.
    }
  }

  Future<void> _pickZonesOnMap() async {
    final snapshot = _snapshot;
    if (snapshot == null) return;

    List<String>? picked;
    try {
      picked = await context.push<List<String>>('/map?mode=zone_pick&max=3');
    } catch (_) {
      picked = null;
    }
    if (!mounted) return;
    if (picked == null) return;

    final known = snapshot.zones.map((zone) => zone.id).toSet();
    final chosen = <String>[];
    for (final id in picked) {
      if (!known.contains(id) || chosen.contains(id)) continue;
      chosen.add(id);
      if (chosen.length == 3) break;
    }

    if (chosen.isEmpty) {
      final emptyPick = picked.isEmpty;
      setState(() {
        _zonePickError = emptyPick
            ? 'No zones were selected on the map.'
            : 'Those zones are no longer available.';
      });
      return;
    }

    setState(() {
      _selectedZoneIds
        ..clear()
        ..addAll(chosen);
      _zonePickError = null;
    });
  }

  Future<void> _confirm() async {
    final snapshot = _snapshot;
    if (snapshot == null) return;

    final zones = _kind == _SabotageKind.reactor
        ? const <ZoneView>[]
        : _selectedZones(snapshot);
    if (_kind == _SabotageKind.zoneLockout && zones.isEmpty) return;

    final result = await showModalBottomSheet<SabotageResult>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => _ConfirmSheet(
        kind: _kind.apiValue,
        zones: zones,
        repository: _sabotage,
      ),
    );
    if (result == null || !mounted) return;

    setState(() => _result = result);
    await _refreshSnapshot();
  }

  void _close() {
    if (context.canPop()) context.pop();
  }

  List<ZoneView> _selectedZones(GameSnapshot snapshot) {
    final zones =
        snapshot.zones
            .where((zone) => _selectedZoneIds.contains(zone.id))
            .toList()
          ..sort((a, b) => a.label.compareTo(b.label));
    return zones;
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final showUse =
        snapshot != null &&
        snapshot.team.isImposter &&
        snapshot.team.sabotage == null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sabotage'),
        actions: showUse
            ? const [
                Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: StatusPill(
                    label: '1 USE',
                    variant: StatusPillVariant.gate,
                  ),
                ),
              ]
            : null,
      ),
      body: _body(),
    );
  }

  Widget _body() {
    final snapshot = _snapshot;
    if (snapshot == null) {
      if (_loading) {
        return const Center(child: CircularProgressIndicator());
      }
      return _ErrorBody(
        message: _error ?? 'Could not load your imposter power. Try again.',
        onRetry: _load,
      );
    }

    final result = _result;
    if (result != null) {
      return _ResultBody(
        result: result,
        zones: result.kind == 'reactor' ? const [] : _selectedZones(snapshot),
        onDone: _close,
      );
    }

    if (!snapshot.team.isImposter) {
      return _NotImposterBody(onDone: _close);
    }

    final sabotage = snapshot.team.sabotage;
    if (sabotage != null) {
      return _UsedBody(sabotage: sabotage, onDone: _close);
    }

    return _AvailableBody(
      selectedKind: _kind,
      onSelectKind: (kind) => setState(() => _kind = kind),
      selectedZones: _selectedZones(snapshot),
      zonePickError: _zonePickError,
      onPickMap: _pickZonesOnMap,
      onClearZones: () => setState(_selectedZoneIds.clear),
      onConfirm: _confirm,
    );
  }
}

class _AvailableBody extends StatelessWidget {
  const _AvailableBody({
    required this.selectedKind,
    required this.onSelectKind,
    required this.selectedZones,
    required this.zonePickError,
    required this.onPickMap,
    required this.onClearZones,
    required this.onConfirm,
  });

  final _SabotageKind selectedKind;
  final ValueChanged<_SabotageKind> onSelectKind;
  final List<ZoneView> selectedZones;
  final String? zonePickError;
  final VoidCallback onPickMap;
  final VoidCallback onClearZones;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isReactor = selectedKind == _SabotageKind.reactor;

    return ListView(
      padding: const EdgeInsets.all(AppTokens.gutter),
      children: [
        const _PowerStatusCard(
          icon: Icons.bolt,
          title: 'Imposter power available',
          message: 'You can use it once this event.',
        ),
        const SizedBox(height: 24),
        const _SectionTitle('Choose sabotage'),
        const SizedBox(height: 10),
        _OptionCard(
          key: const ValueKey('sabotage-option-zone-lockout'),
          icon: Icons.block,
          title: 'Zone block',
          description:
              'Blocks 1–3 zones for 5–10 minutes. Teams inside cannot score '
              'tasks there.',
          selected: !isReactor,
          onTap: () => onSelectKind(_SabotageKind.zoneLockout),
        ),
        const SizedBox(height: 10),
        _OptionCard(
          key: const ValueKey('sabotage-option-reactor'),
          icon: Icons.warning_amber_outlined,
          title: 'Reactor meltdown',
          description:
              'Notifies every team and opens two sites they must clear.',
          selected: isReactor,
          onTap: () => onSelectKind(_SabotageKind.reactor),
        ),
        const SizedBox(height: 24),
        if (isReactor) ...[
          const _SectionTitle('Meltdown consequence'),
          const SizedBox(height: 8),
          ConsolePanel(
            backgroundColor: OpsColors.redDim,
            accent: OpsColors.red,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.warning_amber, color: OpsColors.redText),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Every other team is affected',
                        style: OpsType.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'The map switches to meltdown mode and two red sites '
                  'appear for every other team. A team with an active '
                  'Sabotage Shield is spared, but its shield is spent. '
                  'Teams must clear both sites before the timer ends.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: OpsColors.text,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const ValueKey('sabotage-use'),
            style: _dangerButtonStyle,
            onPressed: onConfirm,
            icon: const Icon(Icons.warning_amber),
            label: const Text('Start meltdown'),
          ),
        ] else ...[
          const _SectionTitle('Zones to block'),
          const SizedBox(height: 4),
          Text(
            'Choose 1-3 zones on the map',
            style: theme.textTheme.bodySmall?.copyWith(color: OpsColors.muted),
          ),
          const SizedBox(height: 12),
          if (selectedZones.isEmpty)
            Text(
              'No zones selected yet.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: OpsColors.muted,
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${selectedZones.length} '
                    '${selectedZones.length == 1 ? 'zone' : 'zones'} selected.',
                    key: const ValueKey('sabotage-zone-count'),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                TextButton(
                  key: const ValueKey('sabotage-clear-zones'),
                  onPressed: onClearZones,
                  child: const Text('Clear'),
                ),
              ],
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('sabotage-pick-map'),
            onPressed: onPickMap,
            icon: const Icon(Icons.map_outlined),
            label: Text(
              selectedZones.isEmpty
                  ? 'Select zones on map'
                  : 'Change zones on map',
            ),
          ),
          if (zonePickError != null) ...[
            const SizedBox(height: 8),
            Text(
              zonePickError!,
              key: const ValueKey('sabotage-zone-error'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: OpsColors.redText,
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const ValueKey('sabotage-use'),
            style: _dangerButtonStyle,
            onPressed: selectedZones.isEmpty ? null : onConfirm,
            icon: const Icon(Icons.flash_on),
            label: const Text('Use zone block'),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          'This uses your one imposter power. It cannot be undone.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: OpsColors.muted),
        ),
      ],
    );
  }
}

class _PowerStatusCard extends StatelessWidget {
  const _PowerStatusCard({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ConsolePanel(
      backgroundColor: OpsColors.purpleDim,
      accent: OpsColors.purple,
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: OpsColors.purple,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 30, color: OpsColors.gold),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: OpsColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.selected = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      color: selected ? OpsColors.cyanDim : OpsColors.panel,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radius),
        side: BorderSide(
          color: selected ? OpsColors.cyan : OpsColors.outline,
          width: selected ? 3 : OpsRadii.outlineWidth,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: OpsColors.raised,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: OpsColors.cyan),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: OpsColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                const Icon(Icons.check_circle, color: OpsColors.cyan),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(label, style: Theme.of(context).textTheme.titleMedium);
  }
}

class _UsedBody extends StatelessWidget {
  const _UsedBody({required this.sabotage, required this.onDone});

  final SabotageView sabotage;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = sabotage.state == 'active';
    final ends = sabotage.endsAt;
    final isReactor = sabotage.kind == 'reactor';

    return ListView(
      padding: const EdgeInsets.all(AppTokens.gutter),
      children: [
        _PowerStatusCard(
          icon: Icons.bolt,
          title: active ? 'Imposter power active' : 'Imposter power used',
          message: 'Each imposter team gets one power per event.',
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      isReactor ? Icons.warning_amber_outlined : Icons.block,
                      color: OpsColors.cyan,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _kindLabel(sabotage.kind),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    StatusPill(
                      label: active ? 'Active' : 'Used',
                      variant: active
                          ? StatusPillVariant.imposter
                          : StatusPillVariant.neutral,
                    ),
                  ],
                ),
                if (ends != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    active
                        ? 'Ends at ${_formatTime(ends)}'
                        : 'Ended at ${_formatTime(ends)}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  _effectDescription(sabotage.kind),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: OpsColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton(onPressed: onDone, child: const Text('Back to home')),
      ],
    );
  }
}

class _ResultBody extends StatelessWidget {
  const _ResultBody({
    required this.result,
    required this.zones,
    required this.onDone,
  });

  final SabotageResult result;
  final List<ZoneView> zones;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final endsAt = result.endsAt;
    final isReactor = result.kind == 'reactor';

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 12),
        Icon(
          isReactor ? Icons.warning_amber : Icons.flash_on,
          size: 64,
          color: isReactor ? scheme.error : scheme.tertiary,
        ),
        const SizedBox(height: 12),
        Text(
          isReactor ? 'Meltdown started' : 'Sabotage deployed',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          endsAt == null
              ? isReactor
                    ? 'The meltdown is active.'
                    : '${_kindLabel(result.kind)} is active.'
              : isReactor
              ? 'Meltdown active until ${_formatTime(endsAt)}.'
              : '${_kindLabel(result.kind)} is active until '
                    '${_formatTime(endsAt)}.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        if (zones.isNotEmpty) ...[
          const SizedBox(height: 20),
          Card(
            color: scheme.tertiaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '${zones.length} '
                '${zones.length == 1 ? 'zone' : 'zones'} blocked.',
                style: theme.textTheme.titleMedium,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          _effectDescription(result.kind),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: onDone, child: const Text('Back to home')),
      ],
    );
  }
}

class _NotImposterBody extends StatelessWidget {
  const _NotImposterBody({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.lock_outline,
              size: 56,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text('Imposter power', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'Only the imposter team can use sabotage.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: onDone, child: const Text('Back to home')),
          ],
        ),
      ),
    );
  }
}

class _ConfirmSheet extends StatefulWidget {
  const _ConfirmSheet({
    required this.kind,
    required this.zones,
    required this.repository,
  });

  final String kind;
  final List<ZoneView> zones;
  final SabotageRepository repository;

  @override
  State<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<_ConfirmSheet> {
  bool _submitting = false;
  String? _error;

  Future<void> _use() async {
    if (_submitting) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final result = await widget.repository.useImposter(
        kind: widget.kind,
        zoneIds: widget.kind == 'reactor'
            ? const []
            : widget.zones.map((zone) => zone.id).toList(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on SabotageFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Could not use the imposter power. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isReactor = widget.kind == 'reactor';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isReactor
                        ? scheme.errorContainer
                        : scheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isReactor ? Icons.warning_amber : Icons.flash_on,
                    color: isReactor
                        ? scheme.onErrorContainer
                        : scheme.onTertiaryContainer,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isReactor ? 'Start the meltdown?' : 'Use zone block?',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'This uses your one imposter power for the event.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (!isReactor) ...[
              const SizedBox(height: 16),
              Text(
                '${widget.zones.length} '
                '${widget.zones.length == 1 ? 'zone' : 'zones'} will be '
                'blocked.',
                style: theme.textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 16),
            Card(
              color: isReactor
                  ? scheme.errorContainer
                  : scheme.surfaceContainerHighest,
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  isReactor
                      ? 'Every other team is notified. The map switches to '
                            'meltdown mode and two red sites appear. A team '
                            'with an active Sabotage Shield is spared and its '
                            'shield is spent; shielded teams cannot clear the '
                            'sites.'
                      : 'Teams inside these zones cannot score tasks while the '
                            'block is active. Your team and shielded teams can '
                            'still score.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isReactor ? scheme.onErrorContainer : null,
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.error,
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              key: const ValueKey('sabotage-confirm'),
              onPressed: _submitting ? null : _use,
              child: _submitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      _error != null
                          ? 'Try again'
                          : isReactor
                          ? 'Start meltdown'
                          : 'Use sabotage',
                    ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _submitting ? null : () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

final _dangerButtonStyle = FilledButton.styleFrom(
  backgroundColor: OpsColors.red,
  foregroundColor: OpsColors.text,
  side: const BorderSide(
    color: OpsColors.outline,
    width: OpsRadii.outlineWidth,
  ),
);

String _kindLabel(String kind) {
  return switch (kind) {
    'zone_lockout' => 'Zone block',
    'reactor' => 'Reactor meltdown',
    _ => 'Sabotage',
  };
}

String _effectDescription(String kind) {
  return switch (kind) {
    'reactor' =>
      'Every other team is notified and must clear both meltdown sites. A '
          'shielded team is spared and its shield is spent.',
    'zone_lockout' =>
      'Teams inside a blocked zone cannot score tasks there. Your team and '
          'shielded teams can still score.',
    _ => 'Every other team is notified of the sabotage.',
  };
}

String _formatTime(DateTime value) {
  final local = value.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}
