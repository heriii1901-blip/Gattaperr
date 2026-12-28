import 'package:html/dom.dart';

import '../../../data/manga_models.dart';
import '../../../data/media_models.dart';
import 'site.dart';

/// Komik AV: scraping HTML (diport dari ekstensi Keiyoushi).
/// Situsnya "load more" dengan ?page=N yang mengembalikan halaman 1..N sekaligus,
/// jadi daftar selalu diminta ?page=3 (sekitar 54 judul).
class KomikAV extends MangaSite {
  const KomikAV();

  @override
  String get key => 'komikav';
  @override
  String get name => 'Komik AV';
  @override
  String get defaultBase => 'https://komikav.net';

  @override
  Future<List<SearchItem>> browse({
    String q = '',
    String sort = 'popular',
    List<String> genres = const [],
  }) async {
    final map = genres.isEmpty ? const <String, String>{} : await genreMap();
    final picked = [
      for (final g in genres)
        if (map[g] != null) map[g]!,
    ];
    final String path;
    if (picked.isNotEmpty && q.trim().isEmpty) {
      path = '/tax/genre/${picked.first}/';
    } else if (q.trim().isNotEmpty) {
      path = '/search/${Uri.encodeComponent(q.trim())}/';
    } else if (sort == 'latest') {
      path = '/';
    } else {
      path = '/popular/';
    }
    final doc = await getDoc('$base$path?page=3');
    final seen = <String>{};
    final out = <SearchItem>[];
    for (final a in doc.querySelectorAll('a.relative.overflow-hidden')) {
      final href = a.attributes['href'] ?? '';
      if (!href.startsWith('/manga/')) continue;
      final img = a.querySelector('img.lazyimage');
      if (img == null) continue;
      final slug = RegExp(r'^/manga/([^/]+)').firstMatch(href)?.group(1);
      if (slug == null || !seen.add(slug)) continue;
      final c = img.attributes['data-src'] ?? img.attributes['src'] ?? '';
      out.add(
        card(
          slug,
          img.attributes['alt'] ?? slug,
          c.isEmpty ? '' : absUrl(base, c),
        ),
      );
    }
    return out;
  }

  @override
  int get maxGenres => 1;

  @override
  Future<Map<String, String>> genreMap() async {
    final doc = await getDoc('$base/tax/genre/');
    return {
      for (final a in doc.querySelectorAll('a[href^="/tax/genre/"]'))
        if (a.text.trim().isNotEmpty)
          a.text.trim(): a.attributes['href']!
              .replaceFirst('/tax/genre/', '')
              .replaceAll('/', ''),
    };
  }

  Manga _details(Document doc, String raw) {
    final title = txt(doc.querySelector('h1.font-kghappy'));
    final cover =
        doc.querySelector('meta[property="og:image"]')?.attributes['content'] ??
        '';
    final type = txt(doc.querySelector('div.rounded-l-full'));
    final genres = [
      if (type.isNotEmpty) type,
      for (final a in doc.querySelectorAll('a[href^="/tax/genre/"]'))
        a.text.trim(),
    ];
    final desc = (doc.querySelector('div.mt-4.w-full > p')?.text ?? '')
        .replaceAll('&#x20;', '')
        .trim();
    return Manga(
      id: gid(raw),
      title: title.isEmpty ? raw : title,
      cover: cover,
      status: statusId(txt(doc.querySelector('div.rounded-r-full'))),
      description: desc,
      genres: genres,
    );
  }

  @override
  Future<Manga> detail(String raw) async =>
      _details(await getDoc('$base/manga/$raw/'), raw);

  @override
  Future<List<MangaChapter>> chapters(String raw) async {
    final doc = await getDoc('$base/manga/$raw/');
    final out = <MangaChapter>[];
    for (final a in doc.querySelectorAll(
      'div.overflow-y-auto > a[href*="/chapter-"]',
    )) {
      final href = a.attributes['href'] ?? '';
      final name = txt(a.querySelector('p'));
      final n = chapNum(name);
      out.add(
        MangaChapter(
          id: gid(Uri.parse(absUrl(base, href)).path),
          title: chapTitle(name, n),
          number: n,
          lang: 'id',
          at: relDate(txt(a.querySelector('p.text-xs'))),
        ),
      );
    }
    return oldToNew(out);
  }

  @override
  Future<List<String>> pages(String rawChapter) async {
    final doc = await getDoc('$base$rawChapter');
    final out = <String>[];
    for (final Element img in doc.querySelectorAll(
      'img.imgku:not(.langsungload)',
    )) {
      final s = img.attributes['src'] ?? img.attributes['data-src'] ?? '';
      if (s.isNotEmpty) out.add(absUrl(base, s));
    }
    return out;
  }

  @override
  String webUrl(String raw) => '$base/manga/$raw/';
}
