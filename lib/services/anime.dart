import '../data/media_models.dart';
import 'cache.dart';
import 'disk_cache.dart';
import 'sources/anilist.dart';
import 'sources/jikan.dart';

/// Detail anime: data utama dari AniList. Hasilnya ikut disimpan di perangkat.
Future<AnimeDetailData> getAnimeDetail(int aid) =>
    cached('detail:$aid', () async {
      final d = await anilistDetail(aid);
      DiskCache.put('adet:$aid', _detailJson(d));
      return d;
    });

Map<String, dynamic> _detailJson(AnimeDetailData d) => {
  'aid': d.aid,
  'mal': d.malId,
  't': d.title,
  'alt': d.altTitle,
  'c': d.cover,
  'd': d.description,
  'g': d.genres,
  'st': d.studios,
  'src': d.source,
  's': d.status,
  'f': d.format,
  'y': d.year,
  'e': d.episodes,
  'sc': d.score,
  'ne': d.nextEp == null ? null : [d.nextEp!.episode, d.nextEp!.airingAt],
  'l': [for (final s in d.streams) [s.site, s.url]],
  'syn': d.synonyms,
};

/// Detail yang tersimpan di perangkat, tanpa internet.
/// null kalau belum ada, atau sudah ada episode baru yang tayang sejak disimpan.
Future<AnimeDetailData?> savedDetail(int aid) async {
  final j = await DiskCache.get('adet:$aid', const Duration(days: 90));
  if (j is! Map) return null;
  try {
    final ne = j['ne'] as List?;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (ne != null && (ne[1] as num) <= now) return null;
    List<String> strings(Object? v) => [for (final x in (v as List)) '$x'];
    return AnimeDetailData(
      aid: (j['aid'] as num).toInt(),
      malId: (j['mal'] as num?)?.toInt(),
      title: '${j['t']}',
      altTitle: '${j['alt']}',
      cover: '${j['c']}',
      description: '${j['d']}',
      genres: strings(j['g']),
      studios: strings(j['st']),
      source: '${j['src']}',
      status: '${j['s']}',
      format: '${j['f']}',
      year: (j['y'] as num?)?.toInt(),
      episodes: (j['e'] as num?)?.toInt(),
      score: (j['sc'] as num?)?.toInt(),
      nextEp: ne == null
          ? null
          : NextEp((ne[0] as num).toInt(), (ne[1] as num).toInt()),
      streams: [
        for (final s in (j['l'] as List))
          StreamLink('${(s as List)[0]}', '${s[1]}'),
      ],
      synonyms: strings(j['syn']),
    );
  } catch (_) {
    return null;
  }
}
// Cadangan kalau Jikan gagal/kosong: daftar bernomor dari jumlah episode AniList
List<EpisodeItem> _numbered(AnimeDetailData d) {
  final total = d.episodes ?? (d.nextEp != null ? d.nextEp!.episode - 1 : 0);
  return List.generate(total < 0 ? 0 : total, (i) => EpisodeItem(no: i + 1));
}

// Jikan lewat cache disk: buka ulang anime yang sama nggak nunggu Jikan lagi.
// Yang masih tayang cache-nya pendek (ada episode baru), yang sudah tamat panjang.
Future<EpisodePage> _jikanCached(AnimeDetailData d, int mal, int page) async {
  final key = 'jikan:$mal:$page';
  final ttl = d.nextEp != null
      ? const Duration(hours: 2)
      : const Duration(days: 7);
  final hit = await DiskCache.get(key, ttl);
  if (hit is Map) {
    try {
      return EpisodePage(
        [
          for (final e in (hit['items'] as List))
            EpisodeItem(
              no: (e['no'] as num).toInt(),
              title: '${e['title']}',
              aired: '${e['aired']}',
              filler: e['filler'] == true,
            ),
        ],
        hit['next'] == true,
        'Jikan',
      );
    } catch (_) {
      // cache rusak -> ambil ulang
    }
  }
  final r = await jikanEpisodes(mal, page);
  if (r.items.isNotEmpty) {
    await DiskCache.put(key, {
      'next': r.hasNext,
      'items': [
        for (final e in r.items)
          {'no': e.no, 'title': e.title, 'aired': e.aired, 'filler': e.filler},
      ],
    });
  }
  return r;
}

/// Daftar bernomor dari AniList, tampil seketika tanpa nunggu Jikan.
List<EpisodeItem> quickEpisodes(AnimeDetailData d) {
  final n = d.nextEp != null ? d.nextEp!.episode - 1 : (d.episodes ?? 0);
  return List.generate(n < 0 ? 0 : n, (i) => EpisodeItem(no: i + 1));
}

/// Gabung dua daftar: nomor yang sama ditimpa data baru (judul + tanggal).
List<EpisodeItem> mergeEpisodes(List<EpisodeItem> a, List<EpisodeItem> b) {
  final m = {for (final e in a) e.no: e, for (final e in b) e.no: e};
  return m.values.toList()..sort((x, y) => x.no.compareTo(y.no));
}

/// Daftar episode: Jikan dulu (ada judul + tanggal), kalau gagal jatuh ke daftar bernomor.
/// Nggak pernah throw, jadi halaman detail tetap tampil walau sumber episode bermasalah.
Future<EpisodePage> getEpisodes(AnimeDetailData d, [int page = 1]) async {
  final mal = d.malId;
  if (mal != null) {
    try {
      final r = await cached('eps:$mal:$page', () => _jikanCached(d, mal, page));
      if (r.items.isNotEmpty) return r;
    } catch (_) {
      // lanjut ke cadangan
    }
  }
  return EpisodePage(page == 1 ? _numbered(d) : const [], false, 'AniList');
}
