import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'map_render_model.dart';
import 'map_surface.dart';

const mapboxAccessToken = String.fromEnvironment('MAPBOX_ACCESS_TOKEN');

/// Only a public (`pk.`) token may be used in the client. Secret (`sk.`) and
/// temporary (`tk.`) tokens are rejected before the platform map is built.
bool get isMapboxConfigured => mapboxAccessToken.startsWith('pk.');

const _zonesSource = 'to5-zones';
const _selfSource = 'to5-self';
const _accuracySource = 'to5-self-accuracy';
const _tasksSource = 'to5-tasks';
const _lootboxesSource = 'to5-lootboxes';

const _zonesFillLayer = 'to5-zones-fill';
const _zonesLineLayer = 'to5-zones-line';
const _zonesSelectedLayer = 'to5-zones-selected-line';
const _accuracyFillLayer = 'to5-self-accuracy-fill';
const _accuracyLineLayer = 'to5-self-accuracy-line';
const _arrivedLayer = 'to5-arrived';
const _flagsLayer = 'to5-flags';
const _lootboxAvailableLayer = 'to5-lootboxes-available';
const _lootboxLootedLayer = 'to5-lootboxes-looted';
const _selfLayer = 'to5-self';

/// The real Mapbox surface. Only constructed when a public token is supplied
/// through `--dart-define=MAPBOX_ACCESS_TOKEN=...`.
class MapboxMapSurface extends StatefulWidget {
  const MapboxMapSurface({
    super.key,
    required this.model,
    required this.controller,
    required this.onZoneTap,
    required this.onError,
    required this.onReady,
    required this.accessToken,
  });

  final MapRenderModel model;
  final MapRecenterController controller;
  final ValueChanged<String> onZoneTap;
  final ValueChanged<Object> onError;
  final VoidCallback onReady;
  final String accessToken;

  @override
  State<MapboxMapSurface> createState() => _MapboxMapSurfaceState();
}

class _MapboxMapSurfaceState extends State<MapboxMapSurface> {
  MapboxMap? _map;
  bool _styleReady = false;
  bool _sourcesReady = false;
  bool _layersReady = false;
  bool _cameraSet = false;
  bool _applying = false;
  late final MapCamera? _initialCamera;
  MapRenderModel? _pending;

  @override
  void initState() {
    super.initState();
    _initialCamera = widget.model.camera;
    if (widget.accessToken.isNotEmpty) {
      MapboxOptions.setAccessToken(widget.accessToken);
    }
    widget.controller.addListener(_recenter);
  }

