import '../../data/media_models.dart';
import '../http.dart';
import 'source.dart';

// Tanpa API key, Wallhaven cuma ngasih konten SFW (purity=100)
Future<List<SearchItem>> wallhavenSearch(String q) async {
  final url = Uri.https('wallhaven.cc', '/api/v1/search', {
    'q': q,
    'purity': '100',
    'categories': '111',
    'sorting': 'relevance',
  }).toString();
  final r = await getJson(url);
  final list = (r['data'] as List?) ?? const [];
  return list.map((w) {
    final x = w['dimension_x'] as num?;
    final y = w['dimension_y'] as num?;
    return SearchItem(
      id: 'wh:${w['id']}',
      type: 'foto',
      title: '',
      cover:
          ((w['thumbs']?['large'] ?? w['thumbs']?['small']) as String?) ?? '',
      url: (w['url'] as String?) ?? '',
      sub: (w['resolution'] as String?) ?? '',
      source: 'Wallhaven',
      ratio: (x != null && y != null && y > 0) ? x / y : 1.5,
    );
  }).toList();
}

const wallhaven = Source('Wallhaven', wallhavenSearch);
