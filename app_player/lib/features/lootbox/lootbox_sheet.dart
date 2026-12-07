import 'dart:math' show cos, sin;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/ids.dart';
import '../../domain/game_snapshot.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets/arcade_button.dart';
import '../../ui/widgets/console_panel.dart';
import '../../ui/widgets/sprite_asset.dart';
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
                _LootboxBadge(tier: lootbox.tier),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Lootbox', style: theme.textTheme.titleLarge),
                      if (_result == null) ...[
                        const SizedBox(height: 2),
                        Text(
                          _subtitle(lootbox),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: OpsColors.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_result != null)
              _Reveal(
                result: _result!,
                tier: lootbox.tier,
                tierLabel: _subtitle(lootbox),
                onDone: _closeWithResult,
              )
            else
              _body(theme, lootbox),
          ],
        ),
      ),
    );
  }

  Widget _body(ThemeData theme, LootboxView lootbox) {
    if (lootbox.status == 'looted' || lootbox.claimedByTeamId != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StateCard(
            icon: Icons.inventory_2_outlined,
            color: OpsColors.muted,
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
            color: OpsColors.redText,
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
            color: OpsColors.purple,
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
          style: theme.textTheme.bodyMedium?.copyWith(color: OpsColors.muted),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(
            _error!,
            key: const ValueKey('lootbox-error'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: OpsColors.redText,
            ),
          ),
        ],
        const SizedBox(height: 20),
        ArcadeButton(
          child: FilledButton(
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
  const _LootboxBadge({required this.tier});

  final String? tier;

  @override
  Widget build(BuildContext context) {
    final sprite = tier == 'rare'
        ? 'assets/sprites/marker_chest_rare.png'
        : 'assets/sprites/marker_chest.png';

    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: OpsColors.yellowDim,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: OpsColors.outline, width: 2),
      ),
      child: Center(
        child: SpriteAsset(
          sprite,
          size: 40,
          errorBuilder: (context, error, stackTrace) => const Icon(
            Icons.inventory_2_outlined,
            color: OpsColors.gold,
            size: 28,
          ),
        ),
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
    return ConsolePanel(
      accent: color,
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
    );
  }
}

class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.result,
    required this.tier,
    required this.tierLabel,
    required this.onDone,
  });

  final LootboxOpenResult result;
  final String? tier;
  final String tierLabel;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final imposter = result.isImposterReward;
    final chest = tier == 'rare' ? 'marker_chest_rare' : 'marker_chest';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConsolePanel(
          backgroundColor: imposter ? OpsColors.redDim : OpsColors.panel,
          accent: imposter ? OpsColors.red : OpsColors.lime,
          child: Column(
            children: [
              SizedBox(
                width: 156,
                height: 132,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _RevealBurstPainter(
                            color: imposter
                                ? OpsColors.redText
                                : OpsColors.gold,
                          ),
                        ),
                      ),
                    ),
                    SpriteAsset(
                      'assets/sprites/$chest.png',
                      size: 96,
                      errorBuilder: (context, error, stackTrace) => Icon(
                        imposter ? Icons.bolt : Icons.inventory_2_outlined,
                        size: 72,
                        color: imposter ? OpsColors.redText : OpsColors.gold,
                      ),
                    ),
                    if (imposter)
                      const Positioned(
                        right: 18,
                        top: 12,
                        child: Icon(
                          Icons.bolt,
                          size: 30,
                          color: OpsColors.redText,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _rewardTitle(result),
                key: const ValueKey('lootbox-reward'),
                textAlign: TextAlign.center,
                style: OpsType.timer.copyWith(
                  fontSize: 28,
                  color: imposter ? OpsColors.text : OpsColors.gold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                tierLabel,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: OpsColors.muted,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                imposter
                    ? 'You are now the imposter.'
                    : 'Energy ${result.energy} · Points ${result.points}',
                key: const ValueKey('lootbox-balances'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: imposter ? OpsColors.text : OpsColors.muted,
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

class _RevealBurstPainter extends CustomPainter {
  const _RevealBurstPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ray = Paint()
      ..color = color.withValues(alpha: 0.28)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    const rays = 16;
    for (var i = 0; i < rays; i++) {
      final angle = i * 2 * 3.141592653589793 / rays;
      final inner = Offset(
        center.dx + 54 * cos(angle),
        center.dy + 54 * sin(angle),
      );
      final outer = Offset(
        center.dx + 76 * cos(angle),
        center.dy + 76 * sin(angle),
      );
      canvas.drawLine(inner, outer, ray);
    }

    final confetti = Paint()..color = color.withValues(alpha: 0.6);
    const dots = 10;
    for (var i = 0; i < dots; i++) {
      final angle = i * 2 * 3.141592653589793 / dots + 0.25;
      final radius = 58.0 + (i % 3) * 8;
      canvas.drawCircle(
        Offset(
          center.dx + radius * cos(angle),
          center.dy + radius * sin(angle),
        ),
        2.1,
        confetti,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RevealBurstPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
