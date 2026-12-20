import 'package:shared_preferences/shared_preferences.dart';

/// Pengaturan per situs manga: domain buatan sendiri dan aktif/nonaktif.
/// Disimpan di perangkat (shared_preferences).
class SitePrefs {
  SitePrefs._();

  static SharedPreferences? _sp;
  static const _kBase = 'gattaper:manga_base:';
  static const _kOff = 'gattaper:manga_off:';

  /// Panggil sekali di main() sebelum runApp.
  static Future<void> load() async {
    _sp = await SharedPreferences.getInstance();
  }

  /// Domain yang dipakai: buatan sendiri kalau ada, kalau tidak pakai bawaan.
  static String base(String key, String fallback) {
    final v = _sp?.getString('$_kBase$key')?.trim() ?? '';
    return v.isEmpty ? fallback : v;
  }

  static bool isCustom(String key) =>
      (_sp?.getString('$_kBase$key') ?? '').trim().isNotEmpty;

  /// Kosongkan url = kembali ke domain bawaan.
  static Future<void> setBase(String key, String url) async {
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    if (u.isEmpty) {
      await _sp?.remove('$_kBase$key');
      return;
    }
    if (!u.startsWith('http://') && !u.startsWith('https://')) {
      u = 'https://$u';
    }
    await _sp?.setString('$_kBase$key', u);
  }

  static bool enabled(String key) => !(_sp?.getBool('$_kOff$key') ?? false);

  static Future<void> setEnabled(String key, bool on) async {
    if (on) {
      await _sp?.remove('$_kOff$key');
    } else {
      await _sp?.setBool('$_kOff$key', true);
    }
  }
}
