import '../../../data/manga_models.dart';
import '../../../data/media_models.dart';
import 'site.dart';

/// Shinigami: pakai API JSON resmi situsnya (diport dari ekstensi Keiyoushi).
/// Kalau domain ganti, ubah `base` (halaman web) dan `_api`.
class Shinigami extends MangaSite {
  const Shinigami();

  @override
  String get key => 'shinigami';
  @override
  String get name => 'Shinigami';
  @override
  String get defaultBase => 'https://s1.shinigami.mx';
  
  static const _api = 'https://api.shinigami.io';
  static const _h = {'Accept': 'application/json', 'DNT': '1', 'Sec-GPC': '1'};

  String _cover(Map m) {
    final a = '${m['cover_image_url'] ?? ''}'.trim();
    if (a.isNotEmpty) return a;
    return '${m['cover_portrait_url'] ?? ''}'.trim();
  }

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
    final p = <String, String>{'offset': '0', 'limit': '30'};
    if (q.trim().isNotEmpty) {
      p['q'] = q.trim();
    } else {
      p['sort'] = sort == 'latest' ? 'latest' : 'popularity';
    }
    if (picked.isNotEmpty) p['genre'] = picked.join(',');
    final u = Uri.parse('$_api/v1/manga/list').replace(queryParameters: p);
    final j = await getJsonBody(u.toString(), headers: _h) as Map;
    return [
      for (final d in (j['data'] as List? ?? const []))
        if (d is Map) card('${d['manga_id']}', '${d['title']}', _cover(d)),
    ];
  }

  @override
  Future<Map<String, String>> genreMap() async {
    final j = await getJsonBody(
      '$_api/v1/taxonomy/list?type=genre&limit=100&offset=0',
      headers: _h,
    ) as Map;
    return {
      for (final t in (j['data'] as List? ?? const []))
        if (t is Map) '${t['name']}': '${t['slug']}',
    };
  }

  @override
  Future<Manga> detail(String raw) async {
    final j =
        await getJsonBody('$_api/v1/manga/detail/$raw', headers: _h) as Map;
    final d = (j['data'] as Map?) ?? const {};
    final tax = (d['taxonomy'] as Map?) ?? const {};
    List<String> names(String k) => [
      for (final t in (tax[k] as List? ?? const []))
        if (t is Map) '${t['name']}',
    ];
    final alt = '${d['alternative_title'] ?? ''}'
        .split('|')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    var desc = '${d['description'] ?? ''}'.trim();
    if (alt.isNotEmpty) desc = '$desc\n\nJudul lain: ${alt.join(', ')}'.trim();
    return Manga(
      id: gid(raw),
      title: '${d['title'] ?? 'Tanpa judul'}',
      cover: _cover(d),
      status: switch (d['status']) {
        1 => 'Berjalan',
        2 => 'Tamat',
        3 => 'Hiatus',
        _ => '',
      },
      description: desc,
      author: names('Author').join(', '),
      artist: names('Artist').join(', '),
      genres: [...names('Genre'), ...names('Format')],
    );
  }

  @override
  Future<List<MangaChapter>> chapters(String raw) async {
    final out = <MangaChapter>[];
    String? cursor;
    for (var i = 0; i < 60; i++) {
      final qs = cursor == null
          ? ''
          : '?cursor=${Uri.encodeQueryComponent(cursor)}';
      final j = await getJsonBody(
        '$_api/v1/chapter/$raw/list$qs',
        headers: _h,
      ) as Map;
      for (final d in (j['data'] as List? ?? const [])) {
        if (d is! Map) continue;
        final n = (d['chapter_number'] as num?)?.toDouble();
        final numStr = n == null
            ? ''
            : (n == n.truncateToDouble() ? '${n.toInt()}' : '$n');
        out.add(
          MangaChapter(
            id: gid('${d['chapter_id']}'),
            title: '${d['chapter_title'] ?? ''}'.trim(),
            number: numStr,
            lang: 'id',
            at: DateTime.tryParse('${d['release_date'] ?? ''}'),
          ),
        );
      }
      final meta = (j['meta'] as Map?) ?? const {};
      cursor = (meta['next_cursor'] as String?)?.trim();
      if (meta['has_next'] != true || cursor == null || cursor.isEmpty) break;
    }
    return oldToNew(out);
  }

  @override
  Future<List<String>> pages(String rawChapter) async {
    final j = await getJsonBody(
      '$_api/v1/chapter/detail/$rawChapter',
      headers: _h,
    ) as Map;
    final d = (j['data'] as Map?) ?? const {};
    final ch = (d['chapter'] as Map?) ?? const {};
    final baseUrl = '${d['base_url'] ?? ''}';
    final path = '${ch['path'] ?? ''}';
    return [
      for (final f in (ch['data'] as List? ?? const [])) '$baseUrl$path$f',
    ];
  }

  @override
  String webUrl(String raw) => '$base/series/$raw';

  @override
  Map<String, String> imageHeaders() => const {
    'User-Agent': kBrowserUA,
    'DNT': '1',
    'Sec-GPC': '1',
  };
}
