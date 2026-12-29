import 'dart:convert';
import 'dart:io';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// Alamat Animasu. Kalau domainnya ganti, cukup ubah di sini (pakai "/" di akhir).
const String kAnimasuBase = 'https://v1.animasu.top/';

// Animasu mengirim rantai sertifikat yang tidak lengkap, jadi Windows menolaknya
// (CERTIFICATE_VERIFY_FAILED). Pelonggaran ini hanya berlaku untuk host animasu.top.
final http.Client _client = IOClient(
  HttpClient()
    ..badCertificateCallback =
        (cert, host, port) => host.endsWith('animasu.top'),
);

const _headers = <String, String>{
  'User-Agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
  'Accept':
      'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
  'Accept-Encoding': 'identity',
  'Referer': kAnimasuBase,
};

Future<Document> _fetch(String url) async {
  final res = await _client
      .get(Uri.parse(url), headers: _headers)
      .timeout(const Duration(seconds: 15));
  if (res.statusCode < 200 || res.statusCode >= 300) {
    throw Exception('Animasu menolak (HTTP ${res.statusCode})');
  }
  return html_parser.parse(utf8.decode(res.bodyBytes, allowMalformed: true));
}

String _t(Element? e) => e?.text.trim() ?? '';

String _abs(String u) {
  if (u.isEmpty) return '';
  try {
    return Uri.parse(kAnimasuBase).resolve(u).toString();
  } catch (_) {
    return u;
  }
}

String _slug(String link, String key) =>
    RegExp('/$key/([^/]+)').firstMatch(link)?.group(1) ?? '';

String _lastSeg(String link) {
  final segs = Uri.tryParse(link)
          ?.pathSegments
          .where((s) => s.isNotEmpty)
          .toList() ??
      const <String>[];
  return segs.isEmpty ? '' : segs.last;
}

/// Cari anime lewat judul.
Future<List<dynamic>> animasuSearch(String q) async {
  final doc = await _fetch(
    '${kAnimasuBase}page/1/?s=${Uri.encodeQueryComponent(q)}',
  );
  final seen = <String>{};
  final out = <dynamic>[];
  for (final el in doc.querySelectorAll('.bs')) {
    final a = el.querySelector('a');
    if (a == null) continue;
    final link = a.attributes['href'] ?? '';
    final id = _slug(link, 'anime');
    if (id.isEmpty || !seen.add(id)) continue;
    var title = (a.attributes['title'] ?? '').trim();
    if (title.isEmpty) title = _t(el.querySelector('.tt'));
    if (title.isEmpty) title = _t(el.querySelector('h2'));
    if (title.isEmpty) continue;
    final img = el.querySelector('img');
    out.add(<String, dynamic>{
      'title': title,
      'id': id,
      'thumb': _abs(img?.attributes['data-src'] ?? img?.attributes['src'] ?? ''),
      'link': link,
    });
  }
  return out;
}

/// Daftar episode satu anime.
Future<List<Map<String, String>>> animasuEpisodes(String id) async {
  final doc = await _fetch('${kAnimasuBase}anime/$id/');
  final seen = <String>{};
  final out = <Map<String, String>>[];
  for (final a in doc.querySelectorAll('#daftarepisode li .lchx a')) {
    final href = a.attributes['href'] ?? '';
    final epId = _lastSeg(href);
    if (epId.isEmpty || !seen.add(epId)) continue;
    out.add({'title': _t(a), 'id': epId, 'link': href});
  }
  return out;
}

String _iframeSrc(String value) {
  if (value.startsWith('http') || value.startsWith('//')) return _abs(value);
  try {
    final htmlText =
        utf8.decode(base64.decode(base64.normalize(value)), allowMalformed: true);
    final src = html_parser
            .parseFragment(htmlText)
            .querySelector('iframe')
            ?.attributes['src'] ??
        '';
    return _abs(src.trim());
  } catch (_) {
    return '';
  }
}

/// Satu episode: judul dan link stream (iframe). Download dikosongkan.
Future<Map<String, dynamic>> animasuEpisode(String epId) async {
  final doc = await _fetch('$kAnimasuBase$epId/');
  var link = '';
  final mirrors = <Map<String, String>>[];
  for (final o in doc.querySelectorAll('.mirror option')) {
    final v = (o.attributes['value'] ?? '').trim();
    if (v.isEmpty) continue;
    final u = _iframeSrc(v);
    if (u.isEmpty) continue;
    mirrors.add({'name': o.text.trim(), 'url': u});
    if (link.isEmpty) link = u;
  }
  if (link.isEmpty) {
    link = _abs(
      doc.querySelector('#pembed iframe, .player-embed iframe')
              ?.attributes['src'] ??
          '',
    );
  }
  return <String, dynamic>{
    'title': _t(doc.querySelector('h1')),
    'stream_link': link,
    'mirrors': mirrors,
    'download': <String, dynamic>{},
  };
}

/// Daftar "baru update" di halaman depan: semua link yang berisi gambar.
Future<List<dynamic>> animasuHome([int page = 1]) async {
  final doc = await _fetch(
      page == 1 ? kAnimasuBase : '${kAnimasuBase}page/$page/');
  final out = <dynamic>[];
  final seen = <String>{};
  for (final a in doc.querySelectorAll('a')) {
    final img = a.querySelector('img');
    final href = a.attributes['href'] ?? '';
    if (img == null || href.isEmpty || href == '/' || href == kAnimasuBase) continue;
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
