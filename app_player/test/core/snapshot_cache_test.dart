import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/cache/snapshot_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('persists, reads, and clears the snapshot', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = PreferencesSnapshotCache();

    expect(await cache.read(), isNull);

    await cache.write({'team': 'Blue Falcons', 'points': 430});
    expect(await cache.read(), {'team': 'Blue Falcons', 'points': 430});

    await cache.clear();
    expect(await cache.read(), isNull);
  });
}
