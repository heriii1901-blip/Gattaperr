import '../../data/media_models.dart';
import '../http.dart';

/// Daftar episode dari Jikan (data MyAnimeList). 100 episode per halaman.
/// Di endpoint ini mal_id = nomor episode.
Future<EpisodePage> jikanEpisodes(int malId, int page) async {
  final r = await getJson(
    'https://api.jikan.moe/v4/anime/$malId/episodes?page=$page',
  );
  final data = (r['data'] as List?) ?? const [];
  final items = data.map((e) {
    final aired = e['aired'];
    return EpisodeItem(
      no: (e['mal_id'] as num).toInt(),
      title: (e['title'] as String?) ?? '',
      aired: aired is String && aired.length >= 10
          ? aired.substring(0, 10)
          : '',
      filler: e['filler'] == true,
    );
  }).toList();
  return EpisodePage(items, r['pagination']?['has_next_page'] == true, 'Jikan');
}
