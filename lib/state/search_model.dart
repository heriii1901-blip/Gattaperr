import 'package:flutter/foundation.dart';

import '../data/media_models.dart';
import '../data/models.dart';
import '../services/sources/anilist.dart';
import '../services/sources/index.dart';

enum SearchStatus { idle, loading, done, error }

class CatState {
  final SearchStatus status;
  final List<SearchItem> items;
  final List<String> failed;
  const CatState(this.status, [this.items = const [], this.failed = const []]);
}

/// Cari di semua kategori (anime, video, foto) sekaligus tiap kata kunci berubah.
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

  void run(String q, {List<String> genres = const [], String sort = 'match'}) {
    final id = ++_run; // hasil dari pencarian lama diabaikan
    final special = genres.isNotEmpty || sort != 'match';
    if (q.isEmpty && !special) {
      res = _fresh(SearchStatus.idle);
      _notify();
      return;
    }
    // tanpa kata kunci, cuma tab anime yang jalan (lewat filter/urutan)
    res = {
      for (final c in kCats)
        c.key: CatState(
          (q.isEmpty && c.key != 'anime')
              ? SearchStatus.idle
              : SearchStatus.loading,
        ),
    };
    _notify();
    for (final c in kCats) {
      if (q.isEmpty && c.key != 'anime') continue;
      final Future<SearchResult> f = (c.key == 'anime' && special)
          ? anilistFind(q, genres: genres, sort: sort)
                .then((l) => SearchResult(l, const []))
          : searchCategory(c.key, q);
      f
          .then((r) {
            if (id != _run) return;
            res = {
              ...res,
              c.key: CatState(SearchStatus.done, r.items, r.failed),
            };
            _notify();
          })
          .catchError((Object _) {
            if (id != _run) return;
            res = {...res, c.key: const CatState(SearchStatus.error)};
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
