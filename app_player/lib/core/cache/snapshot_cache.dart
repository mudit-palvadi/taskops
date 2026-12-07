import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Stores the last successful snapshot so a cold start without network still
/// has the team, riddles, and leaderboard.
///
/// Entries are scoped to the signed-in account. A team that signs out must not
/// leave its riddles, energy, or points visible to the next team using the
/// same device.
abstract class SnapshotCache {
  Future<Map<String, dynamic>?> read(String scope);

  Future<void> write(String scope, Map<String, dynamic> data);

  Future<void> clear(String scope);
}

class PreferencesSnapshotCache implements SnapshotCache {
  static const _prefix = 'taskops.snapshot.v2';
  static const _legacyKey = 'taskops.snapshot.v1';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  String _key(String scope) => '$_prefix.$scope';

  @override
  Future<Map<String, dynamic>?> read(String scope) async {
    final raw = (await _prefs).getString(_key(scope));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded.cast<String, dynamic>() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String scope, Map<String, dynamic> data) async {
    await (await _prefs).setString(_key(scope), jsonEncode(data));
  }

  @override
  Future<void> clear(String scope) async {
    final prefs = await _prefs;
    await prefs.remove(_key(scope));
    // Drop the unscoped cache written by older builds so it can never be
    // shown to a different team.
    await prefs.remove(_legacyKey);
  }
}
