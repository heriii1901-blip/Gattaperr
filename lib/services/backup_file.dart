import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// File backup pilihan user yang di-update otomatis (Android).
class BackupFile {
  BackupFile._();

  static const _ch = MethodChannel('gattaper/backup');
  static const _key = 'gattaper:backup_uri';

  static bool get supported => Platform.isAndroid;

  static Future<String?> create() => _ch.invokeMethod<String>('create');
  static Future<String?> pick() => _ch.invokeMethod<String>('pick');

  static Future<String> read(String uri) async =>
      (await _ch.invokeMethod<String>('read', {'uri': uri}))!;

  static Future<void> write(String uri, Map<String, dynamic> data) =>
      _ch.invokeMethod('write', {'uri': uri, 'text': jsonEncode(data)});

  static Future<void> use(String uri) async =>
      (await SharedPreferences.getInstance()).setString(_key, uri);

  /// Update file yang tersambung, cuma kalau isinya berubah.
  static Future<void> update(Map<String, dynamic> data) async {
    if (!supported) return;
    try {
      final uri = (await SharedPreferences.getInstance()).getString(_key);
      if (uri == null) return;
      try {
        final old = jsonDecode(await read(uri)) as Map<String, dynamic>;
        old.remove('createdAt');
        final now = {...data}..remove('createdAt');
        if (jsonEncode(old) == jsonEncode(now)) return;
      } catch (_) {} // file kosong/rusak: tulis ulang
      await write(uri, data);
    } catch (_) {}
  }
}
