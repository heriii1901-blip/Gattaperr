import '../../data/media_models.dart';
import '../http.dart';
import 'source.dart';

String _dur(num? s) {
  if (s == null || s == 0) return '';
  final t = s.toInt();
  final h = t ~/ 3600;
  final m = (t % 3600) ~/ 60;
  final r = t % 60;
  String p(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${p(m)}:${p(r)}' : '$m:${p(r)}';
}

Future<List<SearchItem>> dailymotionSearch(String q) async {
  final url = Uri.https('api.dailymotion.com', '/videos', {
    'search': q,
    'fields': 'id,title,thumbnail_360_url,url,duration',
    'limit': '100',
    'family_filter': 'true',
  }).toString();
  final r = await getJson(url);
  final list = (r['list'] as List?) ?? const [];
  return list
      .map(
        (v) => SearchItem(
          id: 'dm:${v['id']}',
          type: 'video',
          title: (v['title'] as String?) ?? '',
          cover: (v['thumbnail_360_url'] as String?) ?? '',
          url: (v['url'] as String?) ?? '',
          sub: _dur(v['duration'] as num?),
          source: 'Dailymotion',
          ratio: 16 / 9,
        ),
      )
      .toList();
}

const dailymotion = Source('Dailymotion', dailymotionSearch);
