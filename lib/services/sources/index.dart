import '../../data/media_models.dart';
import 'anilist.dart';
import 'commons.dart';
import 'dailymotion.dart';
import 'mangadex.dart';
import 'openverse.dart';
import 'peertube.dart';
import 'source.dart';
import 'wallhaven.dart';

/// Daftar sumber per kategori. Nambah situs baru = bikin 1 file di folder ini, lalu daftarin di sini.
const Map<String, List<Source>> kSources = {
  'anime': [anilist],
  'manga': [mangadex],
  'video': [dailymotion, peertube, commonsVideo],
  'foto': [wallhaven, openverse, commonsPhoto],
};

class SearchResult {
  final List<SearchItem> items;
  final List<String> failed;
  const SearchResult(this.items, this.failed);
}

// Gabung hasil beberapa sumber selang-seling biar tiap sumber kebagian tempat di atas
List<SearchItem> _mix(List<List<SearchItem>> lists) {
  final out = <SearchItem>[];
  var max = 0;
  for (final l in lists) {
    if (l.length > max) max = l.length;
  }
  for (var i = 0; i < max; i++) {
    for (final l in lists) {
      if (i < l.length) out.add(l[i]);
    }
  }
  return out;
}

/// Semua sumber di satu kategori dicari barengan. Satu sumber mati nggak bikin yang lain ikut gagal.
Future<SearchResult> searchCategory(String cat, String q) async {
  final list = kSources[cat] ?? const <Source>[];
  final results = await Future.wait(
    list.map((s) async {
      try {
        return await s.search(q);
      } catch (_) {
        return null;
      }
    }),
  );
  final failed = <String>[];
  final ok = <List<SearchItem>>[];
  for (var i = 0; i < list.length; i++) {
    final r = results[i];
    if (r == null) {
      failed.add(list[i].name);
    } else {
      ok.add(r);
    }
  }
  final items = _mix(ok);
  if (items.isEmpty && list.isNotEmpty && failed.length == list.length) {
    throw Exception('Semua sumber gagal');
  }
  return SearchResult(items, failed);
}
