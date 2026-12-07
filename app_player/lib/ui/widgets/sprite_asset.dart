import 'package:flutter/material.dart';

import '../tokens.dart';

/// Pixel-art sprite loaded from the bundled asset directory.
///
/// Uses nearest-neighbour scaling so 128px art stays crisp, and never throws
/// when an asset is missing or still decoding: the fallback builder is used.
class SpriteAsset extends StatelessWidget {
  const SpriteAsset(
    this.asset, {
    super.key,
    this.size,
    this.width,
    this.height,
    this.semanticLabel,
    this.errorBuilder,
  });

  final String asset;
  final double? size;
  final double? width;
  final double? height;
  final String? semanticLabel;
  final Widget Function(BuildContext, Object, StackTrace?)? errorBuilder;

  @override
  Widget build(BuildContext context) {
    final resolvedWidth = width ?? size;
    final resolvedHeight = height ?? size;

    return Image.asset(
      asset,
      width: resolvedWidth,
      height: resolvedHeight,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
      gaplessPlayback: true,
      semanticLabel: semanticLabel,
      errorBuilder:
          errorBuilder ??
          (context, error, stackTrace) => SizedBox(
            width: resolvedWidth ?? resolvedHeight ?? 24,
            height: resolvedHeight ?? resolvedWidth ?? 24,
            child: const Icon(
              Icons.broken_image_outlined,
              color: OpsColors.muted,
              size: 24,
            ),
          ),
    );
  }
}
