import 'package:flutter/material.dart';

import '../tokens.dart';

/// The base "console" surface: panel fill, hard outline, hard shadow, and an
/// optional accent strip along the top edge.
class ConsolePanel extends StatelessWidget {
  const ConsolePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.accent,
    this.backgroundColor = OpsColors.panel,
    this.onTap,
    this.radius = OpsRadii.panel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Colour of the 5px strip across the panel's top edge.
  final Color? accent;

  final Color backgroundColor;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);

    Widget body = Padding(padding: padding, child: child);
    if (onTap != null) {
      body = Material(
        color: Colors.transparent,
        child: InkWell(onTap: onTap, child: body),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: borderRadius,
        border: Border.all(
          color: OpsColors.outline,
          width: OpsRadii.outlineWidth,
        ),
        boxShadow: OpsShadows.hard,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          children: [
            body,
            Positioned(
              top: OpsRadii.outlineWidth,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: SizedBox(
                  height: accent == null ? OpsRadii.bevelWidth : 5,
                  child: ColoredBox(color: accent ?? OpsColors.bevel),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
