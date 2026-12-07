import 'dart:math' show Random;

import 'package:flutter/material.dart';

import '../tokens.dart';

/// Static, deterministic starfield behind app content. The star pattern never
/// animates and is painted once.
class StarfieldBackground extends StatelessWidget {
  const StarfieldBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: OpsColors.space,
      child: RepaintBoundary(
        child: CustomPaint(painter: const StarfieldPainter(), child: child),
      ),
    );
  }
}

class StarfieldPainter extends CustomPainter {
  const StarfieldPainter();

  static const int starCount = 90;

  static final List<_Star> _stars = _buildStars();

  static List<_Star> _buildStars() {
    final random = Random(0x5EED);
    return List<_Star>.generate(starCount, (_) {
      final pick = random.nextDouble();
      final color = pick > 0.9
          ? OpsColors.cyan
          : pick > 0.62
          ? OpsColors.text
          : OpsColors.muted;
      return _Star(
        dx: random.nextDouble(),
        dy: random.nextDouble(),
        radius: 0.5 + random.nextDouble() * 1.1,
        opacity: 0.25 + random.nextDouble() * 0.5,
        color: color,
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final star in _stars) {
      paint.color = star.color.withValues(alpha: star.opacity);
      canvas.drawCircle(
        Offset(star.dx * size.width, star.dy * size.height),
        star.radius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant StarfieldPainter oldDelegate) => false;
}

class _Star {
  const _Star({
    required this.dx,
    required this.dy,
    required this.radius,
    required this.opacity,
    required this.color,
  });

  final double dx;
  final double dy;
  final double radius;
  final double opacity;
  final Color color;
}
