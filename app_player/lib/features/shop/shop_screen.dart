import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/ids.dart';
import '../../domain/game_snapshot.dart';
import '../../ui/tokens.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/console_nav_bar.dart';
import '../../ui/widgets/glow_card.dart';
import '../../ui/widgets/stat_chip.dart';
import '../home/snapshot_repository.dart';
import '../radar/radar_overlay.dart';
import 'shop_repository.dart';

/// P-13: the energy shop. Shows the balance, the catalogue with what the team
/// already owns, and a confirmation before every purchase.
class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  late final SnapshotRepository _snapshots;
  late final ShopRepository _shop;

  GameSnapshot? _snapshot;
  String? _error;
  bool _loading = true;
  final Set<String> _usedOneTime = {};

  @override
  void initState() {
    super.initState();
    _snapshots = context.read<SnapshotRepository>();
    _shop = context.read<ShopRepository>();
    _snapshot = _snapshots.latestCached;
    _loading = _snapshot == null;
    _load();
  }

  Future<void> _load() async {
    if (_snapshot == null) {
      final cached = await _snapshots.readCachedSnapshot();
      if (!mounted) return;
      if (cached != null) {
        setState(() {
          _snapshot = cached;
          _loading = false;
        });
      }
    }

    if (_snapshot == null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final snapshot = await _snapshots.fetch();
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _loading = false;
        _error = null;
      });
    } on SnapshotFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_snapshot == null) _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_snapshot == null) _error = 'Could not load the shop. Try again.';
      });
    }
  }

  Future<void> _refresh() async {
    try {
      final snapshot = await _snapshots.fetch();
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _error = null;
      });
    } on SnapshotFailure catch (error) {
      if (!mounted) return;
      _toast(error.message);
    } catch (_) {
      if (!mounted) return;
      _toast('Could not refresh the shop.');
    }
  }

  Future<void> _confirmPurchase(ShopItemView item, int owned) async {
    final snapshot = _snapshot;
    if (snapshot == null) return;

    final result = await showModalBottomSheet<PurchaseResult>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: OpsColors.panel,
      builder: (_) => _PurchaseSheet(
        item: item,
        energy: snapshot.team.energy,
        owned: owned,
        repository: _shop,
      ),
    );
    if (result == null || !mounted) return;

    _toast('${item.name} bought · ${result.energy} energy left.');
    await _refresh();
  }

  Future<void> _useItem(ShopItemView item) async {
    try {
      final result = await _shop.useItem(item.code);
      if (!mounted) return;
      // A radar keeps its place in the inventory: uses are unlimited.
      if (item.code != 'radar') {
        setState(() => _usedOneTime.add(item.code));
      }

      if (result.isRadar) {
        final overlay = _radarOverlay(result);
        if (overlay == null) {
          _toast('Radar expired. Try again.');
        } else {
          await context.push('/map', extra: overlay);
        }
      } else if (result.isShield) {
        _toast('Shield active until ${_clock(result.shieldUntil)}.');
      }

      await _refresh();
    } on ShopFailure catch (error) {
      if (mounted) _toast(error.message);
    } catch (_) {
      if (mounted) _toast('Could not use ${item.name}. Try again.');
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

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shop'),
        actions: snapshot == null
            ? null
            : [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: StatChip(
                    icon: Icons.bolt,
                    value: '${snapshot.team.energy}',
                    color: OpsColors.yellow,
                  ),
                ),
              ],
      ),
      bottomNavigationBar: ConsoleNavBar(
        onHome: () => context.go('/'),
        onMap: () => context.push('/map'),
        onShop: () {},
        onRanks: () => context.push('/leaderboard'),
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
        message: _error ?? 'Could not load the shop. Try again.',
        onRetry: _load,
      );
    }

    final theme = Theme.of(context);
    final items = snapshot.shop.items;
    final shieldActive =
        snapshot.team.shieldUntil?.isAfter(DateTime.now()) ?? false;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppTokens.gutter),
        children: [
          if (snapshot.stale)
            const GlowCard(
              color: OpsColors.yellow,
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('Offline — showing the last saved shop.'),
              ),
            ),
          _EnergyCard(energy: snapshot.team.energy),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
            child: Row(
              children: [
                Text(
                  'ITEMS',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: OpsColors.muted,
                  ),
                ),
                const Spacer(),
                Text(
                  'Prices in energy',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: OpsColors.muted,
                  ),
                ),
              ],
            ),
          ),
          if (items.isEmpty)
            const GlowCard(
              color: OpsColors.bevel,
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('The shop is empty right now.'),
              ),
            )
          else
            for (final item in items)
              _ShopItemCard(
                key: ValueKey('shop-item-${item.code}'),
                item: item,
                owned: _ownedCount(snapshot, item.code),
                energy: snapshot.team.energy,
                used: _usedOneTime.contains(item.code),
                shieldActive: item.code == 'shield' && shieldActive,
                onUse:
                    (item.code == 'shield' || item.code == 'radar') &&
                        _ownedCount(snapshot, item.code) > 0 &&
                        !_usedOneTime.contains(item.code)
                    ? () => _useItem(item)
                    : null,
                onBuy: () =>
                    _confirmPurchase(item, _ownedCount(snapshot, item.code)),
              ),
          const SizedBox(height: 12),
          Text(
            'Energy comes from tasks and lootboxes. Purchases are final.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: OpsColors.muted),
          ),
        ],
      ),
    );
  }
}

