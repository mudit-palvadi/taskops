import 'package:flutter/material.dart';

import '../tokens.dart';

enum StatusPillVariant { cleared, gate, shield, imposter, you, neutral }

/// A compact stadium-shaped status badge. The label is rendered verbatim and
/// exposed as the pill's single semantics label.
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    this.variant = StatusPillVariant.neutral,
    this.icon,
  });

  final String label;
  final StatusPillVariant variant;
  final IconData? icon;

  Color get _background => switch (variant) {
    StatusPillVariant.cleared => OpsColors.lime,
    StatusPillVariant.gate => OpsColors.raised,
    StatusPillVariant.shield => OpsColors.yellow,
    StatusPillVariant.imposter => OpsColors.red,
    StatusPillVariant.you => OpsColors.purple,
    StatusPillVariant.neutral => OpsColors.raised,
  };

  Color get _foreground => switch (variant) {
    StatusPillVariant.cleared => OpsColors.outline,
    StatusPillVariant.gate => OpsColors.text,
    StatusPillVariant.shield => OpsColors.outline,
    StatusPillVariant.imposter => OpsColors.text,
    StatusPillVariant.you => OpsColors.text,
    StatusPillVariant.neutral => OpsColors.muted,
  };

  IconData? get _icon => switch (variant) {
    StatusPillVariant.cleared => Icons.check_circle_outline,
    StatusPillVariant.gate => Icons.lock_outline,
    StatusPillVariant.shield => Icons.shield_outlined,
    StatusPillVariant.imposter => Icons.bolt,
    StatusPillVariant.you => Icons.person_outline,
    StatusPillVariant.neutral => null,
  };

  @override
  Widget build(BuildContext context) {
    final resolvedIcon = icon ?? _icon;

    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _background,
          borderRadius: BorderRadius.circular(OpsRadii.pill),
          border: Border.all(color: OpsColors.outline, width: 2.5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (resolvedIcon != null) ...[
                Icon(resolvedIcon, size: 14, color: _foreground),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OpsType.labelLarge.copyWith(
                    color: _foreground,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
