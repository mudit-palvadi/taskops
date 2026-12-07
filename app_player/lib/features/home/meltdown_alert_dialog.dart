import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/game_snapshot.dart';
import '../../ui/tokens.dart';

/// P-18: the full-screen alert that precedes the red reactor map.
class MeltdownAlertDialog extends StatefulWidget {
  const MeltdownAlertDialog({
    super.key,
    required this.meltdown,
    this.autoOpenAfter = const Duration(seconds: 3),
  });

  final MeltdownView meltdown;

  /// Pops the alert with `true` after this delay. Tests pass `null`.
  final Duration? autoOpenAfter;

  @override
  State<MeltdownAlertDialog> createState() => _MeltdownAlertDialogState();
}

class _MeltdownAlertDialogState extends State<MeltdownAlertDialog> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final delay = widget.autoOpenAfter;
    if (delay != null) {
      _timer = Timer(delay, () {
        if (mounted) Navigator.of(context).pop(true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meltdown = widget.meltdown;
    final fixed = meltdown.sites.where((site) => site.state == 'green').length;

    return AlertDialog(
      key: const ValueKey('meltdown-alert'),
      backgroundColor: OpsColors.redDim,
      icon: const Icon(
        Icons.warning_amber_rounded,
        color: OpsColors.redText,
        size: 52,
      ),
      title: Text(
        'REACTOR MELTDOWN',
        textAlign: TextAlign.center,
        style: theme.textTheme.titleLarge?.copyWith(
          color: OpsColors.text,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.4,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Two reactor sites are critical. Non-imposter teams must reach '
            'the red sites and clear them before the clock runs out.',
            style: theme.textTheme.bodyMedium?.copyWith(color: OpsColors.text),
          ),
          const SizedBox(height: 12),
          for (final site in meltdown.sites)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(
                    site.state == 'green' ? Icons.check_circle : Icons.error,
                    size: 18,
                    color: site.state == 'green'
                        ? OpsColors.lime
                        : OpsColors.redText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${site.label} — ${site.state == 'green' ? 'fixed' : 'red'}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: OpsColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(
            '$fixed/${meltdown.sites.length} sites fixed'
            '${meltdown.penaltyPct != null ? ' · ${meltdown.penaltyPct}% penalty if it fails' : ''}',
            style: theme.textTheme.bodySmall?.copyWith(color: OpsColors.muted),
          ),
          if (widget.autoOpenAfter != null) ...[
            const SizedBox(height: 10),
            Text(
              'Opening the reactor map…',
              style: theme.textTheme.bodySmall?.copyWith(
                color: OpsColors.redText,
              ),
            ),
          ],
        ],
      ),
      actions: [
        FilledButton.icon(
          key: const ValueKey('meltdown-open-map'),
          style: FilledButton.styleFrom(
            backgroundColor: OpsColors.red,
            foregroundColor: OpsColors.text,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          icon: const Icon(Icons.map_outlined),
          label: const Text('Open reactor map'),
        ),
      ],
    );
  }
}
