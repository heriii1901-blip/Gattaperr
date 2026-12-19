import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../data/manga_models.dart';
import '../../data/media_models.dart';
import 'source.dart';

const _api = 'https://api.mangadex.org';

/// Header buat API dan gambar MangaDex: pakai User-Agent sendiri, JANGAN kirim Referer.
const Map<String, String> kMangaHeaders = {'User-Agent': 'Gattaper/1.0'};

const _rating = ['safe', 'suggestive'];
const _langs = ['id', 'en']; // bahasa chapter: Indonesia diutamakan, lalu Inggris

Future<Map<String, dynamic>> _get(
  String path, [
  Map<String, dynamic>? q,
]) async {
  final uri = Uri.parse('$_api$path').replace(queryParameters: q);
  final r = await http
      .get(uri, headers: kMangaHeaders)
      .timeout(const Duration(seconds: 15));
  if (r.statusCode != 200) throw Exception('MangaDex HTTP ${r.statusCode}');
  return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
}

// Ambil teks dari peta bahasa {"en": "...", "ja-ro": "..."}; urutan bahasa dari pref
String _pick(Object? m, [List<String> pref = const ['en']]) {
  if (m is! Map || m.isEmpty) return '';
  for (final k in pref) {
    final v = m[k];
    if (v != null && '$v'.trim().isNotEmpty) return '$v'.trim();
  }
  return '${m.values.first}'.trim();
}

String _status(Object? s) => switch ('$s') {
  'ongoing' => 'Berjalan',
  'completed' => 'Tamat',
  'hiatus' => 'Hiatus',
  'cancelled' => 'Dibatalkan',
  _ => '',
};

Manga _manga(Map d) {
  final a = (d['attributes'] as Map?) ?? const {};
  var file = '';
  for (final r in (d['relationships'] as List?) ?? const []) {
    if (r is Map && r['type'] == 'cover_art') {
      file = '${(r['attributes'] as Map?)?['fileName'] ?? ''}';
    }
  }
  final genres = <String>[];
  for (final t in (a['tags'] as List?) ?? const []) {
    if (t is! Map) continue;
    final n = _pick((t['attributes'] as Map?)?['name']);
    if (n.isNotEmpty) genres.add(n);
  }
  final title = _pick(a['title']);
  return Manga(
    id: '${d['id']}',
    title: title.isEmpty ? 'Tanpa judul' : title,
    cover: file.isEmpty
        ? ''
        : 'https://uploads.mangadex.org/covers/${d['id']}/$file.512.jpg',
    status: _status(a['status']),
    description: _pick(a['description'], const ['id', 'en']),
    genres: genres,
  );
}

Future<List<Manga>> mdSearch(String q, {int page = 0}) async {
  final j = await _get('/manga', {
    'title': q,
    'limit': '24',
    'offset': '${page * 24}',
    'includes[]': 'cover_art',
    'contentRating[]': _rating,
    'order[relevance]': 'desc',
  });
  return [
    for (final d in (j['data'] as List?) ?? const [])
      if (d is Map) _manga(d),
  ];
}

Future<Manga> mdDetail(String id) async {
  final j = await _get('/manga/$id', {'includes[]': 'cover_art'});
  return _manga(j['data'] as Map);
}

/// Semua chapter (urut lama -> baru). Kalau satu nomor ada di dua bahasa, yang Indonesia dipakai.
Future<List<MangaChapter>> mdChapters(String mangaId) async {
  final byKey = <String, MangaChapter>{};
  final order = <String>[];
  for (var off = 0; off < 5000; off += 500) {
    final j = await _get('/manga/$mangaId/feed', {
      'translatedLanguage[]': _langs,
      'contentRating[]': _rating,
      'order[chapter]': 'asc',
      'limit': '500',
      'offset': '$off',
    });
    for (final d in (j['data'] as List?) ?? const []) {
      if (d is! Map) continue;
      final a = (d['attributes'] as Map?) ?? const {};
      if (a['externalUrl'] != null) continue; // chapter resmi di situs lain, nggak ada halamannya
      if (a['pages'] == 0) continue;
      final c = MangaChapter(
        id: '${d['id']}',
        title: '${a['title'] ?? ''}'.trim(),
        number: '${a['chapter'] ?? ''}'.trim(),
        lang: '${a['translatedLanguage'] ?? ''}',
        at: DateTime.tryParse('${a['publishedAt'] ?? ''}'),
      );
      final key = c.number.isEmpty ? 'id:${c.id}' : c.number;
      final old = byKey[key];
      if (old == null) {
        byKey[key] = c;
        order.add(key);
      } else if (old.lang != 'id' && c.lang == 'id') {
        byKey[key] = c;
      }
    }
    final total = (j['total'] as num?)?.toInt() ?? 0;
    if (off + 500 >= total) break;
  }
  return [for (final k in order) byKey[k]!];
}

/// URL gambar tiap halaman satu chapter. saver = mode hemat kuota.
Future<List<String>> mdPages(String chapterId, {bool saver = false}) async {
  final j = await _get('/at-home/server/$chapterId');
  final c = (j['chapter'] as Map?) ?? const {};
  final files = ((saver ? c['dataSaver'] : c['data']) as List?) ?? const [];
  final dir = saver ? 'data-saver' : 'data';
  return [for (final f in files) '${j['baseUrl']}/$dir/${c['hash']}/$f'];
}

Future<List<SearchItem>> _searchItems(String q) async {
  final l = await mdSearch(q);
  return [
    for (final m in l)
      SearchItem(
        id: m.id,
        type: 'manga',
        title: m.title,
        cover: m.cover,
        sub: m.status,
        source: 'MangaDex',
      ),
  ];
}

const mangadex = Source('MangaDex', _searchItems);
