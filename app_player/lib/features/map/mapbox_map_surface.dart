import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
const _outsideMaskSource = 'to5-outside-mask';
const _radarSource = 'to5-radar';
const _meltdownSource = 'to5-meltdown';

const _zonesFillLayer = 'to5-zones-fill';
const _zonesLineLayer = 'to5-zones-line';
const _zonesSelectedLayer = 'to5-zones-selected-line';
const _zonesSelectedFillLayer = 'to5-zones-selected-fill';
const _zonesFogLayer = 'to5-zones-fog';
const _zonesFogLineLayer = 'to5-zones-fog-line';
const _zonesBlackoutFillLayer = 'to5-zones-blackout-stripes';
const _zonesBlackoutEdgeLayer = 'to5-zones-blackout-edge';
const _blackoutStripesImage = 'to5-blackout-stripes';
const _spriteChestImage = 'to5-sprite-chest';
const _spriteChestRareImage = 'to5-sprite-chest-rare';
const _spriteChestOpenImage = 'to5-sprite-chest-open';
const _spriteFlagImage = 'to5-sprite-flag';
const _spriteTaskImage = 'to5-sprite-task';
const _spriteSelfImage = 'to5-sprite-self-arrow';
const _spriteRadarImage = 'to5-sprite-radar-arrow';
const _mapSpriteAssets = <String, String>{
  _spriteRadarImage: 'assets/sprites/marker_radar_arrow.png',
  _spriteChestImage: 'assets/sprites/marker_chest.png',
  _spriteChestRareImage: 'assets/sprites/marker_chest_rare.png',
  _spriteChestOpenImage: 'assets/sprites/marker_chest_open.png',
  _spriteFlagImage: 'assets/sprites/marker_flag.png',
  _spriteTaskImage: 'assets/sprites/marker_task.png',
  _spriteSelfImage: 'assets/sprites/marker_self_arrow.png',
};
const _accuracyFillLayer = 'to5-self-accuracy-fill';
const _accuracyLineLayer = 'to5-self-accuracy-line';
const _arrivedLayer = 'to5-arrived';
const _flagsLayer = 'to5-flags';
const _flagsLabelLayer = 'to5-flags-label';
const _lootboxAvailableLayer = 'to5-lootboxes-available';
const _lootboxLootedLayer = 'to5-lootboxes-looted';
const _radarGlowLayer = 'to5-radar-glow';
const _radarCircleLayer = 'to5-radar-circle';
const _radarLabelLayer = 'to5-radar-label';
const _meltdownOverlayLayer = 'to5-meltdown-overlay';
const _meltdownHaloLayer = 'to5-meltdown-halo';
const _meltdownSiteLayer = 'to5-meltdown-site';
const _meltdownLabelLayer = 'to5-meltdown-label';
const _selfHaloLayer = 'to5-self-halo';
const _selfLayer = 'to5-self';
const _outsideMaskLayer = 'to5-outside-mask';

/// Four dark rectangles covering the area just outside the campus bounds.
final _outsideMaskGeoJson = jsonEncode({
  'type': 'FeatureCollection',
  'features': [
    _maskRect(
      campusWest - _maskMargin,
      campusNorth,
      campusEast + _maskMargin,
      campusNorth + _maskMargin,
    ),
    _maskRect(
      campusWest - _maskMargin,
      campusSouth - _maskMargin,
      campusEast + _maskMargin,
      campusSouth,
    ),
    _maskRect(campusWest - _maskMargin, campusSouth, campusWest, campusNorth),
    _maskRect(campusEast, campusSouth, campusEast + _maskMargin, campusNorth),
  ],
});

const _maskMargin = 0.1;

Map<String, dynamic> _maskRect(
  double west,
  double south,
  double east,
  double north,
) {
  return {
    'type': 'Feature',
    'geometry': {
      'type': 'Polygon',
      'coordinates': [
        [
          [west, south],
          [east, south],
          [east, north],
          [west, north],
          [west, south],
        ],
      ],
    },
  };
}

/// 16×16 premultiplied RGBA tile: red diagonal stripes on transparent.
Uint8List _blackoutStripePixels() {
  const size = 16;
  const period = 8;
  const stripeWidth = 3;
  const alpha = 200;
  const red = 220;
  const green = 38;
  const blue = 38;
  final pixels = Uint8List(size * size * 4);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      if ((x + y) % period >= stripeWidth) continue;
      final index = (y * size + x) * 4;
      pixels[index] = red * alpha ~/ 255;
      pixels[index + 1] = green * alpha ~/ 255;
      pixels[index + 2] = blue * alpha ~/ 255;
      pixels[index + 3] = alpha;
    }
  }
  return pixels;
}