class _EnergyCard extends StatelessWidget {
  const _EnergyCard({required this.energy});

  final int energy;

  @override
  Widget build(BuildContext context) {
    return GlowCard(
      color: OpsColors.gold,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const IconTile(icon: Icons.bolt, color: OpsColors.gold, size: 52),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Energy balance',
                    style: OpsType.bodySmall.copyWith(color: OpsColors.muted),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$energy energy',
                    style: OpsType.timer.copyWith(
                      fontSize: 26,
                      color: OpsColors.gold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShopItemCard extends StatelessWidget {
  const _ShopItemCard({
    super.key,
    required this.item,
    required this.owned,
    required this.energy,
    required this.onBuy,
    this.onUse,
    this.used = false,
    this.shieldActive = false,
  });

  final ShopItemView item;
  final int owned;
  final int energy;
  final VoidCallback onBuy;
  final VoidCallback? onUse;
  final bool used;
  final bool shieldActive;

  bool get _notPriced => item.cost == null;

  bool get _limitReached =>
      used ||
      shieldActive ||
      (item.purchaseLimit != null && owned >= item.purchaseLimit!);

  bool get _shortOnEnergy =>
      !_notPriced && !_limitReached && energy < item.cost!;

  String get _description => switch (item.code) {
    'shield' => 'Immune to imposter zone blocks while active.',
    'radar' => "Reveals every team's position for 30 seconds. Unlimited uses.",
    'hint' => 'Reveals an extra clue for one riddle.',
    _ => 'A useful item for the event.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final limit = item.purchaseLimit;

    return GlowCard(
      color: OpsColors.bevel,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ItemBadge(code: item.code),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        _description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: OpsColors.muted,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 14,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _Meta(
                            icon: Icons.inventory_2_outlined,
                            label: 'Owned $owned',
                          ),
                          if (shieldActive)
                            const _Meta(
                              icon: Icons.shield_outlined,
                              label: 'Active',
                              color: OpsColors.crewmate,
                            )
                          else if (used)
                            const _Meta(
                              icon: Icons.check_circle_outline,
                              label: 'Used',
                              color: OpsColors.crewmate,
                            )
                          else if (item.code == 'radar')
                            const _Meta(
                              icon: Icons.all_inclusive,
                              label: 'Unlimited uses',
                              color: OpsColors.cyan,
                            )
                          else if (limit == null)
                            const _Meta(
                              icon: Icons.all_inclusive,
                              label: 'No limit',
                            )
                          else
                            _Meta(
                              icon: Icons.shopping_bag_outlined,
                              label: _limitReached
                                  ? 'Limit reached'
                                  : 'Limit $limit',
                              color: _limitReached ? OpsColors.redText : null,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Icon(
                  Icons.bolt,
                  size: 18,
                  color: _notPriced ? OpsColors.muted : OpsColors.gold,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _notPriced ? 'Not priced' : '${item.cost} energy',
                        style: OpsType.code.copyWith(
                          fontSize: 14,
                          letterSpacing: 0.5,
                          color: _notPriced ? OpsColors.muted : OpsColors.text,
                        ),
                      ),
                      if (_shortOnEnergy)
                        Text(
                          'Need ${item.cost! - energy} more',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: OpsColors.redText,
                          ),
                        ),
                    ],
                  ),
                ),
                if (onUse != null) ...[
                  OutlinedButton(
                    key: ValueKey('shop-use-${item.code}'),
                    onPressed: onUse,
                    style: _compactButton(
                      OutlinedButton.styleFrom(
                        foregroundColor: OpsColors.crewmate,
                        backgroundColor: Colors.transparent,
                        side: const BorderSide(color: OpsColors.crewmate),
                      ),
                    ),
                    child: const Text('Use'),
                  ),
                  const SizedBox(width: 8),
                ],
                FilledButton(
                  key: ValueKey('shop-buy-${item.code}'),
                  style: _compactButton(
                    FilledButton.styleFrom(
                      backgroundColor: OpsColors.glow,
                      foregroundColor: OpsColors.text,
                    ),
                  ),
                  onPressed: _notPriced || _limitReached ? null : onBuy,
                  child: Text(
                    _notPriced
                        ? 'Soon'
                        : shieldActive
                        ? 'Active'
                        : used
                        ? 'Used'
                        : _limitReached
                        ? 'Max'
                        : 'Buy',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemBadge extends StatelessWidget {
  const _ItemBadge({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final color = switch (code) {
      'shield' => OpsColors.crewmate,
      'radar' => OpsColors.glow,
      'hint' => OpsColors.yellow,
      _ => OpsColors.muted,
    };
    return IconTile(icon: _iconFor(code), color: color, size: 48);
  }
}

/// Slim, borderless button shape for the item rows; the theme default is the
/// chunky outlined arcade style.
ButtonStyle _compactButton(ButtonStyle base) {
  return base.copyWith(
    minimumSize: const WidgetStatePropertyAll(Size(76, 38)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18)),
    shape: const WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
    ),
    textStyle: WidgetStatePropertyAll(
      OpsType.labelLarge.copyWith(fontSize: 14, letterSpacing: 0.3),
    ),
  );
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = color ?? theme.colorScheme.onSurfaceVariant;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: tint),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: tint),
          ),
        ),
      ],
    );
  }
}

