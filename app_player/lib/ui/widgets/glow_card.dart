import 'package:flutter/material.dart';

import '../tokens.dart';

/// Translucent card with a neon border and soft glow in [color].
class GlowCard extends StatelessWidget {
  const GlowCard({
    super.key,
    required this.color,
    required this.child,
    this.margin = const EdgeInsets.only(bottom: 12),
  });

  final Color color;
  final Widget child;
  final EdgeInsetsGeometry margin;

  static const _radius = BorderRadius.all(Radius.circular(16));

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Container(
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            color.withValues(alpha: 0.07),
            OpsColors.glass,
          ),
          borderRadius: _radius,
          border: Border.all(color: color.withValues(alpha: 0.75), width: 1.5),
          boxShadow: [
            BoxShadow(color: color.withValues(alpha: 0.28), blurRadius: 14),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}

/// Rounded square holding a tinted icon; the leading mark of a [GlowCard].
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    required this.color,
    this.size = 44,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(size * 0.27),
        border: Border.all(color: color.withValues(alpha: 0.6), width: 1.5),
      ),
      child: Icon(icon, color: color, size: size * 0.55),
    );
  }
}
