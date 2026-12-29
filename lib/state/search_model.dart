import 'package:flutter/foundation.dart';

import '../data/media_models.dart';
import '../data/models.dart';
import '../services/latest_anime.dart';
import '../services/prefetch.dart';
import '../services/sources/anilist.dart';
import '../services/sources/index.dart';
import '../services/sources/manga/hub.dart';
import '../services/sources/mangadex.dart' show mdFind, mdRecent, kMdFindPage;

enum SearchStatus { idle, loading, done, error }

class CatState {
  final SearchStatus status;
  final List<SearchItem> items;
  final List<String> failed;
  final bool more; // masih ada halaman berikutnya
  final bool loadingMore; // lagi memuat halaman berikutnya
  const CatState(
    this.status, [
    this.items = const [],
    this.failed = const [],
    this.more = false,
    this.loadingMore = false,
  ]);
}

/// Cari di semua kategori (anime, manga, video, foto) sekaligus tiap kata kunci berubah.
/// genres / sorts dipegang per kategori (anime dan manga punya filter sendiri).
class SearchModel extends ChangeNotifier {
  Map<String, CatState> res = _fresh(SearchStatus.idle);
  int _run = 0;
  bool _dead = false;

  // Kata kunci, genre, dan urutan terakhir per tab, dipakai buat "muat lebih banyak"
  final Map<String, ({String q, List<String> g, String s, String site})> _args =
      {};
  final Map<String, int> _next = {}; // nomor halaman berikutnya (mulai dari 2)

  static Map<String, CatState> _fresh(SearchStatus s) => {
    for (final c in kCats) c.key: CatState(s),
  };

  void _notify() {
    if (!_dead) notifyListeners();
  }

  int _size(String k) => k == 'anime' ? kFindPage : kMdFindPage;

  Future<List<SearchItem>> _page(
    String k,
    String q,
    List<String> g,
    String s,
    int n,
    String site,
  ) {
    // belum ngetik dan belum pakai filter/urutan = daftar terbaru
    final feed = q.trim().isEmpty && g.isEmpty && s == 'match';
    if (k == 'anime') {
      if (!feed) return anilistFind(q, genres: g, sort: s, page: n);
      return n > 1 ? Future.value(const <SearchItem>[]) : latestAnime();
    }
    if (site.isEmpty || site == kMangaDexKey) {
      if (feed) {
        return n > 1 ? Future.value(const <SearchItem>[]) : mdRecent();
      }
      return mdFind(
        q,
        tags: g,
        sort: s,
        offset: (n - 1) * kMdFindPage,
      );
    }
    // web scraper: satu daftar saja (tanpa halaman berikutnya)
    if (n > 1) return Future.value(const <SearchItem>[]);
    return mangaBrowse(
      site,
      q: q,
      genres: g,
      sort: (feed || s == 'newest') ? 'latest' : 'popular',
    );
  }

  void run(
    String q, {
    Map<String, List<String>> genres = const {},
    Map<String, String> sorts = const {},
    String mangaSite = '',
  }) {
    final id = ++_run; // hasil dari pencarian lama diabaikan
    _args.clear();
    _next.clear();
    bool special(String k) =>
        (genres[k] ?? const <String>[]).isNotEmpty ||
        (sorts[k] ?? 'match') != 'match';
    // Manga selalu berhalaman (ikut web sumber yang dipilih). Anime berhalaman kalau
    // lagi pakai filter/urutan atau belum ngetik (isinya daftar anime yang lagi tayang).
    bool paged(String k) =>
        k == 'manga' || (k == 'anime' && (q.isEmpty || special(k)));

    // tanpa kata kunci, anime dan manga langsung isi daftar terbaru; video dan foto diam
    res = {
      for (final c in kCats)
        c.key: CatState(
          (q.isEmpty && !paged(c.key))
              ? SearchStatus.idle
              : SearchStatus.loading,
        ),
    };
    _notify();
    for (final c in kCats) {
      final k = c.key;
      if (q.isEmpty && !paged(k)) continue;
      final g = genres[k] ?? const <String>[];
      final s = sorts[k] ?? 'match';
      final Future<SearchResult> f = paged(k)
          ? _page(k, q, g, s, 1, mangaSite).then((l) => SearchResult(l, const []))
          : searchCategory(k, q);
      f
          .then((r) {
            if (id != _run) return;
            prefetchCovers(r.items.map((e) => e.cover));
            if (paged(k)) {
              _args[k] = (q: q, g: g, s: s, site: mangaSite);
              _next[k] = 2;
            }
            res = {
              ...res,
              k: CatState(
                SearchStatus.done,
                r.items,
                r.failed,
                paged(k) &&
                    !(k == 'anime' && q.isEmpty && !special(k)) &&
                    r.items.length >= _size(k),
              ),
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

  /// Muat halaman berikutnya untuk tab [k] (dipanggil saat scroll mentok atau tombol ditekan).
  Future<void> loadMore(String k) async {
    final cur = res[k];
    final a = _args[k];
    if (cur == null || a == null || !cur.more || cur.loadingMore) return;
    final id = _run;
    final n = _next[k] ?? 2;
    res = {...res, k: CatState(cur.status, cur.items, cur.failed, true, true)};
    _notify();
    try {
      final l = await _page(k, a.q, a.g, a.s, n, a.site);
      if (id != _run) return;
      final seen = {for (final it in cur.items) it.id};
      final items = [
        ...cur.items,
        for (final it in l)
          if (seen.add(it.id)) it,
      ];
      prefetchCovers(l.map((e) => e.cover));
      _next[k] = n + 1;
      res = {
        ...res,
        k: CatState(
          SearchStatus.done,
          items,
          cur.failed,
          l.length >= _size(k),
        ),
      };
    } catch (_) {
      if (id != _run) return;
      // gagal: daftar lama tetap, tombol "Muat lebih banyak" bisa dicoba lagi
      res = {
        ...res,
        k: CatState(SearchStatus.done, cur.items, cur.failed, true),
      };
    }
    _notify();
  }

  @override
  void dispose() {
    _dead = true;
    super.dispose();
  }
}
