import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/domain/position_fix.dart';
import 'package:player/features/map/map_render_model.dart';
import 'package:player/features/radar/radar_overlay.dart';

import '../../support/fixtures.dart';

Map<String, dynamic> _polygon(double lng, double lat) {
  return {
    'type': 'Polygon',
    'coordinates': [
      [
        [lng, lat],
        [lng + 0.001, lat],
        [lng + 0.001, lat + 0.001],
        [lng, lat + 0.001],
        [lng, lat],
      ],
    ],
  };
}

GameSnapshot _snapshot({
  List<Map<String, dynamic>>? zones,
  List<Map<String, dynamic>>? tasks,
  List<Map<String, dynamic>>? lootboxes,
  List<Map<String, dynamic>>? blackouts,
  Map<String, dynamic>? meltdown,
}) {
  final json = snapshotJson();
  json['zones'] = zones ?? json['zones'];
  for (final zone in json['zones'] as List) {
    (zone as Map).putIfAbsent('explored', () => true);
  }
  json['tasks'] = tasks ?? json['tasks'];
  json['lootboxes'] = lootboxes ?? [];
  json['blackouts'] = blackouts ?? [];
  if (meltdown != null) json['meltdown'] = meltdown;
  return GameSnapshot.fromJson(json);
}

List<Map<String, dynamic>> _features(String geoJson) {
  final decoded = jsonDecode(geoJson) as Map<String, dynamic>;
  return (decoded['features'] as List).cast<Map<String, dynamic>>();
}

