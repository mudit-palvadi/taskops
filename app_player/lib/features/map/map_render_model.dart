import 'dart:convert';
import 'dart:math' as math;

import '../../domain/game_snapshot.dart';
import '../../domain/position_fix.dart';

enum ZoneVisual { normal, revealed, unread, blackedOut }

extension ZoneVisualWire on ZoneVisual {
  String get wire => switch (this) {
    ZoneVisual.normal => 'normal',
    ZoneVisual.revealed => 'revealed',
    ZoneVisual.unread => 'unread',
    ZoneVisual.blackedOut => 'blacked_out',
  };
}

class MapCamera {
  const MapCamera({required this.lat, required this.lng, required this.zoom});

  final double lat;
  final double lng;
  final double zoom;
}

/// Pure snapshot/fix to Mapbox-ready GeoJSON and camera data.
///
/// Coordinates are always `[lng, lat]`. Task coordinates are only emitted for
/// arrived or completed tasks, so an unlocked task can never leak its point.
class MapRenderModel {
  const MapRenderModel({
    required this.zonesGeoJson,
    required this.selfGeoJson,
    required this.accuracyGeoJson,
    required this.tasksGeoJson,
    required this.lootboxesGeoJson,
    required this.camera,
  });

  final String zonesGeoJson;
  final String selfGeoJson;
  final String accuracyGeoJson;
  final String tasksGeoJson;
  final String lootboxesGeoJson;
  final MapCamera? camera;

  factory MapRenderModel.from({
    required GameSnapshot snapshot,
    required PositionFix? fix,
    required Set<String> selectedZoneIds,
    required bool selectionEnabled,
  }) {
    final zoneFeatures = <Map<String, dynamic>>[];

    for (final zone in snapshot.zones) {
      final geometry = _validGeometry(zone.geom);
      if (geometry == null) continue;

      final visual = _visualFor(snapshot, zone);
      final selected = selectionEnabled && selectedZoneIds.contains(zone.id);
      zoneFeatures.add(
        _feature(geometry, {
          'zone_id': zone.id,
          'label': zone.label,
          'visual': visual.wire,
          'selected': selected,
          'selectable': true,
        }),
      );
    }

    final taskFeatures = <Map<String, dynamic>>[];
    for (final task in snapshot.tasks) {
      if (!_validCoordinates(task.lat, task.lng)) continue;
      final kind = switch (task.state) {
        TaskState.arrived => 'arrived',
        TaskState.completed => 'flag',
        TaskState.unlocked => null,
      };
      if (kind == null) continue;
      taskFeatures.add(
        _pointFeature(task.lng!, task.lat!, {
          'task_id': task.id,
          'zone_id': task.zoneId,
          'kind': kind,
        }),
      );
    }

    final lootboxFeatures = <Map<String, dynamic>>[];
    for (final lootbox in snapshot.lootboxes) {
      if (lootbox.status != 'available' && lootbox.status != 'looted') {
        continue;
      }
      if (!_validCoordinates(lootbox.lat, lootbox.lng)) continue;
      lootboxFeatures.add(
        _pointFeature(lootbox.lng!, lootbox.lat!, {
          'lootbox_id': lootbox.id,
          'status': lootbox.status,
        }),
      );
    }

    final selfFeatures = <Map<String, dynamic>>[];
    final accuracyFeatures = <Map<String, dynamic>>[];
    if (fix != null && _validCoordinates(fix.lat, fix.lng)) {
      selfFeatures.add(
        _pointFeature(fix.lng, fix.lat, {
          if (fix.accuracyM != null) 'accuracy_m': fix.accuracyM,
        }),
      );
      final accuracy = _accuracyPolygon(fix);
      if (accuracy != null) {
        accuracyFeatures.add(_feature(accuracy, {'accuracy_m': fix.accuracyM}));
      }
    }

    return MapRenderModel(
      zonesGeoJson: _collection(zoneFeatures),
      selfGeoJson: _collection(selfFeatures),
      accuracyGeoJson: _collection(accuracyFeatures),
      tasksGeoJson: _collection(taskFeatures),
      lootboxesGeoJson: _collection(lootboxFeatures),
      camera: _cameraFor(fix, snapshot.zones),
    );
  }

  static ZoneVisual _visualFor(GameSnapshot snapshot, ZoneView zone) {
    if (zone.blackedOut) return ZoneVisual.blackedOut;
    if (zone.hasUnreadRiddle) return ZoneVisual.unread;
    if (snapshot.tasksForZone(zone.id).isNotEmpty) {
      return ZoneVisual.revealed;
    }
    return ZoneVisual.normal;
  }

  static Map<String, dynamic>? _validGeometry(Map<String, dynamic>? raw) {
    if (raw == null) return null;
    final type = raw['type'];
    final coordinates = raw['coordinates'];
    if ((type != 'Polygon' && type != 'MultiPolygon') || coordinates is! List) {
      return null;
    }
    if (coordinates.isEmpty) return null;
    return {'type': type, 'coordinates': coordinates};
  }

  static bool _validCoordinates(double? lat, double? lng) {
    return lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180;
  }

  static Map<String, dynamic> _feature(
    Map<String, dynamic> geometry,
    Map<String, dynamic> properties,
  ) {
    return {'type': 'Feature', 'geometry': geometry, 'properties': properties};
  }

  static Map<String, dynamic> _pointFeature(
    double lng,
    double lat,
    Map<String, dynamic> properties,
  ) {
    return _feature({
      'type': 'Point',
      'coordinates': [lng, lat],
    }, properties);
  }

  static String _collection(List<Map<String, dynamic>> features) {
    return jsonEncode({'type': 'FeatureCollection', 'features': features});
  }

  static Map<String, dynamic>? _accuracyPolygon(PositionFix fix) {
    final accuracy = fix.accuracyM;
    if (accuracy == null || !accuracy.isFinite || accuracy <= 0) return null;

    const vertices = 64;
    final latDelta = accuracy / 111320.0;
    final lngDelta =
        accuracy / (111320.0 * math.cos(fix.lat * math.pi / 180).abs());
    final ring = <List<double>>[];
    for (var i = 0; i < vertices; i++) {
      final angle = 2 * math.pi * i / vertices;
      ring.add([
        fix.lng + lngDelta * math.cos(angle),
        fix.lat + latDelta * math.sin(angle),
      ]);
    }
    ring.add(List<double>.from(ring.first));
    return {
      'type': 'Polygon',
      'coordinates': [ring],
    };
  }

  static MapCamera? _cameraFor(PositionFix? fix, List<ZoneView> zones) {
    if (fix != null && _validCoordinates(fix.lat, fix.lng)) {
      return MapCamera(lat: fix.lat, lng: fix.lng, zoom: 15.5);
    }

    for (final zone in zones) {
      final geometry = _validGeometry(zone.geom);
      if (geometry == null) continue;
      final point = _firstCoordinate(geometry['coordinates']);
      if (point != null) {
        return MapCamera(lat: point.$2, lng: point.$1, zoom: 14.5);
      }
    }
    return null;
  }

  static (double, double)? _firstCoordinate(Object? coordinates) {
    if (coordinates is! List || coordinates.isEmpty) return null;
    final first = coordinates.first;
    if (first is List &&
        first.length >= 2 &&
        first[0] is num &&
        first[1] is num) {
      final lng = (first[0] as num).toDouble();
      final lat = (first[1] as num).toDouble();
      if (_validCoordinates(lat, lng)) return (lng, lat);
    }
    return _firstCoordinate(first);
  }
}
