import '../data/manga_models.dart';
import 'disk_cache.dart';

/// Cache detail dan daftar chapter manga di perangkat.
/// Dipakai pola "tampil dulu yang ada, segarkan di belakang".
class MangaCache {
  MangaCache._();

  static const _keep = Duration(days: 90); // masih boleh ditampilkan
  static const _freshOngoing = Duration(hours: 1); // belum perlu cek ulang
  static const _freshDone = Duration(days: 7); // judul tamat jarang berubah

  static Future<Manga?> detail(String id) async {
    final j = await DiskCache.get('mdet2:$id', _keep); // mdet2 = sudah ada pengarang
    if (j is! Map) return null;
    try {
      return Manga(
        id: '${j['id']}',
        title: '${j['t']}',
        cover: '${j['c']}',
        status: '${j['s']}',
        description: '${j['d']}',
        genres: [for (final g in (j['g'] as List? ?? const [])) '$g'],
        author: '${j['a'] ?? ''}',
        artist: '${j['ar'] ?? ''}',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveDetail(String id, Manga m) => DiskCache.put(
    'mdet2:$id',
    {
      'id': m.id,
      't': m.title,
      'c': m.cover,
      's': m.status,
      'd': m.description,
      'g': m.genres,
      'a': m.author,
      'ar': m.artist,
    },
  );

  static Future<List<MangaChapter>?> chapters(String id) async {
    final j = await DiskCache.get('mch:$id', _keep);
    if (j is! List) return null;
    try {
      return [
        for (final r in j)
          MangaChapter(
            id: '${(r as List)[0]}',
            title: '${r[1]}',
            number: '${r[2]}',
            lang: '${r[3]}',
            at: (r[4] as num) == 0
                ? null
                : DateTime.fromMillisecondsSinceEpoch((r[4] as num).toInt()),
          ),
      ];
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveChapters(String id, List<MangaChapter> l) async {
    if (l.isEmpty || l.length > 2000) return; // kosong/kebanyakan: jangan simpan
    await DiskCache.put('mch:$id', [
      for (final c in l)
        [c.id, c.title, c.number, c.lang, c.at?.millisecondsSinceEpoch ?? 0],
    ]);
  }

  /// true = cache chapter masih baru, tidak perlu ambil ulang dari situs.
  static Future<bool> isFresh(String id, String status) async {
    final age = status == 'Tamat' ? _freshDone : _freshOngoing;
    return await DiskCache.get('mch:$id', age) != null;
  }
}
