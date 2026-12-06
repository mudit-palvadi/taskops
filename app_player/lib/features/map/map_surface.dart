import 'package:flutter/widgets.dart';

import 'map_render_model.dart';

class MapRecenterController extends ChangeNotifier {
  void recenter() => notifyListeners();
}

class MapSurfaceFailure implements Exception {
  const MapSurfaceFailure(this.message, {this.fatal = false});

  final String message;
  final bool fatal;

  @override
  String toString() => message;
}

typedef MapSurfaceBuilder = Widget Function({
  required MapRenderModel model,
  required MapRecenterController controller,
  required ValueChanged<String> onZoneTap,
  required ValueChanged<String> onLootboxTap,
  required ValueChanged<String> onMeltdownSiteTap,
  required ValueChanged<Object> onError,
  required VoidCallback onReady,
});
