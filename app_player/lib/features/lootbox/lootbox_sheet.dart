import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/ids.dart';
import '../../domain/game_snapshot.dart';
import '../gate/gate_models.dart';
import 'lootbox_repository.dart';

/// P-11: the lootbox sheet. It shows why a box cannot be opened, keeps the
/// idempotency key across retries, and reveals the server roll before closing.
class LootboxSheet extends StatefulWidget {
  const LootboxSheet({
    super.key,
    required this.lootbox,
    required this.repository,
  });

  final LootboxView lootbox;
  final LootboxRepository repository;

  @override
  State<LootboxSheet> createState() => _LootboxSheetState();
}

class _LootboxSheetState extends State<LootboxSheet> {
  // One key per sheet. Retrying after a dropped response must reuse it so the
  // server can return the stored reward instead of rolling again.
  late final String _openKey = newIdempotencyKey();
  bool _opening = false;
  String? _error;
  LootboxOpenResult? _result;

  Future<void> _open() async {
    if (_opening || _result != null || !widget.lootbox.canOpen) return;

    setState(() {
      _opening = true;
      _error = null;
    });

    try {
      final result = await widget.repository.open(
        widget.lootbox.id,
        idempotencyKey: _openKey,
      );
      if (!mounted) return;
      setState(() {
        _opening = false;
        _result = result;
      });
    } on LootboxFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _opening = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _opening = false;
        _error = 'Could not open the lootbox. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lootbox = widget.lootbox;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const _LootboxBadge(),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Lootbox', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        _subtitle(lootbox),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_result != null)
              _Reveal(result: _result!, onDone: _closeWithResult)
            else
              _body(theme, lootbox),
          ],
        ),
      ),
    );
  }

  Widget _body(ThemeData theme, LootboxView lootbox) {
    final scheme = theme.colorScheme;

    if (lootbox.status == 'looted' || lootbox.claimedByTeamId != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StateCard(
            icon: Icons.inventory_2_outlined,
            color: scheme.onSurfaceVariant,
            title: 'Already looted',
            message: lootbox.claimedByName == null
                ? 'Another team opened this lootbox.'
                : 'Opened by ${lootbox.claimedByName}.',
          ),
          const SizedBox(height: 20),
          FilledButton.tonal(
            key: const ValueKey('lootbox-close'),
            onPressed: _close,
            child: const Text('Close'),
          ),
        ],
      );
    }

    if (!lootbox.inRange) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StateCard(
            icon: Icons.near_me_outlined,
            color: scheme.error,
            title: 'Too far away',
            message: _distanceMessage(lootbox),
          ),
          const SizedBox(height: 20),
          FilledButton.tonal(
            key: const ValueKey('lootbox-close'),
            onPressed: _close,
            child: const Text('Close'),
          ),
        ],
      );
    }

    if (lootbox.gateRequired && !lootbox.gatePassed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StateCard(
            icon: Icons.lock_outline,
            color: scheme.tertiary,
            title: 'Gate required',
            message: 'Pass the mini-game gate to open this lootbox.',
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const ValueKey('lootbox-gate'),
            onPressed: _clearGate,
            icon: const Icon(Icons.lock_open),
            label: const Text('Clear gate'),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            key: const ValueKey('lootbox-close'),
            onPressed: _close,
            child: const Text('Close'),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'You are in range. The reward is rolled on the server.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(
            _error!,
            key: const ValueKey('lootbox-error'),
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          key: const ValueKey('lootbox-open'),
          onPressed: _opening ? null : _open,
          child: _opening
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_error == null ? 'Open lootbox' : 'Try again'),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: _opening ? null : _close,
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  void _close() => Navigator.of(context).pop();

  Future<void> _clearGate() async {
    final passed = await context.push<bool>(
      '/gate',
      extra: GateArgs(
        targetType: GateTargetType.lootbox,
        targetId: widget.lootbox.id,
        title: 'Lootbox gate',
        seed: widget.lootbox.id,
      ),
    );
    if (!mounted) return;
    if (passed == true) Navigator.of(context).pop();
  }

  void _closeWithResult() => Navigator.of(context).pop(_result);

  String _subtitle(LootboxView lootbox) {
    final tier = lootbox.tier;
    if (tier == null || tier.isEmpty) return 'Available on the map';
    return '${tier[0].toUpperCase()}${tier.substring(1)} tier';
  }

  String _distanceMessage(LootboxView lootbox) {
    final distance = lootbox.distanceM;
    final radius = lootbox.claimRadiusM;
    if (distance == null || radius == null) {
      return 'Move closer to the lootbox to open it.';
    }
    return 'You are ${distance.round()} m away. '
        'Move within ${radius.round()} m to open it.';
  }
}

class _LootboxBadge extends StatelessWidget {
  const _LootboxBadge();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(
        Icons.inventory_2_outlined,
        color: scheme.onSecondaryContainer,
        size: 28,
      ),
    );
  }
}

class _StateCard extends StatelessWidget {
  const _StateCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(message, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Reveal extends StatelessWidget {
  const _Reveal({required this.result, required this.onDone});

  final LootboxOpenResult result;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(
                result.isImposterReward
                    ? Icons.theater_comedy_outlined
                    : Icons.celebration_outlined,
                size: 40,
                color: scheme.onSecondaryContainer,
              ),
              const SizedBox(height: 10),
              Text(
                _rewardTitle(result),
                key: const ValueKey('lootbox-reward'),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: scheme.onSecondaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                result.isImposterReward
                    ? 'You are now the imposter.'
                    : 'Energy ${result.energy} · Points ${result.points}',
                key: const ValueKey('lootbox-balances'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSecondaryContainer,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          key: const ValueKey('lootbox-done'),
          onPressed: onDone,
          child: const Text('Done'),
        ),
      ],
    );
  }

  String _rewardTitle(LootboxOpenResult result) {
    return switch (result.rewardKind) {
      'energy' => '+${result.rewardAmount} energy',
      'points' => '+${result.rewardAmount} points',
      'imposter' => 'Imposter power',
      _ => 'Lootbox opened',
    };
  }
}
