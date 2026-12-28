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
    synonyms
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
    synonyms:
        ((m['synonyms'] as List?) ?? const []).map((e) => '$e').toList(),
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

// Genre resmi AniList; sisanya dikirim sebagai tag.
const _aniGenres = {
  'Action', 'Adventure', 'Comedy', 'Drama', 'Ecchi', 'Fantasy', 'Horror',
  'Mahou Shoujo', 'Mecha', 'Music', 'Mystery', 'Psychological', 'Romance',
  'Sci-Fi', 'Slice of Life', 'Sports', 'Supernatural', 'Thriller',
};

Map<String, List<String>>? _filterCache;

/// Genre + tag AniList (non-dewasa), dikelompokkan. Di-cache sampai app ditutup.
Future<Map<String, List<String>>> anilistFilterSections() async {
  final c = _filterCache;
  if (c != null) return c;
  final d = await _gql(
    r'query { MediaTagCollection { name category isAdult } }',
    const {},
  );
  final secs = <String, List<String>>{
    'Genre': _aniGenres.toList()..sort(),
    'Demografis': [],
    'Tema': [],
    'Latar': [],
    'Karakter': [],
    'Format': [],
  };
  for (final t in (d['MediaTagCollection'] as List?) ?? const []) {
    if (t is! Map || t['isAdult'] == true) continue;
    final cat = '${t['category']}';
    final sec = cat == 'Demographic'
        ? 'Demografis'
        : cat.startsWith('Setting')
        ? 'Latar'
        : cat.startsWith('Cast')
        ? 'Karakter'
        : cat == 'Technical'
        ? 'Format'
        : 'Tema';
    secs[sec]!.add('${t['name']}');
  }
  for (final l in secs.values) {
    l.sort();
  }
  secs.removeWhere((_, v) => v.isEmpty);
  return _filterCache = secs;
}

const _findQuery = r'''
query ($q: String, $genres: [String], $tags: [String], $sort: [MediaSort], $p: Int, $n: Int) {
  Page(page: $p, perPage: $n) {
    media(search: $q, genre_in: $genres, tag_in: $tags, type: ANIME, isAdult: false, sort: $sort) {
      id idMal
      title { romaji english }
      coverImage { large }
      format seasonYear
    }
  }
}''';

/// Jumlah hasil per halaman di pencarian filter (AniList maksimal 50).
const kFindPage = 50;

/// Cari anime lewat judul dan/atau genre, dengan urutan pilihan.
/// sort: match | popular | score | newest. page mulai dari 1.
Future<List<SearchItem>> anilistFind(
  String q, {
  List<String> genres = const [],
  String sort = 'match',
  int page = 1,
}) async {
  final hasQ = q.trim().isNotEmpty;
  const sorts = {
    'popular': 'POPULARITY_DESC',
    'score': 'SCORE_DESC',
    'newest': 'START_DATE_DESC',
  };
  final s = sorts[sort] ?? (hasQ ? 'SEARCH_MATCH' : 'POPULARITY_DESC');
  final gs = genres.where(_aniGenres.contains).toList();
  final tg = genres.where((x) => !_aniGenres.contains(x)).toList();
  final d = await _gql(_findQuery, {
    'q': hasQ ? q.trim() : null,
    'genres': gs.isEmpty ? null : gs,
    'tags': tg.isEmpty ? null : tg,
    'sort': [s],
    'p': page,
    'n': kFindPage,
  });
  final media = (d['Page']['media'] as List).cast<Map<String, dynamic>>();
  return _findItems(media);
}

List<SearchItem> _findItems(List<Map<String, dynamic>> media) =>
    media.map((m) {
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

const _airingQuery = r'''
query ($p: Int, $n: Int) {
  Page(page: $p, perPage: $n) {
    media(type: ANIME, status: RELEASING, isAdult: false, sort: [TRENDING_DESC, POPULARITY_DESC]) {
      id idMal
      title { romaji english }
      coverImage { large }
      format seasonYear
    }
  }
}''';

/// Anime yang lagi tayang (urut yang lagi ramai), 50 per halaman. page mulai dari 1.
/// Ini isi menu Cari > Anime sebelum ngetik.
Future<List<SearchItem>> anilistAiring({int page = 1}) async {
  final d = await _gql(_airingQuery, {'p': page, 'n': kFindPage});
  final media = (d['Page']['media'] as List).cast<Map<String, dynamic>>();
  return _findItems(media);
}

const _recentQuery = r'''
query ($p: Int, $from: Int, $to: Int) {
  Page(page: $p, perPage: 50) {
    airingSchedules(airingAt_greater: $from, airingAt_lesser: $to, sort: TIME_DESC) {
      episode
      media {
        id isAdult countryOfOrigin format
        title { romaji english }
        coverImage { large }
        startDate { year month }
      }
    }
  }
}''';

/// Episode yang tayang 14 hari terakhir. Anime yang mulai tayang lebih dari
/// setahun lalu (One Piece, Conan, dsb.) tidak ikut.
Future<List<SearchItem>> anilistRecent() async {
  final now = DateTime.now();
  final to = now.millisecondsSinceEpoch ~/ 1000;
  final from = to - 14 * 24 * 60 * 60;
  final minStart = (now.year - 1) * 12 + now.month;
  final seen = <int>{};
  final out = <SearchItem>[];
  for (var p = 1; p <= 4 && out.length < 48; p++) {
    final d = await _gql(_recentQuery, {'p': p, 'from': from, 'to': to});
    final list = (d['Page']['airingSchedules'] as List?) ?? const [];
    for (final x in list) {
      final m = x['media'] as Map<String, dynamic>?;
      if (m == null || m['isAdult'] == true) continue;
      if (m['countryOfOrigin'] != 'JP') continue;
      if (!const {'TV', 'TV_SHORT', 'ONA'}.contains(m['format'])) continue;
      final start = m['startDate'] as Map?;
      final y = (start?['year'] as num?)?.toInt();
      final mo = (start?['month'] as num?)?.toInt() ?? 1;
      if (y == null || y * 12 + mo < minStart) continue;
      final id = (m['id'] as num).toInt();
      if (!seen.add(id)) continue;
      final t = m['title'] as Map<String, dynamic>;
      out.add(
        SearchItem(
          id: 'anilist:$id',
          aid: id,
          type: 'anime',
          title: _pick(t['romaji'], t['english']),
          cover: _s(m['coverImage']?['large']),
          sub: 'Eps ${x['episode']}',
          source: 'AniList',
          ratio: 2 / 3,
        ),
      );
    }
    if (list.length < 50) break;
  }
  return out.take(48).toList();
}
