import 'dart:async';
import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

/// Alamat Otakudesu. Kalau domainnya ganti, cukup ubah di sini (pakai "/" di akhir).
const String kOtakudesuBase = 'https://otakudesu.show/';

const _headers = <String, String>{
  'User-Agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
  'Accept':
      'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
  'Accept-Encoding': 'identity',
  'Referer': kOtakudesuBase,
};

Future<Document> _fetch(String url) async {
  final res = await http
      .get(Uri.parse(url), headers: _headers)
      .timeout(const Duration(seconds: 15));
  if (res.statusCode < 200 || res.statusCode >= 300) {
    throw Exception('Otakudesu menolak (HTTP ${res.statusCode})');
  }
  return html_parser.parse(utf8.decode(res.bodyBytes, allowMalformed: true));
}

String _t(Element? e) => e?.text.trim() ?? '';

String _slug(String link, String key) =>
    RegExp('/$key/([^/]+)').firstMatch(link)?.group(1) ?? '';

/// Daftar "baru update" (anime yang lagi tayang) dari halaman depan.
Future<List<dynamic>> otakuHome([int page = 1]) async {
  final doc = await _fetch(page == 1
      ? kOtakudesuBase
      : '${kOtakudesuBase}ongoing-anime/page/$page/');
  final blocks = doc.querySelector('.venz')?.children ?? const <Element>[];
  if (blocks.isEmpty) return const [];
  final out = <dynamic>[];
  for (final li in blocks.first.querySelectorAll('ul > li')) {
    final a = li.querySelector('.thumb > a');
    if (a == null) continue;
    final title = _t(a.querySelector('.thumbz > h2'));
    if (title.isEmpty) continue;
    final link = a.attributes['href'] ?? '';
    out.add(<String, dynamic>{
      'title': title,
      'id': _slug(link, 'anime'),
      'thumb': a.querySelector('.thumbz > img')?.attributes['src'] ?? '',
      'episode': _t(li.querySelector('.epz')),
      'day_updated': _t(li.querySelector('.epztipe')),
      'link': link,
    });
  }
  return out;
}

/// Cari anime lewat judul.
Future<List<dynamic>> otakuSearch(String q) async {
  final doc = await _fetch(
    '$kOtakudesuBase?s=${Uri.encodeQueryComponent(q)}&post_type=anime',
  );
  final out = <dynamic>[];
  for (final li in doc.querySelectorAll('.page ul > li')) {
    final a = li.querySelector('h2 > a');
    if (a == null) continue;
    final link = a.attributes['href'] ?? '';
    final id = _slug(link, 'anime');
    if (id.isEmpty) continue;
    out.add(<String, dynamic>{
      'title': _t(li.querySelector('h2')),
      'id': id,
      'thumb': li.querySelector('img')?.attributes['src'] ?? '',
      'link': link,
    });
  }
  return out;
}

const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'mei': 5, 'may': 5, 'jun': 6,
  'jul': 7, 'agu': 8, 'aug': 8, 'sep': 9, 'okt': 10, 'oct': 10, 'nov': 11,
  'des': 12, 'dec': 12,
};

// "28 Desember,2026" -> "28/12/2026". Kosong kalau tidak ada tanggal.
String _date(String s) {
  final re = RegExp(r'(\d{1,2})\s+([A-Za-z]{3,})\s*,?\s*(\d{4})');
  for (final m in re.allMatches(s)) {
    final month = _months[m.group(2)!.substring(0, 3).toLowerCase()];
    if (month == null) continue;
    return '${m.group(1)!.padLeft(2, '0')}/'
        '${'$month'.padLeft(2, '0')}/${m.group(3)}';
  }
  return '';
}

/// Daftar episode satu anime.
Future<List<Map<String, String>>> otakuEpisodes(String id) async {
  final doc = await _fetch('${kOtakudesuBase}anime/$id/');
  final seen = <String>{};
  final out = <Map<String, String>>[];
  for (final a in doc.querySelectorAll('.episodelist a')) {
    final href = a.attributes['href'] ?? '';
    final epId = _slug(href, 'episode');
    if (epId.isEmpty || !seen.add(epId)) continue;
    // tanggal upload ada di baris <li> yang sama, di luar link judul
    Element? li = a.parent;
    while (li != null && li.localName != 'li') {
      li = li.parent;
    }
    final date = li == null ? '' : _date(li.text.replaceFirst(a.text, ' '));
    out.add({'title': _t(a), 'id': epId, 'link': href, 'date': date});
  }
  return out;
}

/// Satu episode: judul, link stream (iframe), dan link download.
Future<Map<String, dynamic>> otakuEpisode(String epId) async {
  final doc = await _fetch('${kOtakudesuBase}episode/$epId/');
  return <String, dynamic>{
    'title': _t(doc.querySelector('.venutama > h1')),
    'stream_link':
        doc.querySelector('#embed_holder iframe')?.attributes['src'] ?? '',
    'download': _parseDownload(doc),
  };
}

Map<String, dynamic> _parseDownload(Document doc) {
  final out = <String, dynamic>{};
  final box = doc.querySelector('.download');
  if (box == null) return out;
  var n = 0;

  void add(String quality, String size, Iterable<Element> links) {
    final l = <Map<String, String>>[
      for (final a in links)
        if ((a.attributes['href'] ?? '').isNotEmpty)
          {'host': a.text.trim(), 'link': a.attributes['href']!},
    ];
    if (l.isEmpty) return;
    out['q${n++}'] = {'quality': quality, 'size': size, 'download_links': l};
  }

  for (final li in box.querySelectorAll('ul > li')) {
    add(_t(li.querySelector('strong')), _t(li.querySelector('i')),
        li.querySelectorAll('a'));
  }
  if (out.isNotEmpty) return out;

  // Cadangan kalau markup halamannya beda
  for (final b in box.querySelectorAll('.anime-box, .yondarkness-box')) {
    final titles = b.querySelectorAll('.anime-title, .yondarkness-title');
    final items = b.querySelectorAll('.anime-item, .yondarkness-item');
    for (var i = 0; i < titles.length && i < items.length; i++) {
      final tt = titles[i].text;
      final m = RegExp(r'\[([^\]]*)\][^\[]*\[([^\]]*)\]').firstMatch(tt);
      add(m?.group(1) ?? tt.trim(), m?.group(2) ?? '',
          items[i].querySelectorAll('a'));
    }
  }
  return out;
}
