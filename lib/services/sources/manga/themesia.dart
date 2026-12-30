import 'dart:convert';

import '../../../data/manga_models.dart';
import '../../../data/media_models.dart';
import 'site.dart';

const kThemesiaPrefix = 'ts~';
final _dirs = <String, String>{};

/// Pembaca umum situs bertema MangaThemesia. Kunci: "ts~domain".
class Themesia extends MangaSite {
  final String host;
  const Themesia(this.host);

  @override
  String get key => '$kThemesiaPrefix$host';
  @override
  String get name => host;
  @override
  String get defaultBase => 'https://$host';

  String _path(String href) => Uri.parse(absUrl(base, href)).path;
  String _url(String raw) => '$base/${raw.replaceAll('~', '/')}/';

  String _img(dynamic e) {
    final s = e?.attributes['data-src'] ??
        e?.attributes['data-lazy-src'] ??
        e?.attributes['src'] ??
        '';
    return s.isEmpty ? '' : absUrl(base, s);
  }

  Future<List<SearchItem>> _list(String url) async {
    final doc = await getDoc(url);
    return [
      for (final a in doc.querySelectorAll('.listupd .bsx a'))
        card(
          _path(a.attributes['href'] ?? '')
              .split('/')
              .where((x) => x.isNotEmpty)
              .join('~'),
          a.attributes['title'] ?? txt(a.querySelector('.tt')),
          _img(a.querySelector('img')),
        ),
    ];
  }

  @override
  Future<List<SearchItem>> browse({
    String q = '',
    String sort = 'popular',
    List<String> genres = const [],
  }) async {
    if (q.trim().isNotEmpty) {
      return _list('$base/?s=${Uri.encodeQueryComponent(q.trim())}');
    }
    final order = sort == 'popular' ? 'popular' : 'update';
    // folder daftar beda-beda tiap situs, coba satu-satu
    for (final d in [if (_dirs[host] != null) _dirs[host]!, 'manga', 'komik', 'series']) {
      try {
        final l = await _list('$base/$d/?order=$order');
        if (l.isNotEmpty) {
          _dirs[host] = d;
          return l;
        }
      } catch (_) {}
    }
    return const [];
  }

  @override
  Future<Manga> detail(String raw) async {
    final doc = await getDoc(_url(raw));
    var status = '';
    for (final e in doc.querySelectorAll('.tsinfo .imptdt, .infotable tr')) {
      if (e.text.contains('Status')) {
        status = statusId(e.text.replaceFirst('Status', ''));
      }
    }
    return Manga(
      id: gid(raw),
      title: txt(doc.querySelector('h1.entry-title')),
      cover: _img(doc.querySelector('.thumb img')),
      status: status,
      description: txt(doc.querySelector('.entry-content[itemprop=description]')),
      genres: [for (final a in doc.querySelectorAll('.mgen a')) txt(a)],
    );
  }

  @override
  Future<List<MangaChapter>> chapters(String raw) async {
    final doc = await getDoc(_url(raw));
    final out = <MangaChapter>[];
    for (final li in doc.querySelectorAll('#chapterlist li')) {
      final href = li.querySelector('a')?.attributes['href'] ?? '';
      if (href.isEmpty || href.startsWith('#')) continue;
      final title = txt(li.querySelector('.chapternum'));
      final n = chapNum(title);
      out.add(MangaChapter(
        id: gid(_path(href)),
        title: chapTitle(title, n),
        number: n,
        lang: 'id',
      ));
    }
    return oldToNew(out);
  }

  @override
  Future<List<String>> pages(String rawChapter) async {
    final doc = await getDoc('$base$rawChapter');
    for (final s in doc.querySelectorAll('script')) {
      final m = RegExp(r'ts_reader\.run\((\{.*\})\)', dotAll: true)
          .firstMatch(s.text);
      if (m == null) continue;
      final src = (jsonDecode(m.group(1)!)['sources'] as List?) ?? const [];
      if (src.isNotEmpty) {
        return [for (final x in src.first['images']) absUrl(base, '$x')];
      }
    }
    return [
      for (final i in doc.querySelectorAll('#readerarea img'))
        if (_img(i).isNotEmpty) _img(i),
    ];
  }

  @override
  String webUrl(String raw) => _url(raw);
}
