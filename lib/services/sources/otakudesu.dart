import '../../data/media_models.dart';
import 'anilist.dart';
import 'anime_indo_scraper.dart';
import 'animasu_scraper.dart';
import 'otakudesu_scraper.dart';

class OtakuStream {
  final String title;
  final String streamUrl;
  final Map<String, dynamic> download;

  /// Alamat situs asal, dikirim sebagai Referer supaya host video tidak kasih 403
  final String referer;
  const OtakuStream(
    this.title,
    this.streamUrl,
    this.download, [
    this.referer = '',
  ]);
}

/// Satu situs sumber tonton. Urutan di [_sites] = urutan dicoba.
class _Site {
  final String name;
  final String base;
  final Future<List<dynamic>> Function(String q) search;
  final Future<List<Map<String, String>>> Function(String id) episodes;
  final Future<Map<String, dynamic>> Function(String epId) episode;
  const _Site(this.name, this.base, this.search, this.episodes, this.episode);
}

/// Nambah situs cadangan = bikin scraper-nya, lalu tambah satu baris di sini.
final List<_Site> _sites = [
  _Site('Otakudesu', kOtakudesuBase, otakuSearch, otakuEpisodes, otakuEpisode),
  _Site('Animasu', kAnimasuBase, animasuSearch, animasuEpisodes, animasuEpisode),
  _Site('Anime-Indo', kAnimeIndoBase, animeIndoSearch, animeIndoEpisodes,
      animeIndoEpisode),
];

const _noise = {'episode', 'subtitle', 'indonesia', 'sub', 'indo', 'batch'};

Set<String> _words(String s) {
  final t = s
      .toLowerCase()
      .replaceAll('otomege', 'otome game')
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'ou|oo'), 'o')
      .replaceAll('uu', 'u')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty && !_noise.contains(w) && int.tryParse(w) == null);
  return t.toSet();
}

// Kemiripan judul (Jaccard): makin sedikit kata nyasar, makin tinggi skornya
double _score(String want, String got) {
  final w = _words(want);
  final g = _words(got);
  if (w.isEmpty || g.isEmpty) return 0;
  return w.intersection(g).length / w.union(g).length;
}

// Judul berhuruf Jepang tidak berguna buat dicari di situs Indonesia
final _cjk = RegExp(r'[\u3000-\u9fff\uff00-\uffef]');

// Ejaan AniList yang beda dengan situs (tambah pasangan lain di sini kalau nemu)
String _fix(String s) => s.replaceAllMapped(
      RegExp('otomege', caseSensitive: false),
      (_) => 'Otome Game',
    );

// Beberapa variasi kata kunci dari satu judul, karena pencarian situs itu literal
List<String> _variants(String t) {
  final out = <String>[];
  void add(String s) {
    final v = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (v.length >= 3 && !out.contains(v)) out.add(v);
  }

  final fixed = _fix(t);
  add(fixed);
  add(t);
  if (fixed.contains(':')) add(fixed.split(':').first);
  final w = fixed.split(RegExp(r'\s+'));
  if (w.length > 4) {
    add(w.take(4).join(' ')); // 4 kata pertama
    add(w.skip(1).join(' ')); // tanpa kata pertama
  }
  return out;
}

Future<String> _findAnimeId(AnimeDetailData a, _Site site) async {
  // Romaji dulu, lalu sinonim, judul Inggris paling akhir
  final titles = <String>{
    for (final t in [a.title, ...a.synonyms, a.altTitle])
      if (t.trim().isNotEmpty && !_cjk.hasMatch(t)) t.trim(),
  }.toList();
  final queries = <String>[];
  for (final t in titles) {
    for (final q in _variants(t)) {
      if (!queries.contains(q)) queries.add(q);
    }
  }
  String? bestId;
  var bestTitle = '';
  var best = 0.0;
  var tried = 0;
  var gotAny = false;
  for (final q in queries.take(10)) {
    tried++;
    final res = await site.search(q);
    if (res.isNotEmpty) gotAny = true;
    for (final r in res) {
      final got = '${r['title']}';
      for (final t in titles) {
        final s = _score(t, got);
        if (s > best) {
          best = s;
          bestId = '${r['id']}';
          bestTitle = got;
        }
      }
    }
    if (best >= 0.6) break;
  }
  if (bestId == null || best < 0.4) {
    throw Exception(
      gotAny
          ? 'Ada hasil tapi judulnya beda jauh (terdekat "$bestTitle", cocok ${(best * 100).round()}%)'
          : 'Pencarian kosong, dicoba $tried kata kunci (contoh: "${queries.isEmpty ? '' : queries.first}")',
    );
  }
  return bestId;
}

