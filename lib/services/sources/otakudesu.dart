import '../../data/media_models.dart';
import '../http.dart';
import 'anilist.dart';

/// Alamat backend scraper. Tes di Windows: localhost.
/// Nanti kalau sudah di-deploy ke Vercel, ganti ke https://NAMA-PROYEK.vercel.app/api
const String kOtakudesuApi = 'https://navigation-adequate-hamburg-lovely.trycloudflare.com/api';

const _slow = Duration(seconds: 30);

class OtakuStream {
  final String title;
  final String streamUrl;
  final Map<String, dynamic> download;
  const OtakuStream(this.title, this.streamUrl, this.download);
}

const _noise = {'episode', 'subtitle', 'indonesia', 'sub', 'indo', 'batch'};

Set<String> _words(String s) {
  final t = s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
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

Future<List<dynamic>> _search(String q) async {
  final j = await getJson(
    '$kOtakudesuApi/search/${Uri.encodeComponent(q)}',
    timeout: _slow,
  );
  final r = j['search_results'];
  return r is List ? r : const [];
}

Future<String> _findAnimeId(AnimeDetailData a) async {
  final titles = <String>[
    if (a.title.isNotEmpty) a.title,
    if (a.altTitle.isNotEmpty && a.altTitle != a.title) a.altTitle,
  ];
  String? bestId;
  var best = 0.0;
  for (final t in titles) {
    final queries = <String>[t];
    if (t.contains(':')) queries.add(t.split(':').first.trim());
    for (final q in queries) {
      final res = await _search(q);
      for (final r in res) {
        final s = _score(t, '${r['title']}');
        if (s > best) {
          best = s;
          bestId = '${r['id']}';
        }
      }
      if (best >= 0.6) break;
    }
    if (best >= 0.6) break;
  }
  if (bestId == null || best < 0.4) {
    throw Exception('Anime ini belum ketemu di Otakudesu');
  }
  return bestId;
}

/// Cari anime di Otakudesu dari detail AniList, cocokin nomor episode, balikin link tonton.
Future<OtakuStream> otakudesuStream(AnimeDetailData a, int epNo) async {
  final id = await _findAnimeId(a);
  final detail = await getJson('$kOtakudesuApi/anime/$id', timeout: _slow);
  final list = detail['episode_list'];
  if (list is! List || list.isEmpty) {
    throw Exception('Daftar episode kosong di Otakudesu');
  }
  final re = RegExp(r'episode\s+(\d+)', caseSensitive: false);
  String? epId;
  for (final e in list) {
    final m = re.firstMatch('${e['title']}');
    if (m != null && int.parse(m.group(1)!) == epNo) {
      epId = '${e['id']}';
      break;
    }
  }
  if (epId == null) throw Exception('Episode $epNo belum ada di Otakudesu');
  final ep = await getJson('$kOtakudesuApi/episode/$epId', timeout: _slow);
  final link = ep['stream_link'];
  if (link is! String || link.isEmpty) {
    throw Exception('Link tonton episode $epNo kosong');
  }
  return OtakuStream(
    '${ep['title']}',
    link,
    Map<String, dynamic>.from((ep['download'] as Map?) ?? {}),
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
  final j = await getJson('$kOtakudesuApi/home', timeout: _slow);
  final h = j is Map ? j['home'] : null;
  final l = h is Map ? h['on_going'] : null;
  if (l is! List) return const [];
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
