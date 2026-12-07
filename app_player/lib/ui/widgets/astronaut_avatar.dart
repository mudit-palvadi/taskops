import 'package:flutter/material.dart';

import 'crewmate_avatar.dart';
import 'sprite_asset.dart';

/// Bundled pixel astronaut, chosen from the team colour's hue.
///
/// Imposters always use the red recolour. If a sprite cannot be loaded the
/// original crewmate painter takes over.
class AstronautAvatar extends StatelessWidget {
  const AstronautAvatar({
    super.key,
    required this.teamColor,
    this.imposter = false,
    this.size = 40,
  });

  final Color teamColor;
  final bool imposter;
  final double size;

  static const _lyra = 'assets/sprites/astronaut_lyra.png';
  static const _rex = 'assets/sprites/astronaut_rex.png';
  static const _nova = 'assets/sprites/astronaut_nova.png';
  static const _kai = 'assets/sprites/astronaut_kai.png';
  static const _imposterAsset = 'assets/sprites/astronaut_imposter.png';

  String get _asset {
    if (imposter) return _imposterAsset;

    final hsv = HSVColor.fromColor(teamColor);
    if (hsv.saturation < 0.08) return _kai;

    const targets = <String, double>{
      _lyra: 330, // pink / magenta
      _rex: 45, // orange / yellow
      _nova: 165, // teal / green / cyan
      _kai: 235, // blue / purple
    };

    var best = _kai;
    var bestDistance = double.infinity;
    for (final entry in targets.entries) {
      final raw = (hsv.hue - entry.value).abs() % 360;
      final distance = raw > 180 ? 360 - raw : raw;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = entry.key;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    return SpriteAsset(
      _asset,
      size: size,
      errorBuilder: (context, error, stackTrace) =>
          CrewmateAvatar(size: size, teamColor: teamColor, imposter: imposter),
    );
  }
}
