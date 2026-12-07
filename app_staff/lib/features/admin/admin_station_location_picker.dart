import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;

import 'admin_campus.dart';
import 'admin_map_surface.dart' show isMapboxConfigured, mapboxAccessToken;

/// A station position chosen on the map.
class StationLocation {
  const StationLocation({required this.lat, required this.lng});

  final double lat;
  final double lng;

  String get label => '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}';
}

typedef StationLocationPicker = Future<StationLocation?> Function(
  BuildContext context,
  StationLocation initial,
);

Future<StationLocation?> showStationLocationPicker(
  BuildContext context,
  StationLocation initial,
) {
  return Navigator.of(context).push<StationLocation>(
    MaterialPageRoute(
      builder: (_) => StationLocationPickerScreen(initial: initial),
    ),
  );
}

class StationLocationPickerScreen extends StatefulWidget {
  const StationLocationPickerScreen({super.key, required this.initial});

  final StationLocation initial;

  @override
  State<StationLocationPickerScreen> createState() =>
      _StationLocationPickerScreenState();
}

class _StationLocationPickerScreenState
    extends State<StationLocationPickerScreen> {
  late StationLocation _selected = widget.initial;

  void _select(StationLocation location) {
    setState(() {
      _selected = _clampToCampus(location);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Station location')),
      body: Stack(
        children: [
          Positioned.fill(
            child: isMapboxConfigured
                ? _MapboxLocationSurface(
                    selected: _selected,
                    onSelected: _select,
                  )
                : _CanvasLocationSurface(
                    selected: _selected,
                    onSelected: _select,
                  ),
          ),
          if (!isMapboxConfigured)
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Card(
                key: const Key('station_picker_fallback'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Fallback campus canvas. Set MAPBOX_ACCESS_TOKEN to pick '
                    'on the real basemap.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Tap the map to move the station pin. Campus only.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _selected.label,
                      key: const Key('station_picker_value'),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            key: const Key('station_picker_cancel'),
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            key: const Key('station_picker_confirm'),
                            onPressed: () =>
                                Navigator.of(context).pop(_selected),
                            child: const Text('Use location'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

StationLocation _clampToCampus(StationLocation location) {
  return StationLocation(
    lat: location.lat.clamp(adminCampusSouth, adminCampusNorth).toDouble(),
    lng: location.lng.clamp(adminCampusWest, adminCampusEast).toDouble(),
  );
}

class _MapboxLocationSurface extends StatefulWidget {
  const _MapboxLocationSurface({
    required this.selected,
    required this.onSelected,
  });

  final StationLocation selected;
  final ValueChanged<StationLocation> onSelected;

  @override
  State<_MapboxLocationSurface> createState() => _MapboxLocationSurfaceState();
}

class _MapboxLocationSurfaceState extends State<_MapboxLocationSurface> {
  static const _source = 'station-location-picker-marker';
  static const _markerLayer = 'station-location-picker-marker-dot';
  static const _labelLayer = 'station-location-picker-marker-label';

  MapboxMap? _map;
  bool _styleReady = false;
  bool _sourceReady = false;
  bool _layersReady = false;
  bool _interactionReady = false;
  bool _applying = false;
  bool _pending = false;

  @override
  void initState() {
    super.initState();
    if (mapboxAccessToken.isNotEmpty) {
      MapboxOptions.setAccessToken(mapboxAccessToken);
    }
  }

  @override
  void didUpdateWidget(covariant _MapboxLocationSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected != oldWidget.selected) {
      unawaited(_applyMarker());
    }
  }

  @override
  Widget build(BuildContext context) {
    return MapWidget(
      key: const ValueKey('station-location-mapbox'),
      styleUri: MapboxStyles.STANDARD,
      onMapCreated: (map) {
        _map = map;
        unawaited(_configure(map));
      },
      onStyleLoadedListener: (data) async {
        _styleReady = true;
        _sourceReady = false;
        _layersReady = false;
        _addTapInteraction();
        await _applyMarker();
      },
      onMapLoadErrorListener: (data) {
        // The picker still works on the fallback canvas.
      },
    );
  }

  Future<void> _configure(MapboxMap map) async {
    try {
      await map.setCamera(
        CameraOptions(
          center: Point(
            coordinates: Position(widget.selected.lng, widget.selected.lat),
          ),
          zoom: 18.2,
        ),
      );
    } catch (_) {
      // The fallback canvas remains available if the map cannot load.
    }
  }

  void _addTapInteraction() {
    if (_interactionReady) return;
    final map = _map;
    if (map == null) return;
    try {
      map.addInteraction(
        TapInteraction.onMap((context) {
          final position = context.point.coordinates;
          widget.onSelected(
            StationLocation(
              lat: position.lat.toDouble(),
              lng: position.lng.toDouble(),
            ),
          );
        }),
        interactionID: 'station-location-picker-tap',
      );
      _interactionReady = true;
    } catch (_) {
      // Taps still work on the fallback canvas.
    }
  }

  Future<void> _applyMarker() async {
    if (!_styleReady || _map == null) return;
    if (_applying) {
      _pending = true;
      return;
    }
    _applying = true;
    try {
      do {
        _pending = false;
        await _applyOnce();
      } while (_pending && mounted);
    } catch (_) {
      // A marker failure should not make the picker unusable.
    } finally {
      _applying = false;
    }
  }

  Future<void> _applyOnce() async {
    final map = _map;
    if (map == null) return;
    final data = _geoJson();

    if (!_sourceReady) {
      if (!await _sourceExists(map, _source)) {
        await map.addSource(GeoJsonSource(id: _source, data: data));
      } else {
        await map.setStyleSourceProperty(_source, 'data', data);
      }
      _sourceReady = true;
    } else {
      await map.setStyleSourceProperty(_source, 'data', data);
    }

    if (!_layersReady) {
      await _addLayerIfMissing(
        map,
        CircleLayer(id: _markerLayer, sourceId: _source)
          ..circleColor = 0xFF22C55E
          ..circleRadius = 9
          ..circleStrokeColor = 0xFFFFFFFF
          ..circleStrokeWidth = 3,
      );
      await _addLayerIfMissing(
        map,
        SymbolLayer(id: _labelLayer, sourceId: _source)
          ..textFieldExpression = const ['get', 'label']
          ..textSize = 11
          ..textColor = 0xFFFFFFFF
          ..textHaloColor = 0xFF111827
          ..textHaloWidth = 1.4
          ..textOffset = const [0, 1.6],
      );
      _layersReady = true;
    }
  }

  Future<bool> _sourceExists(MapboxMap map, String id) async {
    try {
      return await map.getSource(id) != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> _addLayerIfMissing(MapboxMap map, Layer layer) async {
    try {
      if (await map.getLayer(layer.id) == null) {
        await map.addLayer(layer);
      }
    } catch (_) {
      await map.addLayer(layer);
    }
  }

  String _geoJson() {
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'geometry': {
            'type': 'Point',
            'coordinates': [widget.selected.lng, widget.selected.lat],
          },
          'properties': {'label': 'Station location'},
        },
      ],
    });
  }
}

class _CanvasLocationSurface extends StatelessWidget {
  const _CanvasLocationSurface({
    required this.selected,
    required this.onSelected,
  });

  final StationLocation selected;
  final ValueChanged<StationLocation> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          key: const Key('station_picker_canvas'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) =>
              onSelected(_locationForOffset(details.localPosition, size)),
          child: CustomPaint(
            painter: _CanvasLocationPainter(
              selected: selected,
              background: theme.colorScheme.surfaceContainerHighest,
              grid: theme.colorScheme.outlineVariant,
              label: theme.colorScheme.onSurface,
            ),
            size: Size.infinite,
          ),
        );
      },
    );
  }
}

StationLocation _locationForOffset(Offset offset, Size size) {
  const padding = 24.0;
  final width = math.max(size.width - padding * 2, 1.0);
  final height = math.max(size.height - padding * 2, 1.0);
  final dx = (offset.dx - padding).clamp(0.0, width);
  final dy = (offset.dy - padding).clamp(0.0, height);
  return StationLocation(
    lat: adminCampusNorth - dy / height * (adminCampusNorth - adminCampusSouth),
    lng: adminCampusWest + dx / width * (adminCampusEast - adminCampusWest),
  );
}

class _CanvasLocationPainter extends CustomPainter {
  _CanvasLocationPainter({
    required this.selected,
    required this.background,
    required this.grid,
    required this.label,
  });

  final StationLocation selected;
  final Color background;
  final Color grid;
  final Color label;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);

    const padding = 24.0;
    final width = math.max(size.width - padding * 2, 1.0);
    final height = math.max(size.height - padding * 2, 1.0);
    final gridPaint = Paint()
      ..color = grid.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final x = padding + width * i / 4;
      final y = padding + height * i / 4;
      canvas.drawLine(
        Offset(x, padding),
        Offset(x, padding + height),
        gridPaint,
      );
      canvas.drawLine(
        Offset(padding, y),
        Offset(padding + width, y),
        gridPaint,
      );
    }

    final point = Offset(
      padding +
          (selected.lng - adminCampusWest) /
              (adminCampusEast - adminCampusWest) *
              width,
      padding +
          (adminCampusNorth - selected.lat) /
              (adminCampusNorth - adminCampusSouth) *
              height,
    );
    canvas.drawCircle(point, 11, Paint()..color = const Color(0x3322C55E));
    canvas.drawCircle(point, 7, Paint()..color = const Color(0xFF22C55E));
    canvas.drawCircle(
      point,
      7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xFFFFFFFF),
    );

    final painter = TextPainter(
      text: TextSpan(
        text: 'Station location',
        style: TextStyle(color: label, fontSize: 11),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 160);
    painter.paint(canvas, point + const Offset(12, -20));
  }

  @override
  bool shouldRepaint(_CanvasLocationPainter oldDelegate) =>
      oldDelegate.selected != selected;
}