/// The real Mapbox surface. Only constructed when a public token is supplied
/// through `--dart-define=MAPBOX_ACCESS_TOKEN=...`.
class MapboxMapSurface extends StatefulWidget {
  const MapboxMapSurface({
    super.key,
    required this.model,
    required this.controller,
    required this.onZoneTap,
    required this.onLootboxTap,
    required this.onMeltdownSiteTap,
    required this.onError,
    required this.onReady,
    required this.accessToken,
  });

  final MapRenderModel model;
  final MapRecenterController controller;
  final ValueChanged<String> onZoneTap;
  final ValueChanged<String> onLootboxTap;
  final ValueChanged<String> onMeltdownSiteTap;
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
  bool _blackoutImageReady = false;
  bool _spritesAttempted = false;
  bool _spritesReady = false;
  bool _cameraSet = false;
  bool _applying = false;
  MapRenderModel? _pending;

  @override
  void initState() {
    super.initState();
    if (widget.accessToken.isNotEmpty) {
      MapboxOptions.setAccessToken(widget.accessToken);
    }
    widget.controller.addListener(_recenter);
  }

  @override
  void didUpdateWidget(covariant MapboxMapSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.model.meltdownMode != oldWidget.model.meltdownMode) {
      _cameraSet = false;
    }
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
    return MapWidget(
      key: const ValueKey('taskops-map'),
      styleUri: MapboxStyles.STANDARD,
      onMapCreated: _onMapCreated,
      onStyleLoadedListener: _onStyleLoaded,
      onMapLoadErrorListener: (data) {
        widget.onError(MapSurfaceFailure(data.message, fatal: true));
      },
    );
  }

  void _onMapCreated(MapboxMap map) {
    _map = map;
    unawaited(_lockToCampus(map));
    map.addInteraction(
      TapInteraction.onMap((context) {
        unawaited(_onTap(context));
      }),
      interactionID: 'to5-zone-tap',
    );
  }

  Future<void> _lockToCampus(MapboxMap map) async {
    try {
      await map.setBounds(
        CameraBoundsOptions(
          bounds: CoordinateBounds(
            southwest: Point(
              coordinates: Position(
                campusWest - campusBoundsMargin,
                campusSouth - campusBoundsMargin,
              ),
            ),
            northeast: Point(
              coordinates: Position(
                campusEast + campusBoundsMargin,
                campusNorth + campusBoundsMargin,
              ),
            ),
            infiniteBounds: false,
          ),
          minZoom: campusZoom,
          maxZoom: campusMaxZoom,
        ),
      );
      await map.setCamera(
        CameraOptions(
          center: Point(
            coordinates: Position(campusCenterLng, campusCenterLat),
          ),
          zoom: campusZoom,
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Map bounds error: $error\n$stackTrace');
      widget.onError(
        const MapSurfaceFailure('Could not lock the map to the campus.'),
      );
    }
  }

  Future<void> _onStyleLoaded(StyleLoadedEventData data) async {
    _styleReady = true;
    final map = _map;
    if (map != null) {
      try {
        await map.setStyleImportConfigProperty(
          'basemap',
          'lightPreset',
          'night',
        );
      } catch (error, stackTrace) {
        debugPrint('Map style config error: $error\n$stackTrace');
      }
    }
    await _applyModel(widget.model, fit: true);
  }

  Future<void> _onTap(MapContentGestureContext context) async {
    final map = _map;
    if (map == null) return;

    try {
      final meltdownHits = await map.queryRenderedFeatures(
        RenderedQueryGeometry.fromScreenCoordinate(context.touchPosition),
        RenderedQueryOptions(layerIds: const [_meltdownSiteLayer]),
      );
      for (final hit in meltdownHits) {
        final properties = hit?.queriedFeature.feature['properties'];
        if (properties is Map) {
          final id = properties['site_id'];
          if (id is String) {
            widget.onMeltdownSiteTap(id);
            return;
          }
        }
      }

      final lootboxHits = await map.queryRenderedFeatures(
        RenderedQueryGeometry.fromScreenCoordinate(context.touchPosition),
        RenderedQueryOptions(
          layerIds: const [_lootboxAvailableLayer, _lootboxLootedLayer],
        ),
      );
      for (final hit in lootboxHits) {
        final properties = hit?.queriedFeature.feature['properties'];
        if (properties is Map) {
          final id = properties['lootbox_id'];
          if (id is String) {
            widget.onLootboxTap(id);
            return;
          }
        }
      }

      final zoneHits = await map.queryRenderedFeatures(
        RenderedQueryGeometry.fromScreenCoordinate(context.touchPosition),
        RenderedQueryOptions(layerIds: const [_zonesFillLayer]),
      );
      for (final hit in zoneHits) {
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
      if (!await _sourceExists(map, _outsideMaskSource)) {
        await map.addSource(
          GeoJsonSource(id: _outsideMaskSource, data: _outsideMaskGeoJson),
        );
      }
      await _ensureSource(map, _zonesSource);
      await _ensureSource(map, _selfSource);
      await _ensureSource(map, _accuracySource);
      await _ensureSource(map, _tasksSource);
      await _ensureSource(map, _lootboxesSource);
      await _ensureSource(map, _radarSource);
      await _ensureSource(map, _meltdownSource);
      _sourcesReady = true;
    }

    if (!_blackoutImageReady) {
      try {
        if (!await map.hasStyleImage(_blackoutStripesImage)) {
          await map.addImage(
            _blackoutStripesImage,
            1.0,
            StyleImage.rgba(
              width: 16,
              height: 16,
              pixels: _blackoutStripePixels(),
            ),
          );
        }
        _blackoutImageReady = true;
      } catch (error, stackTrace) {
        debugPrint('Map blackout pattern error: $error\n$stackTrace');
      }
    }

    if (!_spritesAttempted) {
      _spritesAttempted = true;
      try {
        await _loadMapSprites(map);
        _spritesReady = true;
      } catch (error, stackTrace) {
        _spritesReady = false;
        debugPrint('Map sprite error: $error\n$stackTrace');
      }
    }

    // Inline GeoJSON is not part of a volatile source update in 3.36.1, so set
    // the data property explicitly after the source exists.
    await map.setStyleSourceProperty(_zonesSource, 'data', model.zonesGeoJson);
    await map.setStyleSourceProperty(_selfSource, 'data', model.selfGeoJson);
    await map.setStyleSourceProperty(
      _accuracySource,
      'data',
      model.accuracyGeoJson,
    );
    await map.setStyleSourceProperty(_tasksSource, 'data', model.tasksGeoJson);
    await map.setStyleSourceProperty(
      _lootboxesSource,
      'data',
      model.lootboxesGeoJson,
    );
    await map.setStyleSourceProperty(_radarSource, 'data', model.radarGeoJson);
    await map.setStyleSourceProperty(
      _meltdownSource,
      'data',
      model.meltdownGeoJson,
    );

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

  Future<void> _ensureSource(MapboxMap map, String id) async {
    if (!await _sourceExists(map, id)) {
      await map.addSource(GeoJsonSource(id: id));
    }
  }

  Future<bool> _sourceExists(MapboxMap map, String id) async {
    try {
      return await map.getSource(id) != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> _loadMapSprites(MapboxMap map) async {
    for (final entry in _mapSpriteAssets.entries) {
      if (await map.hasStyleImage(entry.key)) continue;

      final data = await rootBundle.load(entry.value);
      final encoded = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final codec = await ui.instantiateImageCodec(encoded);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      try {
        final byteData = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (byteData == null) {
          throw StateError('Could not read pixels for ${entry.value}.');
        }
        await map.addImage(
          entry.key,
          2.0,
          StyleImage.rgba(
            width: image.width,
            height: image.height,
            pixels: byteData.buffer.asUint8List(
              byteData.offsetInBytes,
              byteData.lengthInBytes,
            ),
          ),
          // SDF so each radar team can tint the one arrow with its color.
          sdf: entry.key == _spriteRadarImage,
        );
      } finally {
        image.dispose();
        codec.dispose();
      }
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
      FillLayer(
          id: _outsideMaskLayer,
          sourceId: _outsideMaskSource,
          slot: 'top',
        )
        ..fillColor = 0xFF05070A
        ..fillOpacity = 0.65,
    );
    await _addLayerIfMissing(
      map,
      FillLayer(id: _meltdownOverlayLayer, sourceId: _meltdownSource)
        ..filter = const [
          '==',
          ['get', 'kind'],
          'overlay',
        ]
        ..fillColor = 0xFF7F1D1D
        ..fillOpacity = 0.42,
    );
    await _addLayerIfMissing(
      map,
      FillLayer(id: _zonesFillLayer, sourceId: _zonesSource)
        ..fillColorExpression = const [
          'match',
          ['get', 'visual'],
          'blacked_out',
          '#1F2937',
          'unexplored',
          '#1F2937',
          'unread',
          '#F59E0B',
          '#8B5CF6',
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
          '#6B7280',
          'unexplored',
          '#6B7280',
          'unread',
          '#B45309',
          '#A78BFA',
        ]
        ..lineWidth = 1.5,
    );
    await _addLayerIfMissing(
      map,
      FillLayer(id: _zonesFogLayer, sourceId: _zonesSource)
        ..filter = const [
          '==',
          ['get', 'explored'],
          false,
        ]
        ..fillColor = 0xFF9CA3AF
        ..fillOpacity = 0.58,
    );
    await _addLayerIfMissing(
      map,
      LineLayer(id: _zonesFogLineLayer, sourceId: _zonesSource)
        ..filter = const [
          '==',
          ['get', 'explored'],
          false,
        ]
        ..lineColor = 0xFFE5E7EB
        ..lineWidth = 1.2,
    );
    await _addLayerIfMissing(
      map,
      FillLayer(id: _zonesBlackoutFillLayer, sourceId: _zonesSource)
        ..filter = const [
          '==',
          ['get', 'blacked_out'],
          true,
        ]
        ..fillPattern = _blackoutStripesImage
        ..fillOpacity = 0.92,
    );
    await _addLayerIfMissing(
      map,
      LineLayer(id: _zonesBlackoutEdgeLayer, sourceId: _zonesSource)
        ..filter = const [
          '==',
          ['get', 'blacked_out'],
          true,
        ]
        ..lineColor = 0xFFEF4444
        ..lineWidth = 2.2
        ..lineOpacity = 0.95,
    );
    await _addLayerIfMissing(
      map,
      FillLayer(id: _zonesSelectedFillLayer, sourceId: _zonesSource)
        ..filter = const [
          '==',
          ['get', 'selected'],
          true,
        ]
        ..fillColor = 0xFF374151
        ..fillOpacity = 1,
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
    await _removeLayerIfExists(map, _flagsLabelLayer);
    if (_spritesReady) {
      await _addSpriteMarkerLayers(map);
    } else {
      await _addCircleMarkerLayers(map);
    }
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _radarGlowLayer, sourceId: _radarSource)
        ..circleColorExpression = const [
          'to-color',
          ['get', 'color'],
        ]
        ..circleRadius = 22
        ..circleBlur = 0.7
        ..circleOpacity = 0.6,
    );
    if (_spritesReady) {
      await _addLayerIfMissing(
        map,
        SymbolLayer(id: _radarCircleLayer, sourceId: _radarSource)
          ..iconImage = _spriteRadarImage
          ..iconSize = 0.75
          ..iconColorExpression = const [
            'to-color',
            ['get', 'color'],
          ]
          ..iconHaloColor = 0xFFFFFFFF
          ..iconHaloWidth = 1.5
          ..iconRotateExpression = const [
            'coalesce',
            ['get', 'heading'],
            0,
          ]
          ..iconRotationAlignment = IconRotationAlignment.MAP
          ..iconAllowOverlap = true
          ..iconIgnorePlacement = true,
      );
    } else {
      await _addLayerIfMissing(
        map,
        CircleLayer(id: _radarCircleLayer, sourceId: _radarSource)
          ..circleColorExpression = const [
            'to-color',
            ['get', 'color'],
          ]
          ..circleRadius = 9
          ..circleStrokeColor = 0xFFFFFFFF
          ..circleStrokeWidth = 2
          ..circleOpacity = 0.95,
      );
    }
    await _addLayerIfMissing(
      map,
      SymbolLayer(id: _radarLabelLayer, sourceId: _radarSource)
        ..textFieldExpression = const ['get', 'name']
        ..textSize = 11
        ..textColor = 0xFFFFFFFF
        ..textHaloColor = 0xFF111827
        ..textHaloWidth = 1.4
        ..textOffset = const [0, 2.0]
        ..textAllowOverlap = true
        ..textIgnorePlacement = true,
    );
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _meltdownHaloLayer, sourceId: _meltdownSource)
        ..filter = const [
          'all',
          [
            '==',
            ['get', 'kind'],
            'site',
          ],
          [
            '==',
            ['get', 'state'],
            'red',
          ],
        ]
        ..circleColor = 0xFFEF4444
        ..circleRadius = 28
        ..circleOpacity = 0.22,
    );
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _meltdownSiteLayer, sourceId: _meltdownSource)
        ..filter = const [
          '==',
          ['get', 'kind'],
          'site',
        ]
        ..circleColorExpression = const [
          'match',
          ['get', 'state'],
          'green',
          '#16A34A',
          '#DC2626',
        ]
        ..circleRadius = 13
        ..circleStrokeColor = 0xFFFFFFFF
        ..circleStrokeWidth = 3,
    );
    await _addLayerIfMissing(
      map,
      SymbolLayer(id: _meltdownLabelLayer, sourceId: _meltdownSource)
        ..filter = const [
          '==',
          ['get', 'kind'],
          'site',
        ]
        ..textFieldExpression = const ['get', 'label']
        ..textSize = 12
        ..textColor = 0xFFFFFFFF
        ..textHaloColor = 0xFF450A0A
        ..textHaloWidth = 1.4
        ..textOffset = const [0, 1.8]
        ..textAllowOverlap = true
        ..textIgnorePlacement = true,
    );
    await _addLayerIfMissing(
      map,
      CircleLayer(id: _selfHaloLayer, sourceId: _selfSource)
        ..circleColor = 0xFFFF1919
        ..circleRadius = 22
        ..circleBlur = 0.7
        ..circleOpacity = 0.55,
    );
    if (_spritesReady) {
      await _addLayerIfMissing(
        map,
        SymbolLayer(id: _selfLayer, sourceId: _selfSource)
          ..iconImage = _spriteSelfImage
          ..iconSize = 0.75
          ..iconRotateExpression = const [
            'coalesce',
            ['get', 'heading'],
            0,
          ]
          ..iconRotationAlignment = IconRotationAlignment.MAP
          ..iconAllowOverlap = true
          ..iconIgnorePlacement = true,
      );
    } else {
      await _addLayerIfMissing(
        map,
        CircleLayer(id: _selfLayer, sourceId: _selfSource)
          ..circleColor = 0xFFFF1919
          ..circleRadius = 9
          ..circleStrokeColor = 0xFFFFFFFF
          ..circleStrokeWidth = 3,
      );
    }
  }

  Future<void> _addSpriteMarkerLayers(MapboxMap map) async {
    await _addLayerIfMissing(
      map,
      SymbolLayer(id: _arrivedLayer, sourceId: _tasksSource)
        ..filter = const [
          '==',
          ['get', 'kind'],
          'arrived',
        ]
        ..iconImage = _spriteTaskImage
        ..iconSize = 0.5
        ..iconAllowOverlap = true
        ..iconIgnorePlacement = true,
    );
    await _addLayerIfMissing(
      map,
      SymbolLayer(id: _flagsLayer, sourceId: _tasksSource)
        ..filter = const [
          '==',
          ['get', 'kind'],
          'flag',
        ]
        ..iconImage = _spriteFlagImage
        ..iconSize = 1.0
        ..iconAllowOverlap = true
        ..iconIgnorePlacement = true,
    );
    await _addLayerIfMissing(
      map,
      SymbolLayer(id: _lootboxAvailableLayer, sourceId: _lootboxesSource)
        ..filter = const [
          '==',
          ['get', 'status'],
          'available',
        ]
        ..iconImageExpression = const [
          'case',
          [
            '==',
            ['get', 'tier'],
            'rare',
          ],
          _spriteChestRareImage,
          _spriteChestImage,
        ]
        ..iconSize = 0.5
        ..iconAllowOverlap = true
        ..iconIgnorePlacement = true,
    );
    await _addLayerIfMissing(
      map,
      SymbolLayer(id: _lootboxLootedLayer, sourceId: _lootboxesSource)
        ..filter = const [
          '==',
          ['get', 'status'],
          'looted',
        ]
        ..iconImage = _spriteChestOpenImage
        ..iconSize = 0.5
        ..iconOpacity = 0.55
        ..iconAllowOverlap = true
        ..iconIgnorePlacement = true,
    );
  }

  Future<void> _addCircleMarkerLayers(MapboxMap map) async {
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
        ..circleRadius = 8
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
  }

  Future<void> _removeLayerIfExists(MapboxMap map, String id) async {
    try {
      if (await _layerExists(map, id)) {
        await map.removeStyleLayer(id);
      }
    } catch (error, stackTrace) {
      debugPrint('Map layer cleanup error: $error\n$stackTrace');
    }
  }
}
