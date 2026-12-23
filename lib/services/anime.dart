import '../data/media_models.dart';
import 'cache.dart';
import 'disk_cache.dart';
import 'sources/anilist.dart';
import 'sources/jikan.dart';

/// Detail anime: data utama dari AniList.
Future<AnimeDetailData> getAnimeDetail(int aid) =>
    cached('detail:$aid', () => anilistDetail(aid));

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
