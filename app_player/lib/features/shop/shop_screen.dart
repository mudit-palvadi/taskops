import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/ids.dart';
import '../../domain/game_snapshot.dart';
import '../../ui/theme.dart';
import '../home/snapshot_repository.dart';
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
        _error = 'Could not load the shop. Try again.';
        _loading = false;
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
      setState(() => _usedOneTime.add(item.code));

      if (result.isRadar) {
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => _RadarSheet(result: result),
        );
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

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Shop')),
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
          _EnergyCard(energy: snapshot.team.energy),
          const SizedBox(height: 24),
          Row(
            children: [
              Text('Items', style: theme.textTheme.titleMedium),
              const Spacer(),
              Text(
                'Prices in energy',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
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
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.radius),
        gradient: LinearGradient(
          colors: [scheme.primaryContainer, scheme.surface],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: scheme.primary.withAlpha(60)),
      ),
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.bolt, size: 30, color: scheme.onPrimary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Energy balance', style: theme.textTheme.labelLarge),
                const SizedBox(height: 2),
                Text(
                  '$energy energy',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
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
    'radar' => "Reveals every team's position for 30 seconds.",
    'hint' => 'Reveals an extra clue for one riddle.',
    _ => 'A useful item for the event.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final limit = item.purchaseLimit;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _Meta(icon: Icons.inventory_2_outlined, label: 'Owned $owned'),
                if (shieldActive)
                  _Meta(
                    icon: Icons.shield_outlined,
                    label: 'Active',
                    color: scheme.primary,
                  )
                else if (used)
                  _Meta(
                    icon: Icons.check_circle_outline,
                    label: 'Used',
                    color: scheme.primary,
                  )
                else if (limit == null)
                  const _Meta(icon: Icons.all_inclusive, label: 'No limit')
                else
                  _Meta(
                    icon: Icons.shopping_bag_outlined,
                    label: _limitReached ? 'Limit reached' : 'Limit $limit',
                    color: _limitReached ? scheme.error : null,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _notPriced ? 'Not priced' : '${item.cost} energy',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: _notPriced
                              ? scheme.onSurfaceVariant
                              : scheme.primary,
                        ),
                      ),
                      if (_shortOnEnergy) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Need ${item.cost! - energy} more',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (onUse != null) ...[
                  TextButton(
                    key: ValueKey('shop-use-${item.code}'),
                    onPressed: onUse,
                    child: const Text('Use'),
                  ),
                  const SizedBox(width: 4),
                ],
                const SizedBox(width: 12),
                SizedBox(
                  height: 40,
                  child: FilledButton(
                    key: ValueKey('shop-buy-${item.code}'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(84, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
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
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(_iconFor(code), color: scheme.onSecondaryContainer),
    );
  }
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
    final scheme = theme.colorScheme;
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
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Confirm before spending energy.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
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
              Card(
                color: scheme.errorContainer,
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(Icons.bolt_outlined, color: scheme.onErrorContainer),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'You need ${cost - widget.energy} more energy.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onErrorContainer,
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
                  color: scheme.error,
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
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        Text(value, style: theme.textTheme.titleSmall),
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

class _RadarSheet extends StatelessWidget {
  const _RadarSheet({required this.result});

  final ItemUseResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.radar, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Text('Radar', style: theme.textTheme.headlineSmall),
                const Spacer(),
                Text(
                  'Active until ${_clock(result.expiresAt)}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Every positioned team is shown for 30 seconds.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (result.teams.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('No team positions are available right now.'),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: result.teams.length,
                  itemBuilder: (context, index) {
                    final team = result.teams[index];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.circle,
                        size: 14,
                        color: _hexColor(team.color),
                      ),
                      title: Text(team.name),
                      subtitle: Text(
                        team.lat == null || team.lng == null
                            ? 'Position unavailable'
                            : '${team.lat!.toStringAsFixed(5)}, '
                                  '${team.lng!.toStringAsFixed(5)}',
                      ),
                    );
                  },
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _hexColor(String value) {
  final hex = value.replaceFirst('#', '');
  final parsed = int.tryParse(hex, radix: 16);
  if (parsed == null) return const Color(0xFF3FA9F5);
  return Color(0xFF000000 | parsed);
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
