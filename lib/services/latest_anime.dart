import '../data/media_models.dart';
import 'sources/anime_indo_scraper.dart';
import 'sources/animasu_scraper.dart';
import 'sources/otakudesu_scraper.dart';

/// Buang embel-embel ("Episode 5", "Subtitle Indonesia") dari judul situs.
String cleanAnimeTitle(String t) => t
    .replaceAll(
      RegExp(r'\b(episode|eps?)\b\.?\s*\d+.*$', caseSensitive: false),
      '',
    )
    .replaceAll(
      RegExp(r'\b(subtitle indonesia|sub indo)\b', caseSensitive: false),
      '',
    )
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String _key(String t) =>
    cleanAnimeTitle(t).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

Future<List<dynamic>> _safe(Future<List<dynamic>> Function() f) async {
  try {
    return await f();
  } catch (_) {
    return const [];
  }
}

/// Update terbaru dari semua sumber. Judul dobel: yang dipakai dari Otakudesu.
Future<List<SearchItem>> latestAnime() async {
  final all = await Future.wait([
    _safe(otakuHome),
    _safe(animasuHome),
    _safe(animeIndoHome),
  ]);
  const names = ['Otakudesu', 'Animasu', 'Anime-Indo'];
  final seen = <String>{};
  final out = <SearchItem>[];
  for (var i = 0; i < all.length; i++) {
    for (final m in all[i]) {
      final title = cleanAnimeTitle('${m['title']}');
      final key = _key(title);
      if (key.isEmpty || !seen.add(key)) continue;
      out.add(
        SearchItem(
          id: 'latest:${names[i]}:$key',
          type: 'anime',
          title: title,
          cover: '${m['thumb']}',
          sub: names[i],
          source: names[i],
        ),
      );
    }
  }
  if (out.isEmpty) throw Exception('Semua sumber gagal');
  return out;
}