void main() {
  test('zones carry GeoJSON and derive visual precedence', () {
    final snapshot = _snapshot(
      zones: [
        {
          'id': 'z-black',
          'q': 0,
          'r': 0,
          'label': 'A1',
          'state': 'blacked_out',
          'has_unread_riddle': true,
          'geom': _polygon(77.59, 12.97),
        },
        {
          'id': 'z-unread',
          'q': 1,
          'r': 0,
          'label': 'A2',
          'state': 'normal',
          'has_unread_riddle': true,
          'geom': _polygon(77.591, 12.97),
        },
        {
          'id': 'z-revealed',
          'q': 2,
          'r': 0,
          'label': 'A3',
          'state': 'normal',
          'has_unread_riddle': false,
          'geom': _polygon(77.592, 12.97),
        },
        {
          'id': 'z-normal',
          'q': 3,
          'r': 0,
          'label': 'A4',
          'state': 'normal',
          'has_unread_riddle': false,
          'geom': _polygon(77.593, 12.97),
        },
        {
          'id': 'z-empty',
          'q': 4,
          'r': 0,
          'label': 'A5',
          'state': 'normal',
          'has_unread_riddle': false,
          'geom': <String, dynamic>{},
        },
      ],
      tasks: [
        {
          'id': 't-revealed',
          'zone_id': 'z-revealed',
          'state': 'unlocked',
          'riddle_md': 'Revealed',
          'base_points': 100,
          'lat': null,
          'lng': null,
          'gate_required': false,
          'gate_passed': false,
        },
      ],
    );

    final model = MapRenderModel.from(
      snapshot: snapshot,
      fix: null,
      selectedZoneIds: const {'z-unread'},
      selectionEnabled: true,
    );

    final features = _features(model.zonesGeoJson);
    expect(features, hasLength(4));
    expect(
      features.map((feature) => (feature['properties'] as Map)['zone_id']),
      ['z-black', 'z-unread', 'z-revealed', 'z-normal'],
    );
    expect(
      features.map((feature) => (feature['properties'] as Map)['visual']),
      // Open or finished riddles never recolour a zone; flags mark completion.
      ['blacked_out', 'unread', 'normal', 'normal'],
    );
    expect((features[1]['properties'] as Map)['selected'], isTrue);
    expect((features[0]['properties'] as Map)['selected'], isFalse);
    final properties = features.first['properties'] as Map<String, dynamic>;
    expect(properties['zone_id'], 'z-black');
    expect(properties.containsKey('label'), isFalse);
    expect(properties['visual'], 'blacked_out');
    expect(properties['blacked_out'], isTrue);
    expect(properties['selectable'], isTrue);
    final geometry = features.first['geometry'] as Map<String, dynamic>;
    expect(geometry['type'], 'Polygon');
    final ring = (geometry['coordinates'] as List).first as List;
    expect(ring.first, [77.59, 12.97]);
  });

  test('only arrived and completed tasks with coordinates are rendered', () {
    final snapshot = _snapshot(
      zones: [
        {
          'id': 'z1',
          'q': 0,
          'r': 0,
          'label': 'A1',
          'state': 'normal',
          'has_unread_riddle': false,
          'geom': _polygon(77.59, 12.97),
        },
      ],
      tasks: [
        {
          'id': 't-arrived',
          'zone_id': 'z1',
          'state': 'arrived',
          'riddle_md': 'Arrived',
          'base_points': 100,
          'lat': 12.9716,
          'lng': 77.5946,
          'gate_required': false,
          'gate_passed': false,
        },
        {
          'id': 't-done',
          'zone_id': 'z1',
          'state': 'completed',
          'riddle_md': 'Done',
          'base_points': 100,
          'lat': 12.972,
          'lng': 77.595,
          'gate_required': false,
          'gate_passed': false,
        },
        {
          'id': 't-unlocked',
          'zone_id': 'z1',
          'state': 'unlocked',
          'riddle_md': 'Secret',
          'base_points': 100,
          'lat': 12.9999,
          'lng': 77.9999,
          'gate_required': false,
          'gate_passed': false,
        },
        {
          'id': 't-no-fix',
          'zone_id': 'z1',
          'state': 'arrived',
          'riddle_md': 'No fix',
          'base_points': 100,
          'lat': null,
          'lng': null,
          'gate_required': false,
          'gate_passed': false,
        },
      ],
    );

    final model = MapRenderModel.from(
      snapshot: snapshot,
      fix: null,
      selectedZoneIds: const {},
      selectionEnabled: false,
    );

    final features = _features(model.tasksGeoJson);
    expect(features, hasLength(2));
    expect(features.map((feature) => (feature['properties'] as Map)['kind']), [
      'arrived',
      'flag',
    ]);
    expect(
      features.map((feature) => (feature['geometry'] as Map)['coordinates']),
      [
        [77.5946, 12.9716],
        [77.595, 12.972],
      ],
    );
  });

  test('lootboxes expose available and looted markers only', () {
    final snapshot = _snapshot(
      lootboxes: [
        {
          'id': 'l1',
          'status': 'available',
          'tier': 'rare',
          'in_range': true,
          'lat': 12.9716,
          'lng': 77.5946,
        },
        {
          'id': 'l2',
          'status': 'looted',
          'tier': 'common',
          'in_range': false,
          'lat': 12.972,
          'lng': 77.595,
        },
        {'id': 'l3', 'status': 'dormant', 'lat': 12.973, 'lng': 77.596},
        {'id': 'l4', 'status': 'available', 'lat': null, 'lng': null},
      ],
    );

    final model = MapRenderModel.from(
      snapshot: snapshot,
      fix: null,
      selectedZoneIds: const {},
      selectionEnabled: false,
    );

    final features = _features(model.lootboxesGeoJson);
    expect(features, hasLength(2));
    expect(
      features.map((feature) => (feature['properties'] as Map)['status']),
      ['available', 'looted'],
    );
    expect(features.map((feature) => (feature['properties'] as Map)['tier']), [
      'rare',
      'common',
    ]);
    expect(
      features.map((feature) => (feature['properties'] as Map)['in_range']),
      [true, false],
    );
  });

  test('self and accuracy are in lng/lat and the ring is closed', () {
    final fix = PositionFix(
      lat: 12.9716,
      lng: 77.5946,
      accuracyM: 20,
      recordedAt: DateTime.utc(2026, 12, 3),
    );
    final snapshot = _snapshot();

    final model = MapRenderModel.from(
      snapshot: snapshot,
      fix: fix,
      selectedZoneIds: const {},
      selectionEnabled: false,
    );

    final self = _features(model.selfGeoJson);
    expect(self, hasLength(1));
    expect((self.first['geometry'] as Map)['coordinates'], [77.5946, 12.9716]);

    final accuracy = _features(model.accuracyGeoJson);
    expect(accuracy, hasLength(1));
    final ring = (accuracy.first['geometry'] as Map)['coordinates'] as List;
    final polygon = ring.first as List;
    expect(polygon, hasLength(65));
    expect(polygon.first, polygon.last);
    expect(model.camera, isNotNull);
    expect(model.camera!.lat, closeTo(campusCenterLat, 0.000001));
    expect(model.camera!.lng, closeTo(campusCenterLng, 0.000001));
  });

  test('no fix leaves self and accuracy empty', () {
    final model = MapRenderModel.from(
      snapshot: _snapshot(),
      fix: null,
      selectedZoneIds: const {},
      selectionEnabled: false,
    );

    expect(_features(model.selfGeoJson), isEmpty);
    expect(_features(model.accuracyGeoJson), isEmpty);
  });

  test('radar teams become point features and bad coordinates are skipped', () {
    final model = MapRenderModel.from(
      snapshot: _snapshot(),
      fix: null,
      selectedZoneIds: const {},
      selectionEnabled: false,
      radarTeams: const [
        RadarTeamPosition(
          teamId: 'team-1',
          name: 'Blue Falcons',
          color: '#3FA9F5',
          lat: 12.9716,
          lng: 77.5946,
          accuracyM: 8,
        ),
        RadarTeamPosition(
          teamId: 'team-2',
          name: 'Broken',
          color: '#EF4444',
          lat: 200,
          lng: 77,
        ),
      ],
    );

    final radar = _features(model.radarGeoJson);
    expect(radar, hasLength(1));
    expect((radar.first['geometry'] as Map)['coordinates'], [77.5946, 12.9716]);
    final properties = radar.first['properties'] as Map;
    expect(properties['team_id'], 'team-1');
    expect(properties['name'], 'Blue Falcons');
    expect(properties['color'], '#3FA9F5');
    expect(properties['accuracy_m'], 8);
  });

  test('an empty radar list is an empty FeatureCollection', () {
    final model = MapRenderModel.from(
      snapshot: _snapshot(),
      fix: null,
      selectedZoneIds: const {},
      selectionEnabled: false,
    );

    expect(_features(model.radarGeoJson), isEmpty);
  });

  test('unexplored zones are fogged and visible to the zone picker', () {
    final snapshot = _snapshot(
      zones: [
        {
          'id': 'z-fog',
          'q': 0,
          'r': 0,
          'label': 'Fog',
          'state': 'normal',
          'has_unread_riddle': true,
          'explored': false,
          'geom': _polygon(77.59, 12.97),
        },
      ],
    );

    final normal = MapRenderModel.from(
      snapshot: snapshot,
      fix: null,
      selectedZoneIds: const {},
      selectionEnabled: false,
    );
    final normalProps =
        _features(normal.zonesGeoJson).first['properties'] as Map;
    expect(normalProps['explored'], false);
    expect(normalProps['visual'], 'unexplored');

    final selection = MapRenderModel.from(
      snapshot: snapshot,
      fix: null,
      selectedZoneIds: const {'z-fog'},
      selectionEnabled: true,
    );
    final selectionProps =
        _features(selection.zonesGeoJson).first['properties'] as Map;
    expect(selectionProps['explored'], true);
    expect(selectionProps['visual'], 'unread');
    expect(selectionProps['selected'], true);
  });

  test('a completed task flags its point without filling the zone', () {
    final snapshot = _snapshot(
      zones: [
        {
          'id': 'z-done',
          'q': 0,
          'r': 0,
          'label': 'Done',
          'state': 'normal',
          'has_unread_riddle': false,
          'explored': true,
          'geom': _polygon(77.59, 12.97),
        },
      ],
      tasks: [
        {
          'id': 't-done',
          'zone_id': 'z-done',
          'state': 'completed',
          'riddle_md': 'Done',
          'base_points': 100,
          'lat': 12.972,
          'lng': 77.595,
          'gate_required': false,
          'gate_passed': false,
        },
      ],
    );

    final model = MapRenderModel.from(
      snapshot: snapshot,
      fix: null,
      selectedZoneIds: const {},
      selectionEnabled: false,
    );

    final zoneProps = _features(model.zonesGeoJson).first['properties'] as Map;
    expect(zoneProps['visual'], 'normal');
    final flags = _features(model.tasksGeoJson);
    expect(flags, hasLength(1));
    expect((flags.first['properties'] as Map)['kind'], 'flag');
    expect((flags.first['geometry'] as Map)['coordinates'], [77.595, 12.972]);
  });

  test('a reactor meltdown clears normal layers and marks both sites', () {
    final snapshot = _snapshot(
      lootboxes: [
        {
          'id': 'l1',
          'status': 'available',
          'tier': 'common',
          'in_range': true,
          'lat': 12.9716,
          'lng': 77.5946,
        },
      ],
      meltdown: {
        'id': 'm1',
        'state': 'active',
        'expires_at': '2026-12-03T10:08:00Z',
        'penalty_pct': 15,
        'sites': [
          {
            'id': 's-north',
            'label': 'North',
            'state': 'red',
            'lat': 12.8429,
            'lng': 80.1531,
          },
          {
            'id': 's-south',
            'label': 'South',
            'state': 'green',
            'lat': 12.8438,
            'lng': 80.1548,
          },
        ],
      },
    );

    final model = MapRenderModel.from(
      snapshot: snapshot,
      fix: null,
      selectedZoneIds: const {},
      selectionEnabled: false,
    );

    expect(model.meltdownMode, isTrue);
    expect(_features(model.zonesGeoJson), isEmpty);
    expect(_features(model.tasksGeoJson), isEmpty);
    expect(_features(model.lootboxesGeoJson), isEmpty);
    expect(_features(model.radarGeoJson), isEmpty);

    final features = _features(model.meltdownGeoJson);
    final overlay = features.singleWhere(
      (feature) => (feature['properties'] as Map)['kind'] == 'overlay',
    );
    expect((overlay['geometry'] as Map)['type'], 'Polygon');
    final sites = features
        .where((feature) => (feature['properties'] as Map)['kind'] == 'site')
        .toList();
    expect(sites, hasLength(2));
    expect(sites.map((feature) => (feature['properties'] as Map)['site_id']), [
      's-north',
      's-south',
    ]);
    expect(sites.map((feature) => (feature['properties'] as Map)['state']), [
      'red',
      'green',
    ]);
    expect(model.camera!.lat, closeTo(12.84335, 0.00001));
    expect(model.camera!.lng, closeTo(80.15395, 0.00001));
  });

  test('a normal map has an empty meltdown layer', () {
    final model = MapRenderModel.from(
      snapshot: _snapshot(),
      fix: null,
      selectedZoneIds: const {},
      selectionEnabled: false,
    );

    expect(model.meltdownMode, isFalse);
    expect(_features(model.meltdownGeoJson), isEmpty);
    expect(_features(model.tasksGeoJson), isNotEmpty);
  });
}
