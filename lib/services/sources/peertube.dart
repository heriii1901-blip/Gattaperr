import '../../data/media_models.dart';
import '../http.dart';
import 'source.dart';

// Sepia Search: pencarian lintas server PeerTube, tanpa API key.
Future<List<SearchItem>> peertubeSearch(String q) async {
  final url = Uri.https('sepiasearch.org', '/api/v1/search/videos', {
    'search': q,
    'count': '50',
    'nsfw': 'false',
  }).toString();
  final r = await getJson(url);
  final list = (r['data'] as List?) ?? const [];
  return [
    for (final v in list)
      SearchItem(
        id: 'pt:${v['uuid']}',
        type: 'video',
        title: (v['name'] as String?) ?? '',
        cover: (v['thumbnailUrl'] as String?) ?? '',
        url: (v['url'] as String?) ?? '',
        source: 'PeerTube',
        ratio: 16 / 9,
      ),
  ];
}

const peertube = Source('PeerTube', peertubeSearch);
