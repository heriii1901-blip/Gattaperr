import '../data/media_models.dart';
import 'sources/anilist.dart';
import 'sources/anime_indo_scraper.dart';
import 'sources/animasu_scraper.dart';
import 'sources/otakudesu_scraper.dart';

const _limit = 100;
const _maxPages = 10;

typedef _Raw = ({String key, String title, String cover, String ep});

List<SearchItem>? _cache;
DateTime _cacheAt = DateTime(2000);

final _epRe = RegExp(r'\b(?:episode|eps?)\.?\s*(\d+)', caseSensitive: false);

String _clean(String t) => t
    .replaceAll(RegExp(r'\b(episode|eps?)\.?\s*\d+.*$', caseSensitive: false), '')
    .replaceAll(
        RegExp(r'\(?\b(subtitle indonesia|sub indo)\b\)?', caseSensitive: false), '')
    .trim();

// Link menu situs yang ikut terbaca sebagai anime.
final _menuRe = RegExp(
    r'\b(anime|genre|movie|donghua)\s*list\b|\bjadwal\s+rilis\b|^(anime\s+movie?|genre|jadwal)$',
    caseSensitive: false);

// Kunci pembanding judul. Nomor season tetap dipertahankan.
String _key(String t) => t
    .toLowerCase()
    .replaceAllMapped(
        RegExp(r'(\d+)\s*(st|nd|rd|th)\s+season'), (m) => 's${m[1]}')
    .replaceAllMapped(RegExp(r'season\s*(\d+)'), (m) => 's${m[1]}')
    .replaceAll(RegExp(r'[^a-z0-9]'), '');

Future<List<_Raw>> _collect(Future<List<dynamic>> Function(int page) fetch) async {
  final out = <_Raw>[];
  final seen = <String>{};
  for (var p = 1; p <= _maxPages && out.length < _limit; p++) {
    try {
      var added = 0;
      for (final m in await fetch(p)) {
        final raw = '${m['title']}';
        final title = _clean(raw);
        final key = _key(title);
        if (key.isEmpty || _menuRe.hasMatch(title) || !seen.add(key)) continue;
        final ep = _epRe.firstMatch('${m['episode'] ?? raw}')?.group(1) ?? '';
        out.add((key: key, title: title, cover: '${m['thumb'] ?? ''}', ep: ep));
        added++;
      }
      if (added == 0) break;
    } catch (_) {
      break; // web ini gagal, pakai yang sudah didapat
    }
  }
  return out.take(_limit).toList();
}

/// Terbaru gabungan 3 web. Urutan prioritas: Otakudesu, Animasu, Anime-Indo.
Future<List<SearchItem>> latestAnime() async {
  final hit = _cache;
  if (hit != null && DateTime.now().difference(_cacheAt).inMinutes < 3) {
    return hit;
  }

  const names = ['Otakudesu', 'Animasu', 'Anime-Indo'];
  final lists = await Future.wait([
    _collect((p) => otakuHome(p)),
    _collect((p) => animasuHome(p)),
    _collect((p) => animeIndoHome(p)),
  ]);

  final items = <String, SearchItem>{};
  final rank = <String, int>{};
  for (var s = 0; s < lists.length; s++) {
    for (var i = 0; i < lists[s].length; i++) {
      final r = lists[s][i];
      // posisi di web dipakai sebagai perkiraan kebaruan
      final score = i * 3 + s;
      if (score < (rank[r.key] ?? 1 << 30)) rank[r.key] = score;
      items.putIfAbsent(
        r.key,
        () => SearchItem(
          id: 'site:${r.key}',
          type: 'anime',
          title: r.title,
          cover: r.cover,
          sub: r.ep.isEmpty ? '' : 'Eps ${r.ep}',
          source: names[s],
          ratio: 2 / 3,
        ),
      );
    }
  }

  if (items.isEmpty) return anilistRecent(); // semua web gagal

  final keys = items.keys.toList()..sort((a, b) => rank[a]!.compareTo(rank[b]!));
  _cacheAt = DateTime.now();
  return _cache = [for (final k in keys.take(_limit)) items[k]!];
}
