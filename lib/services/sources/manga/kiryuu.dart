import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../../../data/manga_models.dart';
import '../../../data/media_models.dart';
import 'site.dart';

String?
_kiryuuNonce; // token pencarian dari situs, dipakai ulang sampai kedaluwarsa

/// Kiryuu: situs WordPress tema "NatsuId" (diport dari ekstensi Keiyoushi).
/// Daftar lewat admin-ajax (butuh nonce), detail lewat wp-json.
/// ID manga di app berbentuk "kiryuu:<idWordPress>~<slug>".
/// Domainnya sering ganti (v8.kiryuu.to sekarang): ubah `base` kalau perlu.
class Kiryuu extends MangaSite {
  const Kiryuu();

  @override
  String get key => 'kiryuu';
  @override
  String get name => 'Kiryuu';
  @override
  String get defaultBase => 'https://v8.kiryuu.to';

  static const _xhr = {'X-Requested-With': 'XMLHttpRequest'};

  Map<String, String> get _hx => {..._xhr, 'Referer': '$base/'};

  Future<String> _nonce({bool fresh = false}) async {
    if (!fresh && _kiryuuNonce != null) return _kiryuuNonce!;
    final res = await httpGet(
      '$base/wp-admin/admin-ajax.php?type=search_form&action=get_nonce',
      headers: _hx,
    );
    final v = html_parser
        .parse(decode(res))
        .querySelector('input[name=search_nonce]')
        ?.attributes['value'];
    if (v == null || v.isEmpty)
      throw Exception('Token pencarian Kiryuu tidak ketemu');
    return _kiryuuNonce = v;
  }

