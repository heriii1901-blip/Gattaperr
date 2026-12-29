import 'package:material_ui/material_ui.dart';

import '../data/manga_models.dart';
import '../data/media_models.dart';
import '../screens/manga_reader_page.dart';
import '../screens/watch_page.dart';
import '../state/read_store.dart';
import '../state/watch_store.dart';
import 'anime.dart';
import 'manga_cache.dart';
import 'sources/manga/hub.dart';

/// Langsung lanjut nonton/baca dari Riwayat, tanpa lewat halaman detail.

/// Loading di tengah layar selama [job] jalan.
/// cancelled = true kalau ditutup sendiri (tombol back / tap di luar).
Future<({T? data, bool cancelled})> _loading<T>(
  BuildContext context,
  Future<T> Function() job,
) async {
  var open = true;
  showDialog<void>(
    context: context,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  ).then((_) => open = false);

  T? data;
  try {
    data = await job();
  } catch (_) {
    // gagal -> data tetap null
  }
  if (!open || !context.mounted) return (data: null, cancelled: true);
  Navigator.of(context, rootNavigator: true).pop();
  return (data: data, cancelled: false);
}

/// Buka episode terakhir (posisi detik diurus pemutar).
/// Kalau sudah tamat, lanjut ke episode berikutnya.
/// false = gagal dimuat.
Future<bool> resumeAnime(BuildContext context, WatchState w) async {
  final r = await _loading(context, () async {
    final d = await getAnimeDetail(w.aid);
    var eps = quickEpisodes(d);
    var page = 1;
    while (true) {
      final p = await getEpisodes(d, page);
      eps = mergeEpisodes(eps, p.items);
      // berhenti kalau halaman yang memuat episode tujuan sudah kebaca
      if (!p.hasNext || p.items.isEmpty || p.items.last.no > w.ep) break;
      page++;
    }
    if (!eps.any((e) => e.no == w.ep)) {
      eps = mergeEpisodes(eps, [EpisodeItem(no: w.ep)]);
    }
    return (anime: d, eps: eps);
  });
  if (r.cancelled) return true;
  final x = r.data;
  if (x == null || !context.mounted) return false;

  var no = w.ep;
  if (w.done) {
    no = x.eps.map((e) => e.no).firstWhere((n) => n > w.ep, orElse: () => w.ep);
  }
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => WatchPage(anime: x.anime, eps: x.eps, epNo: no),
    ),
  );
  return true;
}

/// Buka chapter terakhir (halaman diurus pembaca).
/// Kalau sudah tamat, lanjut ke chapter berikutnya.
/// false = gagal dimuat atau chapter-nya tidak ketemu.
Future<bool> resumeManga(BuildContext context, String mid) async {
  final st = ReadStore.instance.of(mid);
  if (st == null || st.lastId.isEmpty) return false;
  final lastId = st.lastId;
  final done = st.read.contains(lastId);

  final r = await _loading(context, () async {
    final cm = await MangaCache.detail(mid);
    final Manga m = cm ?? await mangaDetail(mid);
    if (cm == null) MangaCache.saveDetail(mid, m);

    var chs = await MangaCache.chapters(mid);
    final fresh = chs != null && await MangaCache.isFresh(mid, m.status);
    if (chs == null || !fresh || !chs.any((c) => c.id == lastId)) {
      try {
        final baru = await mangaChapters(mid);
        if (baru.isNotEmpty) {
          chs = baru;
          MangaCache.saveChapters(mid, baru);
        }
      } catch (_) {
        // situs gagal: pakai cache lama kalau ada
      }
    }
    return (manga: m, chs: chs ?? <MangaChapter>[]);
  });
  if (r.cancelled) return true;
  final x = r.data;
  if (x == null || !context.mounted) return false;

  var i = x.chs.indexWhere((c) => c.id == lastId);
  if (i < 0) return false;
  if (done && i + 1 < x.chs.length) i++;
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          MangaReaderPage(manga: x.manga, chapters: x.chs, index: i),
    ),
  );
  return true;
}
