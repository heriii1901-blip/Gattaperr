import 'dart:convert';

import '../../data/media_models.dart';
import '../http.dart';
import 'source.dart';

const _endpoint = 'https://graphql.anilist.co';

Future<Map<String, dynamic>> _gql(
  String query,
  Map<String, dynamic> variables,
) async {
  final res = await getJson(
    _endpoint,
    method: 'POST',
    headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
    body: jsonEncode({'query': query, 'variables': variables}),
  );
  final errs = res['errors'];
  if (errs is List && errs.isNotEmpty) {
    throw Exception(errs[0]['message'] ?? 'AniList error');
  }
  return Map<String, dynamic>.from(res['data'] as Map);
}

const _format = {
  'TV': 'TV',
  'TV_SHORT': 'TV Short',
  'MOVIE': 'Movie',
  'SPECIAL': 'Special',
  'OVA': 'OVA',
  'ONA': 'ONA',
  'MUSIC': 'Musik',
};

const _sourceName = {
  'ORIGINAL': 'Original',
  'MANGA': 'Manga',
  'LIGHT_NOVEL': 'Light novel',
  'VISUAL_NOVEL': 'Visual novel',
  'VIDEO_GAME': 'Game',
  'GAME': 'Game',
  'OTHER': 'Lainnya',
  'NOVEL': 'Novel',
  'DOUJINSHI': 'Doujinshi',
  'ANIME': 'Anime',
  'WEB_NOVEL': 'Web novel',
  'LIVE_ACTION': 'Live action',
  'COMIC': 'Komik',
  'MULTIMEDIA_PROJECT': 'Proyek multimedia',
  'PICTURE_BOOK': 'Buku bergambar',
};

const _status = {
  'FINISHED': 'Selesai',
  'RELEASING': 'Sedang tayang',
  'NOT_YET_RELEASED': 'Belum tayang',
  'CANCELLED': 'Dibatalkan',
  'HIATUS': 'Hiatus',
};

String _s(dynamic v) => v is String ? v : '';

String _pick(dynamic a, dynamic b) => _s(a).isNotEmpty ? _s(a) : _s(b);

// Deskripsi AniList berisi tag HTML (<br>, <i>, dll). Dibersihkan jadi teks biasa.
String _toText(String? html) {
  if (html == null) return '';
  var s = html.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  s = s.replaceAll(RegExp(r'<[^>]+>'), '');
  s = s
      .replaceAll('&quot;', '"')
      .replaceAll('&#039;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&');
  return s.trim();
}

const _searchQuery = r'''
query ($q: String, $n: Int) {
  Page(perPage: $n) {
    media(search: $q, type: ANIME, isAdult: false, sort: SEARCH_MATCH) {
      id idMal
      title { romaji english }
      coverImage { large }
      format seasonYear
    }
  }
}''';

const _detailQuery = r'''
query ($id: Int) {
  Media(id: $id, type: ANIME) {
    id idMal
    title { romaji english native }
    coverImage { extraLarge large }
    description(asHtml: false)
    genres format status episodes season seasonYear source averageScore
    studios(isMain: true) { nodes { name } }
    nextAiringEpisode { episode airingAt }
    externalLinks { site url type }
  }
}''';

Future<List<SearchItem>> anilistSearch(String q) async {
  final d = await _gql(_searchQuery, {'q': q, 'n': 24});
  final media = (d['Page']['media'] as List).cast<Map<String, dynamic>>();
  return media.map((m) {
    final t = m['title'] as Map<String, dynamic>;
    final fmt = _format[m['format']];
    final year = m['seasonYear'];
    return SearchItem(
      id: 'anilist:${m['id']}',
      aid: (m['id'] as num).toInt(),
      type: 'anime',
      title: _pick(t['romaji'], t['english']),
      cover: _s(m['coverImage']?['large']),
      sub: [if (fmt != null) fmt, if (year != null) '$year'].join(' • '),
      source: 'AniList',
      ratio: 2 / 3,
    );
  }).toList();
}

Future<AnimeDetailData> anilistDetail(int id) async {
  final d = await _gql(_detailQuery, {'id': id});
  final m = d['Media'] as Map<String, dynamic>;
  final t = m['title'] as Map<String, dynamic>;
  final romaji = _s(t['romaji']);
  final english = _s(t['english']);
  final alt = english.isNotEmpty && english != romaji
      ? english
      : _s(t['native']);

  final studios = ((m['studios']?['nodes'] as List?) ?? const [])
      .map((e) => _s(e['name']))
      .where((e) => e.isNotEmpty)
      .toList();

  final streams = ((m['externalLinks'] as List?) ?? const [])
      .where((l) => l['type'] == 'STREAMING')
      .map((l) => StreamLink(_s(l['site']), _s(l['url'])))
      .toList();

  final nx = m['nextAiringEpisode'];

  return AnimeDetailData(
    aid: (m['id'] as num).toInt(),
    malId: (m['idMal'] as num?)?.toInt(),
    title: _pick(t['romaji'], t['english']),
    altTitle: alt,
    cover: _pick(m['coverImage']?['extraLarge'], m['coverImage']?['large']),
    description: _toText(m['description'] as String?),
    genres: ((m['genres'] as List?) ?? const []).map((e) => '$e').toList(),
    studios: studios,
    source: _sourceName[m['source']] ?? '',
    status: _status[m['status']] ?? '',
    format: _format[m['format']] ?? '',
    year: (m['seasonYear'] as num?)?.toInt(),
    episodes: (m['episodes'] as num?)?.toInt(),
    score: (m['averageScore'] as num?)?.toInt(),
    nextEp: nx is Map
        ? NextEp(
            (nx['episode'] as num).toInt(),
            (nx['airingAt'] as num).toInt(),
          )
        : null,
    streams: streams,
  );
}

const anilist = Source('AniList', anilistSearch);

const _findQuery = r'''
query ($q: String, $genres: [String], $sort: [MediaSort], $n: Int) {
  Page(perPage: $n) {
    media(search: $q, genre_in: $genres, type: ANIME, isAdult: false, sort: $sort) {
      id idMal
      title { romaji english }
      coverImage { large }
      format seasonYear
    }
  }
}''';

/// Cari anime lewat judul dan/atau genre, dengan urutan pilihan.
/// sort: match | popular | score | newest
Future<List<SearchItem>> anilistFind(
  String q, {
  List<String> genres = const [],
  String sort = 'match',
}) async {
  final hasQ = q.trim().isNotEmpty;
  const sorts = {
    'popular': 'POPULARITY_DESC',
    'score': 'SCORE_DESC',
    'newest': 'START_DATE_DESC',
  };
  final s = sorts[sort] ?? (hasQ ? 'SEARCH_MATCH' : 'POPULARITY_DESC');
  final d = await _gql(_findQuery, {
    'q': hasQ ? q.trim() : null,
    'genres': genres.isEmpty ? null : genres,
    'sort': [s],
    'n': 24,
  });
  final media = (d['Page']['media'] as List).cast<Map<String, dynamic>>();
  return media.map((m) {
    final t = m['title'] as Map<String, dynamic>;
    final fmt = _format[m['format']];
    final year = m['seasonYear'];
    return SearchItem(
      id: 'anilist:${m['id']}',
      aid: (m['id'] as num).toInt(),
      type: 'anime',
      title: _pick(t['romaji'], t['english']),
      cover: _s(m['coverImage']?['large']),
      sub: [if (fmt != null) fmt, if (year != null) '$year'].join(' • '),
      source: 'AniList',
      ratio: 2 / 3,
    );
  }).toList();
}