  Future<http.Response> _post(
    String q,
    String orderby,
    List<String> genres, {
    bool retry = true,
  }) async {
    final req =
        http.MultipartRequest(
            'POST',
            Uri.parse('$base/wp-admin/admin-ajax.php?action=advanced_search'),
          )
          ..headers.addAll({'User-Agent': kBrowserUA, ..._hx})
          ..fields.addAll({
            'nonce': await _nonce(fresh: !retry),
            'inclusion': 'OR',
            'exclusion': 'OR',
            'page': '1',
            'genre': jsonEncode(genres),
            'genre_exclude': '[]',
            'author': '[]',
            'artist': '[]',
            'project': '0',
            'type': '[]',
            'status': '[]',
            'order': 'desc',
            'orderby': orderby,
            'query': q.trim(),
          });
    final res = await http.Response.fromStream(
      await req.send().timeout(const Duration(seconds: 20)),
    );
    if (res.statusCode != 200 && retry) return _post(q, orderby, genres, retry: false);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Kiryuu menolak (HTTP ${res.statusCode})');
    }
    return res;
  }

  // ---- bantu baca JSON wp-json ----
  List<String> _terms(Map m, String tax) {
    final groups = ((m['_embedded'] as Map?)?['wp:term'] as List?) ?? const [];
    for (final g in groups) {
      if (g is List &&
          g.isNotEmpty &&
          g.first is Map &&
          (g.first as Map)['taxonomy'] == tax) {
        return [
          for (final t in g)
            if (t is Map) '${t['name']}',
        ];
      }
    }
    return const [];
  }

  String _cover(Map m) {
    final fm =
        ((m['_embedded'] as Map?)?['wp:featuredmedia'] as List?)?.firstOrNull;
    final u = fm is Map ? fm['source_url'] : null;
    if (u is String && u.isNotEmpty) return u;
    final og =
        ((m['yoast_head_json'] as Map?)?['og_image'] as List?)?.firstOrNull;
    return og is Map ? '${og['url'] ?? ''}' : '';
  }

  String _title(Map m) =>
      unescape('${(m['title'] as Map?)?['rendered'] ?? ''}');

  SearchItem _card(Map m) =>
      card('${m['id']}~${m['slug']}', _title(m), _cover(m));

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
    final res = await _post(
      q,
      sort == 'latest' ? 'updated' : 'popular',
      picked,
    );
    final doc = html_parser.parse(decode(res));
    final slugs = <String>[];
    for (final a in doc.querySelectorAll('a[href*="/manga/"]')) {
      final p = a.parentNode;
      if (p is! Element || p.localName != 'div') continue;
      if (!a.children.any((c) => c.localName == 'img')) continue;
      final segs = Uri.parse(absUrl(base, a.attributes['href'] ?? ''))
          .pathSegments;
      if (segs.length >= 2 && segs[0] == 'manga' && !slugs.contains(segs[1])) {
        slugs.add(segs[1]);
      }
    }
    if (slugs.isEmpty) return [];
    final qs = [
      for (final s in slugs) 'slug%5B%5D=${Uri.encodeQueryComponent(s)}',
      'per_page=${slugs.length + 1}',
      '_embed',
    ].join('&');
    final list = await getJsonBody(
      '$base/wp-json/wp/v2/manga?$qs',
      headers: _xhr,
    ) as List;
    final by = <String, Map>{
      for (final m in list)
        if (m is Map && !_terms(m, 'type').contains('Novel')) '${m['slug']}': m,
    };
    return [
      for (final s in slugs)
        if (by[s] != null) _card(by[s]!),
    ];
  }

  @override
  Future<Map<String, String>> genreMap() async {
    final l = await getJsonBody(
      '$base/wp-json/wp/v2/genre?per_page=100&orderby=count&order=desc',
      headers: _xhr,
    ) as List;
    return {
      for (final t in l)
        if (t is Map) unescape('${t['name']}'): '${t['slug']}',
    };
  }

  @override
  Future<Manga> detail(String raw) async {
    final id = raw.split('~').first;
    final m = await getJsonBody(
      '$base/wp-json/wp/v2/manga/$id?_embed',
      headers: _xhr,
    ) as Map;
    final main =
        (html_parser
                    .parse('${(m['content'] as Map?)?['rendered'] ?? ''}')
                    .body
                    ?.text ??
                '')
            .trim();
    final meta = (m['meta'] ?? m['metadata']) as Map?;
    final altRaw = '${(meta?['meta'] as Map?)?['alternative_title'] ?? ''}';
    final title = _title(m);
    final alts = altRaw
        .split(',')
        .map((e) => unescape(e.trim()))
        .where((e) => e.isNotEmpty && e.toLowerCase() != title.toLowerCase())
        .toSet()
        .toList();
    final desc = alts.isEmpty
        ? main
        : '$main\n\nJudul lain:\n${alts.map((e) => '- $e').join('\n')}'.trim();
    return Manga(
      id: gid(raw),
      title: title,
      cover: _cover(m),
      status: statusId(_terms(m, 'status').join(' ')),
      description: desc,
      genres: {..._terms(m, 'genre'), ..._terms(m, 'type')}.toList(),
      author: _terms(m, 'author').join(', '),
      artist: _terms(m, 'artist').join(', '),
    );
  }

  @override
  Future<List<MangaChapter>> chapters(String raw) async {
    final id = raw.split('~').first;
    final doc = await getDoc(
      '$base/wp-admin/admin-ajax.php?manga_id=$id&page=1&action=chapter_list',
      headers: _hx,
    );
    final out = <MangaChapter>[];
    for (final a in doc.querySelectorAll('a')) {
      final t = a.querySelector('time');
      final href = a.attributes['href'];
      if (t == null || href == null) continue;
      final span = a.querySelector('span');
      var name = span == null ? a.text.trim() : ownText(span);
      if (name.isEmpty) name = span?.text.trim() ?? '';
      final n = chapNum(name);
      out.add(
        MangaChapter(
          id: gid(Uri.parse(absUrl(base, href)).path),
          title: chapTitle(name, n),
          number: n,
          lang: 'id',
          at: DateTime.tryParse(t.attributes['datetime'] ?? ''),
        ),
      );
    }
    return oldToNew(out);
  }

  @override
  Future<List<String>> pages(String rawChapter) async {
    final doc = await getDoc(
      '$base$rawChapter',
      headers: {'Referer': '$base/'},
    );
    final out = <String>[];
    for (final img in doc.querySelectorAll('section[data-image-data] img')) {
      final s = img.attributes['src'] ?? img.attributes['data-src'] ?? '';
      if (s.isNotEmpty) out.add(absUrl(base, s));
    }
    return out;
  }

  @override
  String webUrl(String raw) => '$base/manga/${raw.split('~').last}/';
}
