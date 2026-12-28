import '../../data/media_models.dart';
import '../http.dart';
import 'source.dart';

// Wikimedia Commons: media berlisensi bebas, tanpa API key.
Future<List<SearchItem>> _commons(String q, bool video) async {
  final url = Uri.https('commons.wikimedia.org', '/w/api.php', {
    'action': 'query',
    'format': 'json',
    'generator': 'search',
    'gsrsearch': '$q filetype:${video ? 'video' : 'bitmap'}',
    'gsrnamespace': '6',
    'gsrlimit': '50',
    'prop': 'imageinfo',
    'iiprop': 'url|size',
    'iiurlwidth': '480',
  }).toString();
  final r = await getJson(url, headers: {'User-Agent': 'Gattaper/1.0'});
  final pages = ((r['query'] as Map?)?['pages'] as Map?)?.values.toList() ?? [];
  pages.sort((a, b) => (a['index'] as num).compareTo(b['index'] as num));
  return [
    for (final p in pages)
      if (p['imageinfo'] != null)
        _item(p as Map, (p['imageinfo'] as List).first as Map, video),
  ];
}

SearchItem _item(Map p, Map i, bool video) {
  final w = i['thumbwidth'] as num?;
  final h = i['thumbheight'] as num?;
  return SearchItem(
    id: 'wc:${p['pageid']}',
    type: video ? 'video' : 'foto',
    title: '${p['title']}'
        .replaceFirst('File:', '')
        .replaceFirst(RegExp(r'\.\w+$'), ''),
    cover: '${i['thumburl'] ?? ''}',
    url: '${i['descriptionurl'] ?? i['url'] ?? ''}',
    source: 'Commons',
    ratio: (w != null && h != null && h > 0) ? w / h : (video ? 16 / 9 : 1),
  );
}

const commonsPhoto = Source('Commons', _commonsPhotoSearch);
const commonsVideo = Source('Commons', _commonsVideoSearch);
Future<List<SearchItem>> _commonsPhotoSearch(String q) => _commons(q, false);
Future<List<SearchItem>> _commonsVideoSearch(String q) => _commons(q, true);
