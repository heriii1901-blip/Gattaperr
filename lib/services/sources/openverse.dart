import '../../data/media_models.dart';
import '../http.dart';
import 'source.dart';

Future<List<SearchItem>> openverseSearch(String q) async {
  final url = Uri.https('api.openverse.org', '/v1/images/', {
    'q': q,
    'page_size': '20', // batas tanpa akun
    'mature': 'false',
  }).toString();
  final r = await getJson(url);
  final list = (r['results'] as List?) ?? const [];
  return list.map((i) {
    final w = i['width'] as num?;
    final h = i['height'] as num?;
    return SearchItem(
      id: 'ov:${i['id']}',
      type: 'foto',
      title: (i['title'] as String?) ?? '',
      cover: ((i['thumbnail'] ?? i['url']) as String?) ?? '',
      url: ((i['foreign_landing_url'] ?? i['url']) as String?) ?? '',
      sub: (i['creator'] as String?) ?? '',
      source: 'Openverse',
      ratio: (w != null && h != null && h > 0) ? w / h : 1,
    );
  }).toList();
}

const openverse = Source('Openverse', openverseSearch);
