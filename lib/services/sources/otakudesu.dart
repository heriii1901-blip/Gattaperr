import '../../data/media_models.dart';
import '../http.dart';

/// Alamat backend scraper. Tes di Windows: localhost.
/// Nanti kalau sudah di-deploy ke Vercel, ganti ke https://NAMA-PROYEK.vercel.app/api
const String kOtakudesuApi = 'http://localhost:3000/api';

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
