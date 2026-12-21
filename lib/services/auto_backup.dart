import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../state/app_store.dart';
import 'backup_file.dart';

/// Backup otomatis: tiap app ditutup, isi app (koleksi, progres, profil, pengaturan)
/// ditulis ke file di folder app. Disimpan 2 versi: yang terbaru dan satu sebelumnya.
class AutoBackup {
  AutoBackup._();

  static const _file = 'gattaper_auto_backup.json';
  static const _prev = 'gattaper_auto_backup_prev.json';

  static Future<Directory> _dir() async {
    Directory base;
    try {
      // Android: .../Android/data/<nama paket>/files
      base = await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
    } catch (_) {
      base = await getApplicationDocumentsDirectory(); // Windows dll
    }
    final d = Directory('${base.path}${Platform.pathSeparator}backup');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// Alamat folder backup (buat ditampilkan di menu Backup & Restore).
  static Future<String> folder() async {
    try {
      return (await _dir()).path;
    } catch (_) {
      return '';
    }
  }

  /// Tulis backup sekarang. Gagal = diam saja (bukan masalah besar).
  static Future<void> save(AppStore store) async {
    await BackupFile.update(store.exportBackup());
    try {
      final d = await _dir();
      final f = File('${d.path}${Platform.pathSeparator}$_file');
      if (await f.exists()) {
        await f.copy('${d.path}${Platform.pathSeparator}$_prev');
      }
      await f.writeAsString(jsonEncode(store.exportBackup()), flush: true);
    } catch (_) {
      // backup otomatis gagal -> tidak mengganggu app
    }
  }

  /// Isi backup otomatis terbaru, atau null kalau belum ada / rusak.
  static Future<Map<String, dynamic>?> read() async {
    try {
      final d = await _dir();
      final f = File('${d.path}${Platform.pathSeparator}$_file');
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString());
      return j is Map<String, dynamic> ? j : null;
    } catch (_) {
      return null;
    }
  }
}
