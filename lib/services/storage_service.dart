import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/profile_model.dart';
import '../models/race_ui_models.dart';
import '../models/settings_model.dart';

/// Persistent local device storage keys aligned with the reference app.
abstract final class StorageKeys {
  static const String profile = 'lutangai.profile.v1';
  static const String settings = 'lutangai.settings.v1';
  static const String servers = 'lutangai.servers.v1';
  static const String lastSeed = 'lutangai.lastSeed';
}

class StorageService {
  StorageService([this._prefs]);

  final SharedPreferences? _prefs;
  final Map<String, String> _memoryFallback = <String, String>{};

  String? getString(String key) {
    try {
      return _prefs?.getString(key) ?? _memoryFallback[key];
    } catch (_) {
      return _memoryFallback[key];
    }
  }

  Future<bool> setString(String key, String value) async {
    _memoryFallback[key] = value;
    try {
      return await (_prefs?.setString(key, value) ?? Future<bool>.value(true));
    } catch (_) {
      return false;
    }
  }

  PlayerProfile loadProfile() {
    final raw = getString(StorageKeys.profile);
    if (raw == null || raw.isEmpty) return const PlayerProfile();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return PlayerProfile.fromJson(decoded);
      }
    } catch (_) {}
    return const PlayerProfile();
  }

  /// Persists the profile. If the full payload (large ghost samples) fails
  /// under platform storage limits, retries with sample-stripped ghosts so
  /// personal bests / stats are never silently lost.
  Future<bool> saveProfile(PlayerProfile profile) async {
    final encoded = jsonEncode(profile.toJson());
    if (await setString(StorageKeys.profile, encoded)) return true;

    final strippedGhosts = <String, GhostSummary>{
      for (final e in profile.ghosts.entries)
        e.key: GhostSummary(
          seed: e.value.seed,
          mapId: e.value.mapId,
          length: e.value.length,
          charId: e.value.charId,
          time: e.value.time,
          track: e.value.track,
          samples: const <GhostSample>[],
        ),
    };
    final fallback = profile.copyWith(ghosts: strippedGhosts);
    return setString(StorageKeys.profile, jsonEncode(fallback.toJson()));
  }

  GameSettings loadSettings() {
    final raw = getString(StorageKeys.settings);
    if (raw == null || raw.isEmpty) return const GameSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return GameSettings.fromJson(decoded);
      }
    } catch (_) {}
    return const GameSettings();
  }

  Future<void> saveSettings(GameSettings settings) =>
      setString(StorageKeys.settings, jsonEncode(settings.toJson()));

  ServerConfigModel loadServers() {
    final raw = getString(StorageKeys.servers);
    if (raw == null || raw.isEmpty) return const ServerConfigModel();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return ServerConfigModel.fromJson(decoded);
      }
    } catch (_) {}
    return const ServerConfigModel();
  }

  Future<void> saveServers(ServerConfigModel servers) =>
      setString(StorageKeys.servers, jsonEncode(servers.toJson()));

  int? loadLastSeed() {
    final raw = getString(StorageKeys.lastSeed);
    if (raw == null || raw.isEmpty) return null;
    return int.tryParse(raw);
  }

  Future<void> saveLastSeed(int seed) =>
      setString(StorageKeys.lastSeed, seed.toString());

  static Future<StorageService> create() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return StorageService(prefs);
    } catch (_) {
      return StorageService();
    }
  }
}
