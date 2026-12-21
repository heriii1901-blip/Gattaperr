import 'package:html/dom.dart';

import '../../../data/manga_models.dart';
import '../../../data/media_models.dart';
import 'site.dart';

/// Komiku: scraping HTML (diport dari ekstensi Keiyoushi).
/// Daftar populer/terbaru/cari lewat api.komiku.org, detail dan baca lewat komiku.org.
class Komiku extends MangaSite {
  const Komiku();

  @override
  String get key => 'komiku';
  @override
  String get name => 'Komiku';
  @override
  String get defaultBase => 'https://komiku.org';

  static const _api = 'https://api.komiku.org';
  
  Map<String, String> get _ref => {'Referer': '$base/'};

  List<SearchItem> _list(Document doc) {
    final out = <SearchItem>[];
    for (final e in doc.querySelectorAll('div.bge')) {
      final h3 = e.querySelector('h3');
      if (h3 == null) continue;
      Element? a;
      for (final x in e.querySelectorAll('a')) {
        if (x.querySelector('h3') != null) {
          a = x;
          break;
        }
      }
      final href = a?.attributes['href'];
      if (href == null) continue;
      final slug = RegExp(r'/manga/([^/]+)').firstMatch(href)?.group(1);
      if (slug == null) continue;
      final img = e.querySelector('img');
      final src = img?.attributes['src'] ?? img?.attributes['data-src'] ?? '';
      out.add(
        card(
          slug,
          h3.text.trim(),
          src.isEmpty ? '' : stripQuery(absUrl(base, src)),
        ),
      );
    }
    return out;
  }

  @override
  Future<List<SearchItem>> browse({
    String q = '',
    String sort = 'popular',
  }) async {
    final String url;
    if (q.trim().isNotEmpty) {
      url = '$_api/manga/?s=${Uri.encodeQueryComponent(q.trim())}';
    } else if (sort == 'latest') {
      url = '$_api/manga/?orderby=modified';
    } else {
      url = '$_api/other/hot/?orderby=meta_value_num';
    }
    return _list(await getDoc(url, headers: _ref));
  }

  @override
  Future<Manga> detail(String raw) async {
    final doc = await getDoc('$base/manga/$raw/', headers: _ref);

    String row(List<String> labels) {
      for (final tr in doc.querySelectorAll('table.inftable tr')) {
        final tds = tr.querySelectorAll('td');
        if (tds.length < 2) continue;
        final k = tds.first.text.toLowerCase();
        if (labels.any((l) => k.contains(l.toLowerCase()))) {
          return tds[1].text.trim();
        }
      }
      return '';
    }

    final syn = txt(
      doc.querySelector('#Sinopsis > p, p.desc[itemprop=description]'),
    );
    final alt = row(['Judul Indonesia', 'Judul Alternatif']);
    final desc = [
      if (syn.isNotEmpty) syn,
      if (alt.isNotEmpty) 'Judul Alternatif: $alt',
    ].join('\n\n');

    var title = txt(doc.querySelector('h1'))
        .replaceFirst(RegExp(r'^Komik\s+', caseSensitive: false), '');
    if (title.isEmpty) {
      title =
          doc
              .querySelector('meta[property="og:title"]')
              ?.attributes['content'] ??
          raw;
    }
    final img = doc.querySelector('div.ims > img, img[itemprop=image]');
    final src = img?.attributes['src'] ?? '';

    return Manga(
      id: gid(raw),
      title: title,
      cover: src.isEmpty ? '' : stripQuery(absUrl(base, src)),
      status: statusId(row(['Status'])),
      author: row(['Pengarang', 'Author', 'Komikus']),
      description: desc,
      genres: [
        for (final s in doc.querySelectorAll('ul.genre li.genre a span'))
          s.text.trim(),
      ],
    );
  }

  @override
  Future<List<MangaChapter>> chapters(String raw) async {
    final doc = await getDoc('$base/manga/$raw/', headers: _ref);
    final out = <MangaChapter>[];
    for (final tr in doc.querySelectorAll('#Daftar_Chapter tr')) {
      if (tr.querySelector('td.judulseries') == null) continue;
      final a = tr.querySelector('a');
      final href = a?.attributes['href'];
      if (a == null || href == null) continue;
      final name = a.text.trim();
      final n = chapNum(name);
      final ts = txt(tr.querySelector('td.tanggalseries'));
      out.add(
        MangaChapter(
          id: gid(Uri.parse(absUrl(base, href)).path),
          title: chapTitle(name, n),
          number: n,
          lang: 'id',
          at: ts.contains('lalu') ? relDate(ts) : dmy(ts),
        ),
      );
    }
    return oldToNew(out);
  }

  @override
  Future<List<String>> pages(String rawChapter) async {
    final doc = await getDoc('$base$rawChapter', headers: _ref);
    final imgs = doc.querySelectorAll('#Baca_Komik img');
    final out = <String>[];
    for (final i in imgs) {
      final s = i.attributes['data-src'] ?? '';
      if (s.isEmpty || s.contains('komiku-promosi')) continue;
      out.add(absUrl(base, s));
    }
    if (out.isEmpty) {
      // cadangan: halaman yang tidak pakai lazy-load
      for (final i in imgs) {
        final s = i.attributes['src'] ?? '';
        if (s.isEmpty || s.contains('komiku-promosi')) continue;
        out.add(absUrl(base, s));
      }
    }
    return out;
  }

  @override
  String webUrl(String raw) => '$base/manga/$raw/';

  @override
  Map<String, String> imageHeaders() => {
    'User-Agent': kBrowserUA,
    'Referer': '$base/',
    'Accept':
        'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8',
  };
}
