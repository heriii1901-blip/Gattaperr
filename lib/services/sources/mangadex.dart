import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../data/manga_models.dart';
import '../../data/media_models.dart';
import 'source.dart';

const _api = 'https://api.mangadex.org';

/// Jumlah hasil per halaman di pencarian filter manga.
const kMdFindPage = 50;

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
  final authors = <String>{};
  final artists = <String>{};
  for (final r in (d['relationships'] as List?) ?? const []) {
    if (r is! Map) continue;
    final at = (r['attributes'] as Map?) ?? const {};
    if (r['type'] == 'cover_art') {
      file = '${at['fileName'] ?? ''}';
    } else if (r['type'] == 'author' && '${at['name'] ?? ''}'.isNotEmpty) {
      authors.add('${at['name']}');
    } else if (r['type'] == 'artist' && '${at['name'] ?? ''}'.isNotEmpty) {
      artists.add('${at['name']}');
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
    author: authors.join(', '),
    artist: artists.join(', '),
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
  final j = await _get('/manga/$id', {
    'includes[]': ['cover_art', 'author', 'artist'],
  });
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

Map<String, String>? _tagIds; // nama tag -> id MangaDex
Map<String, List<String>>? _tagSections;

const _origin = {
  'Manga': ['ja'],
  'Manhwa': ['ko'],
  'Manhua': ['zh', 'zh-hk'],
};

Future<void> _loadTags() async {
  if (_tagIds != null) return;
  final j = await _get('/manga/tag');
  final ids = <String, String>{};
  final secs = <String, List<String>>{'Genre': [], 'Tema': [], 'Format': []};
  for (final d in (j['data'] as List?) ?? const []) {
    if (d is! Map) continue;
    final a = (d['attributes'] as Map?) ?? const {};
    final name = _pick(a['name']);
    final sec = switch ('${a['group']}') {
      'genre' => 'Genre',
      'theme' => 'Tema',
      'format' => 'Format',
      _ => '',
    };
    if (name.isEmpty || sec.isEmpty) continue;
    ids[name] = '${d['id']}';
    secs[sec]!.add(name);
  }
  for (final l in secs.values) {
    l.sort();
  }
  _tagIds = ids;
  _tagSections = secs;
}

/// Isi lembar filter manga: Jenis (Manga/Manhwa/Manhua) + genre, tema, format.
Future<Map<String, List<String>>> mdFilterSections() async {
  await _loadTags();
  return {
    'Jenis': const ['Manga', 'Manhwa', 'Manhua'],
    ..._tagSections!,
  };
}

/// Cari manga lewat judul dan/atau genre/jenis. sort: match | popular | score | newest
Future<List<SearchItem>> mdFind(
  String q, {
  List<String> tags = const [],
  String sort = 'match',
  int offset = 0,
}) async {
  await _loadTags();
  final ids = [
    for (final t in tags)
      if (_tagIds![t] != null) _tagIds![t]!,
  ];
  final langs = [for (final t in tags) ...?_origin[t]];
  final hasQ = q.trim().isNotEmpty;
  final order = switch (sort) {
    'popular' => 'order[followedCount]',
    'score' => 'order[rating]',
    'newest' => 'order[latestUploadedChapter]',
    _ => hasQ ? 'order[relevance]' : 'order[followedCount]',
  };
  final params = <String, dynamic>{
    'limit': '24',
    'includes[]': 'cover_art',
    'contentRating[]': _rating,
  };
  params['limit'] = '$kMdFindPage';
  params['offset'] = '$offset';
  if (hasQ) params['title'] = q.trim();
  if (ids.isNotEmpty) params['includedTags[]'] = ids;
  if (langs.isNotEmpty) params['originalLanguage[]'] = langs;
  params[order] = 'desc';
  // "Terbaru": cuma yang punya chapter Indonesia/Inggris, biar bisa dibaca
  if (sort == 'newest') params['availableTranslatedLanguage[]'] = _langs;
  final j = await _get('/manga', params);
  return [
    for (final d in (j['data'] as List?) ?? const [])
      if (d is Map)
        SearchItem(
          id: _manga(d).id,
          type: 'manga',
          title: _manga(d).title,
          cover: _manga(d).cover,
          sub: _manga(d).status,
          source: 'MangaDex',
        ),
  ];
}

/// Judul yang dapat chapter baru (Indonesia/Inggris) dalam 7 hari terakhir.
/// Yang paling baru update di atas, tidak dobel.
Future<List<SearchItem>> mdRecent() async {
  final since = DateTime.now()
      .toUtc()
      .subtract(const Duration(days: 7))
      .toIso8601String()
      .split('.')
      .first;
  final ids = <String>[];
  final seen = <String>{};
  for (var off = 0; off < 500 && ids.length < 100; off += 100) {
    final j = await _get('/chapter', {
      'translatedLanguage[]': _langs,
      'contentRating[]': _rating,
      'createdAtSince': since,
      'order[createdAt]': 'desc',
      'limit': '100',
      'offset': '$off',
    });
    final data = (j['data'] as List?) ?? const [];
    for (final c in data) {
      for (final r in (c['relationships'] as List?) ?? const []) {
        if (r['type'] == 'manga' && seen.add('${r['id']}')) {
          ids.add('${r['id']}');
        }
      }
    }
    if (data.length < 100) break;
  }
  if (ids.isEmpty) return const [];
  final top = ids.take(100).toList();
  final j = await _get('/manga', {
    'ids[]': top,
    'includes[]': 'cover_art',
    'contentRating[]': _rating,
    'limit': '100',
  });
  final by = <String, Manga>{
    for (final d in (j['data'] as List?) ?? const [])
      if (d is Map) '${d['id']}': _manga(d),
  };
  return [
    for (final id in top)
      if (by[id] != null)
        SearchItem(
          id: id,
          type: 'manga',
          title: by[id]!.title,
          cover: by[id]!.cover,
          sub: by[id]!.status,
          source: 'MangaDex',
        ),
  ];
}
