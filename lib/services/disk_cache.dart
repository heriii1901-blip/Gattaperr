import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Cache JSON di perangkat (shared_preferences) dengan batas umur.
/// Dipakai buat hasil yang mahal diambil ulang: daftar episode Jikan,
/// pencocokan judul ke situs tonton, dan daftar episode di situs itu.
class DiskCache {
  static SharedPreferences? _sp;
  static Future<SharedPreferences> _prefs() async =>
      _sp ??= await SharedPreferences.getInstance();

  /// Isi cache, atau null kalau belum ada / sudah lewat [maxAge].
  static Future<dynamic> get(String key, Duration maxAge) async {
    try {
      final raw = (await _prefs()).getString('dc:$key');
      if (raw == null) return null;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final at = (m['t'] as num).toInt();
      if (DateTime.now().millisecondsSinceEpoch - at > maxAge.inMilliseconds) {
        return null;
      }
      return m['v'];
    } catch (_) {
      return null;
    }
  }

  static Future<void> put(String key, Object value) async {
    try {
      await (await _prefs()).setString(
        'dc:$key',
        jsonEncode({'t': DateTime.now().millisecondsSinceEpoch, 'v': value}),
      );
    } catch (_) {
      // gagal nyimpan cache bukan masalah
    }
  }
}
