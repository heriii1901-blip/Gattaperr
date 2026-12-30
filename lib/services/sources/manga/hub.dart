import '../../../data/manga_models.dart';
import '../../../data/media_models.dart';
import '../mangadex.dart';
import 'kiryuu.dart';
import 'komikav.dart';
import 'komiku.dart';
import 'shinigami.dart';
import 'site.dart';
import 'site_prefs.dart';
import 'themesia.dart';
import 'voratoon.dart';

export '../mangadex.dart' show kMangaHeaders;

/// Kunci sumber bawaan (MangaDex tidak pakai awalan di ID, biar favorit lama tetap jalan).
const kMangaDexKey = 'mangadex';

/// Semua situs scraper. Mau tambah situs baru: buat kelas turunan MangaSite lalu daftarkan di sini.
const kMangaSites = <MangaSite>[
  Shinigami(),
  Komiku(),
  Kiryuu(),
  KomikAV(),
  VoraToon(),
];

/// Pilihan sumber buat chip di menu Cari.
List<({String key, String name})> mangaSourceChoices() => [
  (key: kMangaDexKey, name: 'MangaDex'),
  for (final s in kMangaSites)
    if (SitePrefs.enabled(s.key)) (key: s.key, name: s.name),
];

MangaSite? _siteOf(String id) {
  final i = id.indexOf(':');
  if (i <= 0) return null;
  return _siteByKey(id.substring(0, i));
}

String _raw(String id) => id.substring(id.indexOf(':') + 1);

MangaSite? _siteByKey(String key) {
  if (key.startsWith(kThemesiaPrefix)) {
    return Themesia(key.substring(kThemesiaPrefix.length));
  }
  for (final s in kMangaSites) {
    if (s.key == key) return s;
  }
  return null;
}

/// Daftar judul dari satu situs scraper (q kosong = populer/terbaru). sort: popular | latest.
Future<List<SearchItem>> mangaBrowse(
  String srcKey, {
  String q = '',
  String sort = 'popular',
  List<String> genres = const [],
}) {
  final s = _siteByKey(srcKey);
  if (s == null) return Future.value(const []);
  return s.browse(q: q, sort: sort, genres: genres);
}

/// Isi lembar filter genre untuk satu situs scraper.
Future<Map<String, List<String>>> mangaGenreSections(String srcKey) async {
  final s = _siteByKey(srcKey);
  if (s == null) return const {};
  final names = (await s.genreMap()).keys.toList()..sort();
  if (names.isEmpty) return const {};
  final title = s.maxGenres == 0
      ? 'Genre'
      : 'Genre (situs ini hanya memakai ${s.maxGenres})';
  return {title: names};
}

Future<Manga> mangaDetail(String id) {
  final s = _siteOf(id);
  return s == null ? mdDetail(id) : s.detail(_raw(id));
}

Future<List<MangaChapter>> mangaChapters(String id) {
  final s = _siteOf(id);
  return s == null ? mdChapters(id) : s.chapters(_raw(id));
}

Future<List<String>> mangaPages(String chapterId) {
  final s = _siteOf(chapterId);
  return s == null ? mdPages(chapterId) : s.pages(_raw(chapterId));
}

/// Header gambar halaman. id = ID manga atau ID chapter.
Map<String, String> mangaHeaders(String id) =>
    _siteOf(id)?.imageHeaders() ?? kMangaHeaders;

String mangaWebUrl(String id) {
  final s = _siteOf(id);
  return s == null ? 'https://mangadex.org/title/$id' : s.webUrl(_raw(id));
}

String mangaSiteName(String id) => _siteOf(id)?.name ?? 'MangaDex';

/// Header buat cover (beberapa situs menolak gambar tanpa Referer). null = tidak perlu.
Map<String, String>? coverHeaders(String url) {
  final h = Uri.tryParse(url)?.host ?? '';
  if (h.isEmpty) return null;
  for (final s in kMangaSites) {
    final parts = (Uri.tryParse(s.base)?.host ?? '').split('.');
    if (parts.length < 2) continue;
    final root = parts.sublist(parts.length - 2).join('.');
    if (h == root || h.endsWith('.$root')) return s.imageHeaders();
  }
  if (h.contains('komikid') || h.contains('komiku')) {
    return const Komiku().imageHeaders();
  }
  return null;
}