class _PurchaseSheet extends StatefulWidget {
  const _PurchaseSheet({
    required this.item,
    required this.energy,
    required this.owned,
    required this.repository,
  });

  final ShopItemView item;
  final int energy;
  final int owned;
  final ShopRepository repository;

  @override
  State<_PurchaseSheet> createState() => _PurchaseSheetState();
}

class _PurchaseSheetState extends State<_PurchaseSheet> {
  // One key per confirmation sheet. A retry must reuse it so a lost response
  // cannot charge twice. The key dies with the sheet on success or cancel.
  late final String _purchaseKey;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _purchaseKey = newIdempotencyKey();
  }

  Future<void> _buy() async {
    final cost = widget.item.cost;
    if (_submitting || cost == null || widget.energy < cost) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final result = await widget.repository.purchase(
        widget.item.code,
        idempotencyKey: _purchaseKey,
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on ShopFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Could not complete the purchase. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    final cost = item.cost;
    final insufficient = cost != null && widget.energy < cost;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _ItemBadge(code: item.code),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Buy ${item.name}?',
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Confirm before spending energy.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: OpsColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _SummaryRow(
              label: 'Cost',
              value: cost == null ? 'Not priced' : '$cost energy',
            ),
            const SizedBox(height: 8),
            _SummaryRow(label: 'Your energy', value: '${widget.energy} energy'),
            if (item.purchaseLimit != null) ...[
              const SizedBox(height: 8),
              _SummaryRow(
                label: 'Owned',
                value: '${widget.owned} of ${item.purchaseLimit}',
              ),
            ],
            if (insufficient) ...[
              const SizedBox(height: 16),
              GlowCard(
                color: OpsColors.impostor,
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.bolt_outlined, color: OpsColors.redText),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'You need ${cost - widget.energy} more energy.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: OpsColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: OpsColors.redText,
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              key: const ValueKey('shop-confirm-buy'),
              onPressed: cost == null || insufficient || _submitting
                  ? null
                  : _buy,
              child: _submitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      cost == null
                          ? 'Not available'
                          : _error == null
                          ? 'Buy for $cost energy'
                          : 'Try again',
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

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(color: OpsColors.muted),
        ),
        const Spacer(),
        Text(
          value,
          style: OpsType.code.copyWith(fontSize: 14, letterSpacing: 0.5),
        ),
      ],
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

IconData _iconFor(String code) {
  return switch (code) {
    'shield' => Icons.shield_outlined,
    'radar' => Icons.radar,
    'hint' => Icons.lightbulb_outline,
    _ => Icons.inventory_2_outlined,
  };
}

String _clock(DateTime? time) {
  if (time == null) return '--:--';
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

int _ownedCount(GameSnapshot snapshot, String code) {
  for (final item in snapshot.shop.owned) {
    if (item.code == code) return item.qty;
  }
  return 0;
}
