import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/game_snapshot.dart';

import '../support/fixtures.dart';

void main() {
  test('parses the snapshot contract', () {
    final snapshot = GameSnapshot.fromJson(snapshotJson());

    expect(snapshot.event.phase, 'live');
    expect(snapshot.team.name, 'Blue Falcons');
    expect(snapshot.team.points, 430);
    expect(snapshot.session?.taskId, 't1');
    expect(snapshot.session?.elapsedSeconds, 93);
    expect(snapshot.pausedSessions.single.taskId, 't2');
    expect(snapshot.zones.length, 2);
    expect(snapshot.tasksForZone('z1').single.riddleMd, 'Find the red door.');
    expect(snapshot.tasksForZone('z1').single.name, 'Red Door');
    expect(snapshot.zoneById('z1')?.label, 'A1');
    expect(snapshot.taskById('t2')?.gateRequired, isTrue);
    expect(snapshot.taskById('t1')?.lat, 12.9716);
    expect(snapshot.leaderboard.selfRank, 1);
    expect(snapshot.raw, isNotNull);
    expect(snapshot.stale, isFalse);
    expect(snapshot.zoneById('z1')?.geom, isNotNull);
    expect(snapshot.blackouts, isEmpty);
    expect(snapshot.meltdown, isNull);
    expect(snapshot.lootboxes, isEmpty);
    expect(snapshot.shop.items, isEmpty);
    expect(snapshot.team.shieldUntil, isNull);
    expect(snapshot.team.sabotage, isNull);
  });

  test('parses the map layers, shop, and shield', () {
    final json = snapshotJson();
    (json['team'] as Map)['shield_until'] = '2026-12-02T10:00:00Z';
    (json['zones'] as List)[0]['geom'] = {'type': 'Polygon', 'coordinates': []};
    json['blackouts'] = [
      {
        'zone_ids': ['z1'],
        'ends_at': '2026-12-02T10:00:00Z',
        'reason': 'rotation',
      },
    ];
    json['meltdown'] = {
      'id': 'm1',
      'state': 'active',
      'expires_at': '2026-12-02T10:08:00Z',
      'penalty_pct': 15,
      'sites': [
        {'id': 's1', 'label': 'North', 'state': 'red', 'lat': 1.5, 'lng': 2.5},
      ],
    };
    json['lootboxes'] = [
      {
        'id': 'l1',
        'status': 'available',
        'tier': 'common',
        'lat': 1.6,
        'lng': 2.6,
        'distance_m': 12.5,
        'claim_radius_m': 40,
        'in_range': true,
        'gate_required': true,
        'gate_passed': true,
        'claimed_by_team_id': null,
        'claimed_by_name': null,
        'claimed_at': null,
      },
    ];
    json['shop'] = {
      'items': [
        {'code': 'radar', 'name': 'Radar', 'cost': null, 'purchase_limit': 2},
        {'code': 'shield', 'name': 'Shield', 'cost': 40},
      ],
      'owned': [
        {'code': 'shield', 'qty': 1},
      ],
    };

    final snapshot = GameSnapshot.fromJson(json);

    expect(snapshot.team.shieldUntil, DateTime.utc(2026, 12, 2, 10));
    expect(snapshot.zoneById('z1')?.geom?['type'], 'Polygon');
    expect(snapshot.blackouts.single.zoneIds, ['z1']);
    expect(snapshot.meltdown?.penaltyPct, 15);
    expect(snapshot.meltdown?.sites.single.label, 'North');
    expect(snapshot.lootboxes.single.status, 'available');
    expect(snapshot.lootboxes.single.lat, 1.6);
    expect(snapshot.lootboxes.single.tier, 'common');
    expect(snapshot.lootboxes.single.distanceM, 12.5);
    expect(snapshot.lootboxes.single.claimRadiusM, 40);
    expect(snapshot.lootboxes.single.inRange, isTrue);
    expect(snapshot.lootboxes.single.gateRequired, isTrue);
    expect(snapshot.lootboxes.single.gatePassed, isTrue);
    expect(snapshot.lootboxes.single.claimedByTeamId, isNull);
    expect(snapshot.lootboxes.single.claimedByName, isNull);
    expect(snapshot.lootboxes.single.claimedAt, isNull);
    expect(snapshot.lootboxes.single.canOpen, isTrue);
    expect(snapshot.shop.items.first.code, 'radar');
    expect(snapshot.shop.items.first.cost, isNull);
    expect(snapshot.shop.items.first.purchaseLimit, 2);
    final shield = snapshot.shop.items.firstWhere(
      (item) => item.code == 'shield',
    );
    expect(shield.cost, 40);
    expect(shield.purchaseLimit, isNull);
    expect(snapshot.shop.owned.single.qty, 1);
  });

  test('parses an active sabotage on the team', () {
    final json = snapshotJson();
    (json['team'] as Map)['sabotage'] = {
      'id': 'sb1',
      'kind': 'zone_lockout',
      'state': 'active',
      'ends_at': '2026-12-02T09:10:00Z',
    };

    final snapshot = GameSnapshot.fromJson(json);
    final sabotage = snapshot.team.sabotage;

    expect(sabotage, isNotNull);
    expect(sabotage!.id, 'sb1');
    expect(sabotage.kind, 'zone_lockout');
    expect(sabotage.state, 'active');
    expect(sabotage.endsAt, DateTime.utc(2026, 12, 2, 9, 10));
    expect(snapshot.team.isImposter, isFalse);
  });

  test('legacy lootbox JSON keeps safe defaults', () {
    final json = snapshotJson();
    json['lootboxes'] = [
      {'id': 'l1', 'status': 'available', 'lat': 1.6, 'lng': 2.6},
      {
        'id': 'l2',
        'status': 'looted',
        'lat': 1.7,
        'lng': 2.7,
        'claimed_by_team_id': 'team9',
        'claimed_by_name': 'Red Foxes',
      },
    ];

    final snapshot = GameSnapshot.fromJson(json);
    final first = snapshot.lootboxes.first;
    final second = snapshot.lootboxById('l2')!;

    expect(first.tier, isNull);
    expect(first.distanceM, isNull);
    expect(first.claimRadiusM, isNull);
    expect(first.inRange, isFalse);
    expect(first.gateRequired, isFalse);
    expect(first.gatePassed, isFalse);
    expect(first.canOpen, isFalse);
    expect(second.claimedByTeamId, 'team9');
    expect(second.claimedByName, 'Red Foxes');
    expect(second.canOpen, isFalse);
    expect(snapshot.lootboxById('missing'), isNull);
  });

  test('a cached snapshot can be marked stale', () {
    final snapshot = GameSnapshot.fromJson(snapshotJson());

    final stale = snapshot.copyWith(stale: true);

    expect(stale.stale, isTrue);
    expect(stale.raw, isNotNull);
    expect(stale.team.name, snapshot.team.name);
    expect(stale.tasks.length, snapshot.tasks.length);
  });

  test('masks leaderboard points when the server sends null', () {
    final json = snapshotJson();
    json['leaderboard'] = {
      'top': [
        {'rank': 1, 'name': 'Hidden', 'points': null},
      ],
      'self': {'rank': 4, 'points': 430},
    };

    final snapshot = GameSnapshot.fromJson(json);

    expect(snapshot.leaderboard.top.single.points, isNull);
    expect(snapshot.leaderboard.top.single.name, 'Hidden');
    expect(snapshot.leaderboard.selfRank, 4);
  });
}
