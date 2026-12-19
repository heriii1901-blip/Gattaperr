import 'package:flutter/foundation.dart';

import '../data/media_models.dart';
import '../data/models.dart';
import '../services/sources/anilist.dart';
import '../services/sources/index.dart';
import '../services/sources/mangadex.dart' show mdFind;

enum SearchStatus { idle, loading, done, error }

class CatState {
  final SearchStatus status;
  final List<SearchItem> items;
  final List<String> failed;
  const CatState(this.status, [this.items = const [], this.failed = const []]);
}

/// Cari di semua kategori (anime, manga, video, foto) sekaligus tiap kata kunci berubah.
/// genres / sorts dipegang per kategori (anime dan manga punya filter sendiri).
class SearchModel extends ChangeNotifier {
  Map<String, CatState> res = _fresh(SearchStatus.idle);
  int _run = 0;
  bool _dead = false;

  static Map<String, CatState> _fresh(SearchStatus s) => {
    for (final c in kCats) c.key: CatState(s),
  };

  void _notify() {
    if (!_dead) notifyListeners();
  }

  void run(
    String q, {
    Map<String, List<String>> genres = const {},
    Map<String, String> sorts = const {},
  }) {
    final id = ++_run; // hasil dari pencarian lama diabaikan
    bool special(String k) =>
        (genres[k] ?? const <String>[]).isNotEmpty ||
        (sorts[k] ?? 'match') != 'match';

    if (q.isEmpty && !kCats.any((c) => special(c.key))) {
      res = _fresh(SearchStatus.idle);
      _notify();
      return;
    }
    // tanpa kata kunci, cuma tab yang punya filter/urutan yang jalan
    res = {
      for (final c in kCats)
        c.key: CatState(
          (q.isEmpty && !special(c.key))
              ? SearchStatus.idle
              : SearchStatus.loading,
        ),
    };
    _notify();
    for (final c in kCats) {
      final k = c.key;
      if (q.isEmpty && !special(k)) continue;
      final g = genres[k] ?? const <String>[];
      final s = sorts[k] ?? 'match';
      final Future<SearchResult> f = (k == 'anime' && special(k))
          ? anilistFind(q, genres: g, sort: s)
                .then((l) => SearchResult(l, const []))
          : (k == 'manga' && special(k))
          ? mdFind(q, tags: g, sort: s).then((l) => SearchResult(l, const []))
          : searchCategory(k, q);
      f
          .then((r) {
            if (id != _run) return;
            res = {
              ...res,
              k: CatState(SearchStatus.done, r.items, r.failed),
            };
            _notify();
          })
          .catchError((Object _) {
            if (id != _run) return;
            res = {...res, k: const CatState(SearchStatus.error)};
            _notify();
          });
    }
  }

  @override
  void dispose() {
    _dead = true;
    super.dispose();
  }
}