  @override
  void didUpdateWidget(covariant MapboxMapSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.model != oldWidget.model) {
      unawaited(_applyModel(widget.model));
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_recenter);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _initialCamera;
    return MapWidget(
      key: const ValueKey('taskops-map'),
      styleUri: MapboxStyles.STANDARD,
      viewport: CameraViewportState(
        center: Point(
          coordinates: Position(camera?.lng ?? 0, camera?.lat ?? 0),
        ),
        zoom: camera?.zoom ?? 1,
      ),
      onMapCreated: _onMapCreated,
      onStyleLoadedListener: _onStyleLoaded,
      onMapLoadErrorListener: (data) {
        widget.onError(MapSurfaceFailure(data.message, fatal: true));
      },
    );
  }

  void _onMapCreated(MapboxMap map) {
    _map = map;
    map.addInteraction(
      TapInteraction.onMap((context) {
        unawaited(_onTap(context));
      }),
      interactionID: 'to5-zone-tap',
    );
  }

  Future<void> _onStyleLoaded(StyleLoadedEventData data) async {
    _styleReady = true;
    await _applyModel(widget.model, fit: true);
  }

  Future<void> _onTap(MapContentGestureContext context) async {
    final map = _map;
    if (map == null) return;

    try {
      final hits = await map.queryRenderedFeatures(
        RenderedQueryGeometry.fromScreenCoordinate(context.touchPosition),
        RenderedQueryOptions(layerIds: const [_zonesFillLayer]),
      );
      for (final hit in hits) {
        final properties = hit?.queriedFeature.feature['properties'];
        if (properties is Map) {
          final id = properties['zone_id'];
          if (id is String) {
            widget.onZoneTap(id);
            return;
          }
        }
      }
    } catch (error, stackTrace) {
      debugPrint('Map tap error: $error\n$stackTrace');
    }
  }

  void _recenter() {
    final map = _map;
    final camera = widget.model.camera;
    if (map == null || camera == null) return;
    unawaited(
      map.setCamera(
        CameraOptions(
          center: Point(coordinates: Position(camera.lng, camera.lat)),
          zoom: camera.zoom,
        ),
      ),
    );
  }

  Future<void> _applyModel(MapRenderModel model, {bool fit = false}) async {
    if (!_styleReady || _map == null) {
      _pending = model;
      return;
    }

    _pending = model;
    if (_applying) return;

    _applying = true;
    try {
      while (_pending != null && _styleReady && _map != null) {
        final next = _pending!;
        _pending = null;
        await _apply(next, fit: fit);
        widget.onReady();
        fit = false;
      }
    } catch (error, stackTrace) {
      debugPrint('Map layer error: $error\n$stackTrace');
      widget.onError(MapSurfaceFailure(error.toString()));
    } finally {
      _applying = false;
    }
  }

  Future<void> _apply(MapRenderModel model, {required bool fit}) async {
    final map = _map;
    if (map == null) return;

    if (!_sourcesReady) {
      await _ensureSource(
        map,
        GeoJsonSource(id: _zonesSource, data: model.zonesGeoJson),
      );
      await _ensureSource(
        map,
        GeoJsonSource(id: _selfSource, data: model.selfGeoJson),
      );
      await _ensureSource(
        map,
        GeoJsonSource(id: _accuracySource, data: model.accuracyGeoJson),
      );
      await _ensureSource(
        map,
        GeoJsonSource(id: _tasksSource, data: model.tasksGeoJson),
      );
      await _ensureSource(
        map,
        GeoJsonSource(id: _lootboxesSource, data: model.lootboxesGeoJson),
      );
      _sourcesReady = true;
    } else {
      await map.updateSource(
        GeoJsonSource(id: _zonesSource, data: model.zonesGeoJson),
      );
      await map.updateSource(
        GeoJsonSource(id: _selfSource, data: model.selfGeoJson),
      );
      await map.updateSource(
        GeoJsonSource(id: _accuracySource, data: model.accuracyGeoJson),
      );
      await map.updateSource(
        GeoJsonSource(id: _tasksSource, data: model.tasksGeoJson),
      );
      await map.updateSource(
        GeoJsonSource(id: _lootboxesSource, data: model.lootboxesGeoJson),
      );
    }

    if (!_layersReady) {
      await _addLayers(map);
      _layersReady = true;
    }

    if (model.camera != null && (fit || !_cameraSet)) {
      final camera = model.camera!;
      await map.setCamera(
        CameraOptions(
          center: Point(coordinates: Position(camera.lng, camera.lat)),
          zoom: camera.zoom,
        ),
      );
      _cameraSet = true;
    }
  }

  Future<void> _ensureSource(MapboxMap map, Source source) async {
    if (!await _sourceExists(map, source.id)) {
      await map.addSource(source);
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
    if (!await _layerExists(map, layer.id)) {
      await map.addLayer(layer);
    }
  }

  Future<bool> _layerExists(MapboxMap map, String id) async {
    try {
      return await map.getLayer(id) != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> _addLayers(MapboxMap map) async {
    await _addLayerIfMissing(
      map,
      FillLayer(id: _zonesFillLayer, sourceId: _zonesSource)
        ..fillColorExpression = const [
          'match',
          ['get', 'visual'],
          'blacked_out',
          '#111827',
          'unread',
          '#F59E0B',
          'revealed',
          '#10B981',
          '#3B82F6',
        ]
        ..fillOpacity = 0.32,
    );
    await _addLayerIfMissing(
      map,
      LineLayer(id: _zonesLineLayer, sourceId: _zonesSource)
        ..lineColorExpression = const [
          'match',
          ['get', 'visual'],
          'blacked_out',
          '#111827',
          'unread',
          '#B45309',
          'revealed',
          '#047857',
          '#1D4ED8',
        ]
        ..lineWidth = 1.5,
    );
    await _addLayerIfMissing(
      map,
      LineLayer(id: _zonesSelectedLayer, sourceId: _zonesSource)
        ..filter = const [
          '==',
          ['get', 'selected'],
          true,
        ]
        ..lineColor = 0xFFFFFFFF
        ..lineWidth = 4,
    );
    await _addLayerIfMissing(
      map,
      FillLayer(id: _accuracyFillLayer, sourceId: _accuracySource)
        ..fillColor = 0x223B82F6
        ..fillOutlineColor = 0x553B82F6,
    );
    await _addLayerIfMissing(
      map,
      LineLayer(id: _accuracyLineLayer, sourceId: _accuracySource)
        ..lineColor = 0x663B82F6
        ..lineWidth = 1,
    );
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _arrivedLayer, sourceId: _tasksSource)
        ..filter = const [
          '==',
          ['get', 'kind'],
          'arrived',
        ]
        ..circleColor = 0xFFF59E0B
        ..circleRadius = 8
        ..circleStrokeColor = 0xFFFFFFFF
        ..circleStrokeWidth = 2,
    );
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _flagsLayer, sourceId: _tasksSource)
        ..filter = const [
          '==',
          ['get', 'kind'],
          'flag',
        ]
        ..circleColor = 0xFF10B981
        ..circleRadius = 7
        ..circleStrokeColor = 0xFFFFFFFF
        ..circleStrokeWidth = 2,
    );
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _lootboxAvailableLayer, sourceId: _lootboxesSource)
        ..filter = const [
          '==',
          ['get', 'status'],
          'available',
        ]
        ..circleColor = 0xFFEAB308
        ..circleRadius = 7
        ..circleStrokeColor = 0xFF111827
        ..circleStrokeWidth = 1.5,
    );
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _lootboxLootedLayer, sourceId: _lootboxesSource)
        ..filter = const [
          '==',
          ['get', 'status'],
          'looted',
        ]
        ..circleColor = 0xFF9CA3AF
        ..circleRadius = 5
        ..circleOpacity = 0.6,
    );
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _selfLayer, sourceId: _selfSource)
        ..circleColor = 0xFF2563EB
        ..circleRadius = 7
        ..circleStrokeColor = 0xFFFFFFFF
        ..circleStrokeWidth = 2.5,
    );
  }
}
