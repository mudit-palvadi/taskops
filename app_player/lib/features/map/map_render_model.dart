import 'dart:convert';
import 'dart:math' as math;

import '../../domain/game_snapshot.dart';
import '../../domain/position_fix.dart';
import '../radar/radar_overlay.dart';

/// Temporary campus viewport until the real zone grid is generated.
/// Center is VIT Chennai; bounds are the OpenStreetMap campus outline.
const campusCenterLat = 12.842881520152615;
const campusCenterLng = 80.15454364035503;
const campusSouth = 12.8385517;
const campusNorth = 12.8475158;
const campusWest = 80.1507363;
const campusEast = 80.1621227;
const campusZoom = 16.5;

/// Lowest zoom: one level out, enough to fit the whole campus width on a
/// phone. The outside mask keeps the surrounding area hidden.
const campusMinZoom = 15.5;
const campusMaxZoom = 19.0;
const campusBoundsMargin = 0.002;

/// No completion visual: flags mark finished tasks, never whole zones.
enum ZoneVisual { normal, unread, unexplored, blackedOut }

extension ZoneVisualWire on ZoneVisual {
  String get wire => switch (this) {
    ZoneVisual.normal => 'normal',
    ZoneVisual.unread => 'unread',
    ZoneVisual.unexplored => 'unexplored',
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
    required this.radarGeoJson,
    required this.meltdownGeoJson,
    required this.meltdownMode,
    required this.camera,
  });

  final String zonesGeoJson;
  final String selfGeoJson;
  final String accuracyGeoJson;
  final String tasksGeoJson;
  final String lootboxesGeoJson;
  final String radarGeoJson;

  /// The red campus wash and the two reactor sites while a meltdown is active.
  final String meltdownGeoJson;

  /// True when the map is in the reactor-meltdown state. Normal layers are
  /// detached; only the basemap, own position, and reactor sites remain.
  final bool meltdownMode;

  final MapCamera? camera;

  factory MapRenderModel.from({
    required GameSnapshot snapshot,
    required PositionFix? fix,
    required Set<String> selectedZoneIds,
    required bool selectionEnabled,
    List<RadarTeamPosition> radarTeams = const [],
  }) {
    final meltdown = snapshot.meltdown;
    final meltdownMode =
        !selectionEnabled && meltdown != null && meltdown.state == 'active';
    final zoneFeatures = <Map<String, dynamic>>[];

    for (final zone in snapshot.zones) {
      final geometry = _validGeometry(zone.geom);
      if (geometry == null) continue;

      final explored = selectionEnabled || zone.explored;
      final visual = _visualFor(
        snapshot,
        zone,
        forceExplored: selectionEnabled,
      );
      final selected = selectionEnabled && selectedZoneIds.contains(zone.id);
      zoneFeatures.add(
        _feature(geometry, {
          'zone_id': zone.id,
          'visual': visual.wire,
          'explored': explored,
          'blacked_out': zone.blackedOut,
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
          'tier': lootbox.tier,
          'in_range': lootbox.inRange,
        }),
      );
    }

    final selfFeatures = <Map<String, dynamic>>[];
    final accuracyFeatures = <Map<String, dynamic>>[];
    if (fix != null && _validCoordinates(fix.lat, fix.lng)) {
      selfFeatures.add(
        _pointFeature(fix.lng, fix.lat, {
          if (fix.accuracyM != null) 'accuracy_m': fix.accuracyM,
          if (fix.heading != null) 'heading': fix.heading,
        }),
      );
      final accuracy = _accuracyPolygon(fix);
      if (accuracy != null) {
        accuracyFeatures.add(_feature(accuracy, {'accuracy_m': fix.accuracyM}));
      }
    }

    final radarFeatures = <Map<String, dynamic>>[];
    for (final team in radarTeams) {
      if (!_validCoordinates(team.lat, team.lng)) continue;
      radarFeatures.add(
        _pointFeature(team.lng, team.lat, {
          'team_id': team.teamId,
          'name': team.name,
          'color': team.color,
          if (team.accuracyM != null) 'accuracy_m': team.accuracyM,
          if (team.updatedAt != null)
            'updated_at': team.updatedAt!.toIso8601String(),
        }),
      );
    }

    final meltdownFeatures = <Map<String, dynamic>>[];
    if (meltdownMode) {
      meltdownFeatures.add(
        _feature(_campusPolygon(), const {'kind': 'overlay'}),
      );
      for (final site in meltdown.sites) {
        if (!_validCoordinates(site.lat, site.lng)) continue;
        meltdownFeatures.add(
          _pointFeature(site.lng!, site.lat!, {
            'kind': 'site',
            'site_id': site.id,
            'label': site.label,
            'state': site.state,
          }),
        );
      }
    }

    return MapRenderModel(
      zonesGeoJson: _collection(meltdownMode ? const [] : zoneFeatures),
      selfGeoJson: _collection(selfFeatures),
      accuracyGeoJson: _collection(accuracyFeatures),
      tasksGeoJson: _collection(meltdownMode ? const [] : taskFeatures),
      lootboxesGeoJson: _collection(meltdownMode ? const [] : lootboxFeatures),
      radarGeoJson: _collection(meltdownMode ? const [] : radarFeatures),
      meltdownGeoJson: _collection(meltdownFeatures),
      meltdownMode: meltdownMode,
      camera: meltdownMode
          ? _meltdownCamera(meltdown, fix)
          : const MapCamera(
              lat: campusCenterLat,
              lng: campusCenterLng,
              zoom: campusZoom,
            ),
    );
  }

  static MapCamera _meltdownCamera(MeltdownView meltdown, PositionFix? fix) {
    final sites = meltdown.sites
        .where((site) => _validCoordinates(site.lat, site.lng))
        .toList();
    if (sites.length >= 2) {
      final lat =
          sites.map((site) => site.lat!).reduce((a, b) => a + b) / sites.length;
      final lng =
          sites.map((site) => site.lng!).reduce((a, b) => a + b) / sites.length;
      return MapCamera(lat: lat, lng: lng, zoom: 17.0);
    }
    if (sites.length == 1) {
      return MapCamera(
        lat: sites.first.lat!,
        lng: sites.first.lng!,
        zoom: 17.0,
      );
    }
    if (fix != null && _validCoordinates(fix.lat, fix.lng)) {
      return MapCamera(lat: fix.lat, lng: fix.lng, zoom: 17.0);
    }
    return const MapCamera(
      lat: campusCenterLat,
      lng: campusCenterLng,
      zoom: campusZoom,
    );
  }

  static Map<String, dynamic> _campusPolygon() {
    return {
      'type': 'Polygon',
      'coordinates': [
        [
          [campusWest, campusSouth],
          [campusEast, campusSouth],
          [campusEast, campusNorth],
          [campusWest, campusNorth],
          [campusWest, campusSouth],
        ],
      ],
    };
  }

  static ZoneVisual _visualFor(
    GameSnapshot snapshot,
    ZoneView zone, {
    bool forceExplored = false,
  }) {
    if (!forceExplored && !zone.explored) return ZoneVisual.unexplored;
    if (zone.blackedOut) return ZoneVisual.blackedOut;
    if (zone.hasUnreadRiddle) return ZoneVisual.unread;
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
}
