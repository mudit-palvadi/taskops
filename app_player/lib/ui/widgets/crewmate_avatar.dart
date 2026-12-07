import 'dart:math' show cos, sin;

import 'package:flutter/material.dart';

import '../tokens.dart';

/// An original helmeted-crewmate mascot, painted locally. No third-party
/// character assets are used.
class CrewmateAvatar extends StatelessWidget {
  const CrewmateAvatar({
    super.key,
    this.size = 40,
    this.teamColor = OpsColors.cyan,
    this.badge = false,
    this.imposter = false,
  });

  final double size;
  final Color teamColor;

  /// Draws a gold badge on the crewmate's chest.
  final bool badge;

  /// Draws an imposter bolt instead of the badge.
  final bool imposter;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(size),
          painter: _CrewmatePainter(
            teamColor: teamColor,
            badge: badge,
            imposter: imposter,
          ),
        ),
      ),
    );
  }
}

class _CrewmatePainter extends CustomPainter {
  const _CrewmatePainter({
    required this.teamColor,
    required this.badge,
    required this.imposter,
  });

  final Color teamColor;
  final bool badge;
  final bool imposter;

  @override
  void paint(Canvas canvas, Size size) {
    final shortest = size.shortestSide;
    final scale = shortest / 100;

    canvas.save();
    canvas.scale(scale, scale);

    final outlineWidth = 2.5 / scale;
    final outline = Paint()
      ..color = OpsColors.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = outlineWidth
      ..strokeJoin = StrokeJoin.round;

    var silhouette = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(24, 20, 58, 62),
          const Radius.circular(30),
        ),
      );
    silhouette = Path.combine(
      PathOperation.union,
      silhouette,
      Path()..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(9, 34, 21, 32),
          const Radius.circular(8),
        ),
      ),
    );
    silhouette = Path.combine(
      PathOperation.union,
      silhouette,
      Path()..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(30, 68, 19, 25),
          const Radius.circular(8),
        ),
      ),
    );
    silhouette = Path.combine(
      PathOperation.union,
      silhouette,
      Path()..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(58, 68, 19, 25),
          const Radius.circular(8),
        ),
      ),
    );

    canvas.drawPath(silhouette, Paint()..color = teamColor);
    canvas.drawPath(silhouette, outline);

    final visor = RRect.fromRectAndRadius(
      const Rect.fromLTWH(44, 26, 34, 28),
      const Radius.circular(14),
    );
    canvas.drawRRect(visor, Paint()..color = OpsColors.visor);
    canvas.drawRRect(
      visor,
      Paint()
        ..color = OpsColors.outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 / scale,
    );

    canvas.save();
    canvas.translate(53, 34);
    canvas.rotate(-0.35);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 13, 7),
        const Radius.circular(3.5),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.88),
    );
    canvas.restore();

    if (imposter) {
      final bolt = Path()
        ..moveTo(84, 58)
        ..lineTo(67, 84)
        ..lineTo(78, 84)
        ..lineTo(71, 99)
        ..lineTo(91, 72)
        ..lineTo(80, 72)
        ..close();
      canvas.drawPath(bolt, Paint()..color = OpsColors.red);
      canvas.drawPath(bolt, outline);
    } else if (badge) {
      const center = Offset(78, 76);
      canvas.drawCircle(center, 13, Paint()..color = OpsColors.gold);
      canvas.drawCircle(center, 13, outline);
      canvas.drawPath(
        _star(center, 8, 3.4),
        Paint()..color = OpsColors.outline,
      );
    }

    canvas.restore();
  }

  Path _star(Offset center, double outer, double inner) {
    final path = Path();
    const points = 5;
    for (var i = 0; i < points * 2; i++) {
      final radius = i.isEven ? outer : inner;
      final angle = -1.5707963267948966 + i * 3.141592653589793 / points;
      final point = Offset(
        center.dx + radius * cos(angle),
        center.dy + radius * sin(angle),
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return path..close();
  }

  @override
  bool shouldRepaint(_CrewmatePainter oldDelegate) {
    return oldDelegate.teamColor != teamColor ||
        oldDelegate.badge != badge ||
        oldDelegate.imposter != imposter;
  }
}
