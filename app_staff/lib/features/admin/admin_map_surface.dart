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

const _zoneSource = 'admin-map-zones';
const _zoneFillLayer = 'admin-map-zone-fill';
const _zoneLineLayer = 'admin-map-zone-line';
const _zoneLabelLayer = 'admin-map-zone-label';
const _lootboxSource = 'admin-map-lootboxes';
const _lootboxHaloLayer = 'admin-map-lootbox-halo';
const _lootboxDotLayer = 'admin-map-lootbox-dot';
const _lootboxLabelLayer = 'admin-map-lootbox-label';
const _taskSource = 'admin-map-tasks';
const _taskHaloLayer = 'admin-map-task-halo';
const _taskDotLayer = 'admin-map-task-dot';
const _taskLabelLayer = 'admin-map-task-label';
const _stationSource = 'admin-map-stations';
const _stationDotLayer = 'admin-map-station-dot';
const _stationLabelLayer = 'admin-map-station-label';
const _teamSource = 'admin-team-positions';
const _teamHaloLayer = 'admin-team-halo';
const _teamDotLayer = 'admin-team-dot';
const _teamLabelLayer = 'admin-team-label';

/// The real Mapbox surface for the admin live map. It draws zone boundaries,
/// every lootbox, exact riddle points, stations, and one dot per reporting
/// team. Read-only.
class AdminMapboxSurface extends StatefulWidget {
  const AdminMapboxSurface({
    super.key,
    required this.scene,
    required this.now,
    this.onError,
  });

  final AdminMapScene scene;
  final DateTime now;
  final ValueChanged<String>? onError;

  @override
  State<AdminMapboxSurface> createState() => _AdminMapboxSurfaceState();
}

