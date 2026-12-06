import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'admin_campus.dart';
import 'admin_console_models.dart';

/// A public (`pk.`) Mapbox token. The admin live map only mounts when this is
/// supplied at build time; otherwise the screen keeps its lightweight canvas.
const mapboxAccessToken = String.fromEnvironment('MAPBOX_ACCESS_TOKEN');

bool get isMapboxConfigured => mapboxAccessToken.startsWith('pk.');

const _source = 'admin-team-positions';
const _haloLayer = 'admin-team-halo';
const _dotLayer = 'admin-team-dot';
const _labelLayer = 'admin-team-label';

/// The real Mapbox surface for the admin live map. It renders one coloured
/// dot per reporting team with a name/age label and is read-only.
class AdminMapboxSurface extends StatefulWidget {
  const AdminMapboxSurface({
    super.key,
    required this.positions,
    required this.now,
    this.onError,
  });

  final List<AdminPosition> positions;
  final DateTime now;
  final ValueChanged<String>? onError;

  @override
  State<AdminMapboxSurface> createState() => _AdminMapboxSurfaceState();
}

class _AdminMapboxSurfaceState extends State<AdminMapboxSurface> {
  MapboxMap? _map;
  bool _styleReady = false;
  bool _sourceReady = false;
  bool _layersReady = false;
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
  void didUpdateWidget(covariant AdminMapboxSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.positions != oldWidget.positions) {
      unawaited(_apply());
    }
  }

  @override
  Widget build(BuildContext context) {
    return MapWidget(
      key: const ValueKey('admin-mapbox'),
      styleUri: MapboxStyles.STANDARD,
      onMapCreated: (map) {
        _map = map;
        unawaited(_lockToCampus(map));
      },
      onStyleLoadedListener: (data) async {
        _styleReady = true;
        final map = _map;
        if (map != null) {
          try {
            await map.setStyleImportConfigProperty(
              'basemap',
              'lightPreset',
              'night',
            );
          } catch (_) {
            // The night preset is cosmetic; older styles may reject it.
          }
        }
        await _apply();
      },
      onMapLoadErrorListener: (data) {
        widget.onError?.call(data.message);
      },
    );
  }

  Future<void> _lockToCampus(MapboxMap map) async {
    try {
      await map.setBounds(
        CameraBoundsOptions(
          bounds: CoordinateBounds(
            southwest: Point(
              coordinates: Position(
                adminCampusWest - adminCampusBoundsMargin,
                adminCampusSouth - adminCampusBoundsMargin,
              ),
            ),
            northeast: Point(
              coordinates: Position(
                adminCampusEast + adminCampusBoundsMargin,
                adminCampusNorth + adminCampusBoundsMargin,
              ),
            ),
            infiniteBounds: false,
          ),
          minZoom: adminCampusZoom,
          maxZoom: adminCampusMaxZoom,
        ),
      );
      await map.setCamera(
        CameraOptions(
          center: Point(
            coordinates: Position(adminCampusCenterLng, adminCampusCenterLat),
          ),
          zoom: adminCampusZoom,
        ),
      );
    } catch (error) {
      widget.onError?.call('Could not lock the map to the campus.');
    }
  }

  Future<void> _apply() async {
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
    } catch (error) {
      widget.onError?.call('Could not update the map markers.');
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
      }
      _sourceReady = true;
    } else {
      await map.setStyleSourceProperty(_source, 'data', data);
    }

    if (!_layersReady) {
      await _addLayers(map);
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

  Future<void> _addLayers(MapboxMap map) async {
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _haloLayer, sourceId: _source)
        ..filter = const [
          '==',
          ['get', 'is_imposter'],
          true,
        ]
        ..circleColor = 0x66EF4444
        ..circleRadius = 16,
    );
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _dotLayer, sourceId: _source)
        ..circleColorExpression = const [
          'to-color',
          ['get', 'color'],
        ]
        ..circleRadius = 8
        ..circleStrokeColor = 0xFFFFFFFF
        ..circleStrokeWidth = 2,
    );
    await _addLayerIfMissing(
      map,
      SymbolLayer(id: _labelLayer, sourceId: _source)
        ..textFieldExpression = const ['get', 'label']
        ..textSize = 11
        ..textColor = 0xFFFFFFFF
        ..textHaloColor = 0xFF111827
        ..textHaloWidth = 1.4
        ..textOffset = const [0, 1.4]
        ..textAllowOverlap = true
        ..textIgnorePlacement = true,
    );
  }

  String _geoJson() {
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': [
        for (final position in widget.positions)
          {
            'type': 'Feature',
            'geometry': {
              'type': 'Point',
              'coordinates': [position.lng, position.lat],
            },
            'properties': {
              'team_id': position.teamId,
              'name': position.name,
              'label': '${position.name} · ${_age(position, widget.now)}',
              'color': position.color,
              'is_imposter': position.isImposter,
            },
          },
      ],
    });
  }
}

String _age(AdminPosition position, DateTime now) {
  final updated = position.updatedAt;
  if (updated == null) return 'no timestamp';
  final delta = now.toUtc().difference(updated.toUtc());
  if (delta.isNegative || delta.inSeconds < 5) return 'just now';
  if (delta.inSeconds < 60) return '${delta.inSeconds}s ago';
  if (delta.inMinutes < 60) return '${delta.inMinutes}m ago';
  return '${delta.inHours}h ago';
}
