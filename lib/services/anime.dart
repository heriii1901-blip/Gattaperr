import '../data/media_models.dart';
import 'cache.dart';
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

/// Daftar episode: Jikan dulu (ada judul + tanggal), kalau gagal jatuh ke daftar bernomor.
/// Nggak pernah throw, jadi halaman detail tetap tampil walau sumber episode bermasalah.
Future<EpisodePage> getEpisodes(AnimeDetailData d, [int page = 1]) async {
  final mal = d.malId;
  if (mal != null) {
    try {
      final r = await cached('eps:$mal:$page', () => jikanEpisodes(mal, page));
      if (r.items.isNotEmpty) return r;
    } catch (_) {
      // lanjut ke cadangan
    }
  }
  return EpisodePage(page == 1 ? _numbered(d) : const [], false, 'AniList');
}
