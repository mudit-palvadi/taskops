import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Stores the last successful snapshot so a cold start without network still
/// has the team, riddles, and leaderboard.
abstract class SnapshotCache {
  Future<Map<String, dynamic>?> read();

  Future<void> write(Map<String, dynamic> data);

  Future<void> clear();
}

class PreferencesSnapshotCache implements SnapshotCache {
  static const _key = 'taskops.snapshot.v1';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  Future<Map<String, dynamic>?> read() async {
    final raw = (await _prefs).getString(_key);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded.cast<String, dynamic>() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(Map<String, dynamic> data) async {
    await (await _prefs).setString(_key, jsonEncode(data));
  }

  @override
  Future<void> clear() async {
    await (await _prefs).remove(_key);
  }
}
