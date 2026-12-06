import 'package:flutter/material.dart';
import 'package:player/features/map/map_render_model.dart';
import 'package:player/features/map/map_surface.dart';

class FakeMapSurface extends StatelessWidget {
  const FakeMapSurface({
    super.key,
    required this.model,
    required this.onZoneTap,
    required this.onLootboxTap,
    required this.onMeltdownSiteTap,
    required this.onError,
  });

  final MapRenderModel model;
  final ValueChanged<String> onZoneTap;
  final ValueChanged<String> onLootboxTap;
  final ValueChanged<String> onMeltdownSiteTap;
  final ValueChanged<Object> onError;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      key: const Key('fake_map_surface'),
      color: const Color(0xFFE5E7EB),
      child: const Center(child: Text('Fake map')),
    );
  }
}

Widget fakeMapSurfaceBuilder({
  required MapRenderModel model,
  required MapRecenterController controller,
  required ValueChanged<String> onZoneTap,
  required ValueChanged<String> onLootboxTap,
  required ValueChanged<String> onMeltdownSiteTap,
  required ValueChanged<Object> onError,
  required VoidCallback onReady,
}) {
  return FakeMapSurface(
    model: model,
    onZoneTap: onZoneTap,
    onLootboxTap: onLootboxTap,
    onMeltdownSiteTap: onMeltdownSiteTap,
    onError: onError,
  );
}
