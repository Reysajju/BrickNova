import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Local persistence (spec 1: JSON in local storage). Everything is
/// best-effort: a storage failure never blocks gameplay.
class StorageService {
  static const _key = 'bricknova_save_v1';

  Future<Map<String, dynamic>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return {};
      return (jsonDecode(raw) as Map).cast<String, dynamic>();
    } catch (_) {
      return {};
    }
  }

  Future<void> save(Map<String, dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(data));
    } catch (_) {
      // Storage full / unavailable - ignore, keep playing.
    }
  }
}