// Nomor episode dari judul ("Episode 12") atau dari id ("...-episode-12"),
// atau judul yang isinya angka saja ("12").
int? _epNo(Map<String, String> e) {
  final m = RegExp(r'episode\s*(\d+)', caseSensitive: false)
          .firstMatch(e['title'] ?? '') ??
      RegExp(r'episode-(\d+)', caseSensitive: false).firstMatch(e['id'] ?? '');
  if (m != null) return int.parse(m.group(1)!);
  return int.tryParse((e['title'] ?? '').trim());
}

Future<OtakuStream> _streamFrom(
  _Site site,
  AnimeDetailData a,
  int epNo,
) async {
  final id = await _findAnimeId(a, site);
  final list = await site.episodes(id);
  if (list.isEmpty) {
    throw Exception('Daftar episode kosong di ${site.name}');
  }
  String? epId;
  for (final e in list) {
    if (_epNo(e) == epNo) {
      epId = e['id'];
      break;
    }
  }
  if (epId == null) throw Exception('Episode $epNo belum ada di ${site.name}');
  final ep = await site.episode(epId);
  final link = ep['stream_link'];
  if (link is! String || link.isEmpty) {
    throw Exception('Link tonton episode $epNo kosong di ${site.name}');
  }
  return OtakuStream(
    '${ep['title']}',
    link,
    Map<String, dynamic>.from((ep['download'] as Map?) ?? {}),
    site.base,
  );
}

String _msg(Object e) => e.toString().replaceFirst('Exception: ', '');

/// Cari anime dari detail AniList, cocokin nomor episode, balikin link tonton.
/// Coba Otakudesu dulu; kalau gagal pindah ke Animasu, lalu Anime-Indo.
Future<OtakuStream> otakudesuStream(AnimeDetailData a, int epNo) async {
  final errors = <String>[];
  for (final site in _sites) {
    try {
      return await _streamFrom(site, a, epNo);
    } catch (e) {
      errors.add('${site.name}: ${_msg(e)}');
    }
  }
  throw Exception(
    'Episode $epNo tidak ketemu di semua sumber\n${errors.join('\n')}',
  );
}

/// Satu anime di daftar "baru update" Otakudesu.
class OtakuLatest {
  final String title;
  final String thumb;
  final String episode;
  final String day;
  const OtakuLatest({
    required this.title,
    required this.thumb,
    required this.episode,
    required this.day,
  });
}

/// Anime yang lagi tayang dan baru update di Otakudesu (dari scraper /home).
Future<List<OtakuLatest>> otakudesuLatest() async {
  final l = await otakuHome();
  return [
    for (final e in l)
      if (e is Map && '${e['title']}'.trim().isNotEmpty)
        OtakuLatest(
          title: '${e['title']}'.trim(),
          thumb: '${e['thumb'] ?? ''}'.trim(),
          episode: '${e['episode'] ?? ''}'
              .trim()
              .replaceFirst(RegExp('episode', caseSensitive: false), 'Ep'),
          day: '${e['day_updated'] ?? ''}'.trim(),
        ),
  ];
}

/// Cocokin judul Otakudesu ke id AniList (biar bisa dibuka di halaman detail).
Future<int?> otakudesuToAid(String title) async {
  final r = await anilistSearch(title);
  if (r.isEmpty) return null;
  SearchItem? best;
  var bs = -1.0;
  for (final it in r) {
    final s = _score(title, it.title);
    if (s > bs) {
      bs = s;
      best = it;
    }
  }
  return best?.aid;
}
