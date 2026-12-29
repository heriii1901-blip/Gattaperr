import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

/// Alamat Anime-Indo. Kalau domainnya ganti, cukup ubah di sini (pakai "/" di akhir).
const String kAnimeIndoBase = 'https://anime-indo.lol/';

const _headers = <String, String>{
  'User-Agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
  'Accept':
      'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
  'Accept-Encoding': 'identity',
  'Referer': kAnimeIndoBase,
};

Future<Document> _fetch(String url) async {
  final res = await http
      .get(Uri.parse(url), headers: _headers)
      .timeout(const Duration(seconds: 15));
  if (res.statusCode < 200 || res.statusCode >= 300) {
    throw Exception('Anime-Indo menolak (HTTP ${res.statusCode})');
  }
  return html_parser.parse(utf8.decode(res.bodyBytes, allowMalformed: true));
}

String _t(Element? e) => e?.text.trim() ?? '';

String _abs(String u) {
  if (u.isEmpty) return '';
  try {
    return Uri.parse(kAnimeIndoBase).resolve(u).toString();
  } catch (_) {
    return u;
  }
}

String _lastSeg(String link) {
  final segs = Uri.tryParse(link)
          ?.pathSegments
          .where((s) => s.isNotEmpty)
          .toList() ??
      const <String>[];
  return segs.isEmpty ? '' : segs.last;
}

/// Cari anime lewat judul.
Future<List<dynamic>> animeIndoSearch(String q) async {
  final doc = await _fetch(
    '${kAnimeIndoBase}search/${Uri.encodeComponent(q)}/',
  );
  // Satu baris hasil bisa punya beberapa link (gambar + judul), jadi digabung per id
  final found = <String, Map<String, dynamic>>{};
  for (final a in doc.querySelectorAll('#content-wrap .menu table tr a')) {
    final link = a.attributes['href'] ?? '';
    final id = RegExp(r'/anime/([^/]+)').firstMatch(link)?.group(1) ?? '';
    if (id.isEmpty) continue;
    final e = found.putIfAbsent(
      id,
      () => <String, dynamic>{
        'title': '',
        'id': id,
        'thumb': '',
        'link': _abs(link),
      },
    );
    final t = a.text.trim();
    if (t.length > (e['title'] as String).length) e['title'] = t;
    final img = a.querySelector('img')?.attributes['src'];
    if (img != null && img.isNotEmpty) e['thumb'] = _abs(img);
  }
  return [
    for (final e in found.values)
      if ((e['title'] as String).isNotEmpty) e,
  ];
}

/// Daftar episode satu anime.
Future<List<Map<String, String>>> animeIndoEpisodes(String id) async {
  final doc = await _fetch('${kAnimeIndoBase}anime/$id/');
  final seen = <String>{};
  final out = <Map<String, String>>[];
  for (final a in doc.querySelectorAll('#content-wrap .ngirix .menu .ep a')) {
    final href = a.attributes['href'] ?? '';
    final epId = _lastSeg(href);
    if (epId.isEmpty || !seen.add(epId)) continue;
    out.add({'title': _t(a), 'id': epId, 'link': href});
  }
  return out;
}

/// Satu episode: judul dan link stream. Anime-Indo tidak punya download.
Future<Map<String, dynamic>> animeIndoEpisode(String epId) async {
  final doc = await _fetch('$kAnimeIndoBase$epId/');
  var link = '';
  final mirrors = <Map<String, String>>[];
  for (final a in doc.querySelectorAll('#content-wrap .menu .servers a')) {
    final v = (a.attributes['data-video'] ?? '').trim();
    if (v.isEmpty) continue;
    final u = _abs(v);
    mirrors.add({'name': a.text.trim(), 'url': u});
    if (link.isEmpty) link = u;
  }
  var title = _t(doc.querySelector('#content-wrap .title'));
  if (title.isEmpty) title = _t(doc.querySelector('h1'));
  return <String, dynamic>{
    'title': title,
    'stream_link': link,
    'mirrors': mirrors,
    'download': <String, dynamic>{},
  };
}

/// Daftar "baru update" di halaman depan: semua link yang berisi gambar.
Future<List<dynamic>> animeIndoHome([int page = 1]) async {
  final doc = await _fetch(
      page == 1 ? kAnimeIndoBase : '${kAnimeIndoBase}page/$page/');
  final out = <dynamic>[];
  final seen = <String>{};
  for (final a in doc.querySelectorAll('a')) {
    final img = a.querySelector('img');
    final href = a.attributes['href'] ?? '';
    if (img == null || href.isEmpty || href == '/' || href == kAnimeIndoBase) continue;
    var title = (a.attributes['title'] ?? '').trim();
    if (title.isEmpty) title = _t(a.querySelector('h2, h3, .tt, p'));
    if (title.isEmpty) title = (img.attributes['alt'] ?? '').trim();
    if (title.length < 3 || title.toLowerCase().contains('logo')) continue;
    if (!seen.add(href)) continue;
    out.add(<String, dynamic>{
      'title': title,
      'thumb': _abs(
        img.attributes['data-src'] ??
            img.attributes['data-original'] ??
            img.attributes['src'] ??
            '',
      ),
    });
  }
  return out;
}