class _AdminMapboxSurfaceState extends State<AdminMapboxSurface> {
  MapboxMap? _map;
  bool _styleReady = false;
  bool _sourcesReady = false;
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
    if (widget.scene != oldWidget.scene) {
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
        _sourcesReady = false;
        _layersReady = false;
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
    final data = <String, String>{
      _zoneSource: _zoneGeoJson(),
      _lootboxSource: _lootboxGeoJson(),
      _taskSource: _taskGeoJson(),
      _stationSource: _stationGeoJson(),
      _teamSource: _teamGeoJson(),
    };

    if (!_sourcesReady) {
      for (final entry in data.entries) {
        if (!await _sourceExists(map, entry.key)) {
          await map.addSource(GeoJsonSource(id: entry.key, data: entry.value));
        } else {
          await map.setStyleSourceProperty(entry.key, 'data', entry.value);
        }
      }
      _sourcesReady = true;
    } else {
      for (final entry in data.entries) {
        await map.setStyleSourceProperty(entry.key, 'data', entry.value);
      }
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
      FillLayer(id: _zoneFillLayer, sourceId: _zoneSource)
        ..fillColorExpression = const [
          'case',
          [
            '==',
            ['get', 'blackout'],
            true,
          ],
          '#EF4444',
          '#3FA9F5',
        ]
        ..fillOpacity = 0.10,
    );
    await _addLayerIfMissing(
      map,
      LineLayer(id: _zoneLineLayer, sourceId: _zoneSource)
        ..lineColorExpression = const [
          'case',
          [
            '==',
            ['get', 'blackout'],
            true,
          ],
          '#EF4444',
          '#3FA9F5',
        ]
        ..lineOpacity = 0.45
        ..lineWidth = 1.2,
    );
    await _addLayerIfMissing(
      map,
      SymbolLayer(id: _zoneLabelLayer, sourceId: _zoneSource)
        ..textFieldExpression = const ['get', 'label']
        ..textSize = 9
        ..textColor = 0xFFCBD5E1
        ..textHaloColor = 0xFF0F172A
        ..textHaloWidth = 1.4
        ..textAllowOverlap = true
        ..textIgnorePlacement = true,
    );

    await _addLayerIfMissing(
      map,
      CircleLayer(id: _lootboxHaloLayer, sourceId: _lootboxSource)
        ..circleColorExpression = _lootboxColorExpression
        ..circleOpacity = 0.22
        ..circleRadius = 10,
    );
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _lootboxDotLayer, sourceId: _lootboxSource)
        ..circleColorExpression = _lootboxColorExpression
        ..circleRadius = 5
        ..circleStrokeColor = 0xFFFFFFFF
        ..circleStrokeWidth = 1.5,
    );

    await _addLayerIfMissing(
      map,
      CircleLayer(id: _taskHaloLayer, sourceId: _taskSource)
        ..circleColor = 0x3322C55E
        ..circleRadius = 13,
    );
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _taskDotLayer, sourceId: _taskSource)
        ..circleColor = 0xFF22C55E
        ..circleRadius = 7
        ..circleStrokeColor = 0xFFFFFFFF
        ..circleStrokeWidth = 1.5,
    );

    await _addLayerIfMissing(
      map,
      CircleLayer(id: _stationDotLayer, sourceId: _stationSource)
        ..circleColor = 0xFFF8FAFC
        ..circleRadius = 6
        ..circleStrokeColor = 0xFF0EA5E9
        ..circleStrokeWidth = 2,
    );

    await _addLayerIfMissing(
      map,
      CircleLayer(id: _teamHaloLayer, sourceId: _teamSource)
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
      CircleLayer(id: _teamDotLayer, sourceId: _teamSource)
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
      SymbolLayer(id: _lootboxLabelLayer, sourceId: _lootboxSource)
        ..textFieldExpression = const ['get', 'label']
        ..textSize = 9
        ..textColor = 0xFFFDE68A
        ..textHaloColor = 0xFF111827
        ..textHaloWidth = 1.2
        ..textOffset = const [0, 1.2]
        ..textOptional = true,
    );
    await _addLayerIfMissing(
      map,
      SymbolLayer(id: _taskLabelLayer, sourceId: _taskSource)
        ..textFieldExpression = const ['get', 'label']
        ..textSize = 10
        ..textColor = 0xFF86EFAC
        ..textHaloColor = 0xFF111827
        ..textHaloWidth = 1.2
        ..textOffset = const [0, 1.5]
        ..textOptional = true,
    );
    await _addLayerIfMissing(
      map,
      SymbolLayer(id: _stationLabelLayer, sourceId: _stationSource)
        ..textFieldExpression = const ['get', 'label']
        ..textSize = 9
        ..textColor = 0xFFBAE6FD
        ..textHaloColor = 0xFF111827
        ..textHaloWidth = 1.2
        ..textOffset = const [0, 1.3]
        ..textOptional = true,
    );
    await _addLayerIfMissing(
      map,
      SymbolLayer(id: _teamLabelLayer, sourceId: _teamSource)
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

  static const _lootboxColorExpression = [
    'case',
    [
      '==',
      ['get', 'status'],
      'claimed',
    ],
    '#6B7280',
    [
      '==',
      ['get', 'tier'],
      'rare',
    ],
    '#A855F7',
    '#F5A623',
  ];

  String _zoneGeoJson() {
    return _collection([
      for (final zone in widget.scene.zones)
        {
          'type': 'Feature',
          'geometry': zone.geometry,
          'properties': {
            'id': zone.id,
            'label': zone.label,
            'blackout': zone.isBlackedOut(widget.now),
          },
        },
    ]);
  }

  String _lootboxGeoJson() {
    return _collection([
      for (final box in widget.scene.lootboxes)
        _pointFeature(box.lng, box.lat, {
          'id': box.id,
          'label': box.mapLabel,
          'tier': box.tier,
          'status': box.status,
          'zone': box.zoneLabel,
        }),
    ]);
  }

  String _taskGeoJson() {
    return _collection([
      for (final task in widget.scene.tasks)
        _pointFeature(task.lng, task.lat, {
          'id': task.id,
          'label': 'Riddle · ${task.zoneLabel}',
          'gate_required': task.gateRequired,
        }),
    ]);
  }

  String _stationGeoJson() {
    return _collection([
      for (final station in widget.scene.stations)
        _pointFeature(station.lng, station.lat, {
          'id': station.id,
          'label': station.mapLabel,
          'volunteer_count': station.volunteerCount,
        }),
    ]);
  }

  String _teamGeoJson() {
    return _collection([
      for (final position in widget.scene.positions)
        _pointFeature(position.lng, position.lat, {
          'team_id': position.teamId,
          'name': position.name,
          'label': '${position.name} · ${_age(position, widget.now)}',
          'color': position.color,
          'is_imposter': position.isImposter,
        }),
    ]);
  }

  String _collection(List<Map<String, Object?>> features) {
    return jsonEncode({'type': 'FeatureCollection', 'features': features});
  }

  Map<String, Object?> _pointFeature(
    double lng,
    double lat,
    Map<String, Object?> properties,
  ) {
    return {
      'type': 'Feature',
      'geometry': {
        'type': 'Point',
        'coordinates': [lng, lat],
      },
      'properties': properties,
    };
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
