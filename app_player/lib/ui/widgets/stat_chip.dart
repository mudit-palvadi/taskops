import 'package:flutter/material.dart';

import '../tokens.dart';

/// Compact stat readout: outlined icon, monospaced value, muted unit.
class StatChip extends StatelessWidget {
  const StatChip({
    super.key,
    required this.icon,
    required this.value,
    this.unit,
    this.color = OpsColors.cyan,
  });

  final IconData icon;

  /// The value text. Existing combined strings can be passed verbatim.
  final String value;

  final String? unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: OpsColors.raised,
          borderRadius: BorderRadius.circular(OpsRadii.pill),
          border: Border.all(color: OpsColors.outline, width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Text(
                value,
                style: OpsType.code.copyWith(
                  fontSize: 14,
                  letterSpacing: 0.5,
                  color: OpsColors.text,
                ),
              ),
              if (unit != null) ...[
                const SizedBox(width: 4),
                Text(
                  unit!,
                  style: OpsType.bodySmall.copyWith(
                    color: OpsColors.muted,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
