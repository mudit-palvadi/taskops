import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/cache/snapshot_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('persists, reads, and clears the snapshot', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = PreferencesSnapshotCache();

    expect(await cache.read('team-a'), isNull);

    await cache.write('team-a', {'team': 'Blue Falcons', 'points': 430});
    expect(await cache.read('team-a'), {
      'team': 'Blue Falcons',
      'points': 430,
    });

    await cache.clear('team-a');
    expect(await cache.read('team-a'), isNull);
  });

  test('a second team never reads the first team cache', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = PreferencesSnapshotCache();

    await cache.write('team-a', {'team': 'Blue Falcons'});

    expect(await cache.read('team-b'), isNull);
    expect(await cache.read('team-a'), {'team': 'Blue Falcons'});
  });

  test('clearing drops the unscoped cache from older builds', () async {
    SharedPreferences.setMockInitialValues({
      'taskops.snapshot.v1': '{"team":"Old Team"}',
    });
    final cache = PreferencesSnapshotCache();

    await cache.clear('team-a');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('taskops.snapshot.v1'), isNull);
  });
}
