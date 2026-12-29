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
/// Halaman tonton langsung terbuka, datanya disiapkan di dalamnya.
Future<bool> resumeAnime(BuildContext context, WatchState w) async {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => _ResumeWatch(aid: w.aid, ep: w.ep, done: w.done),
    ),
  );
  return true;
}

class _ResumeWatch extends StatefulWidget {
  final int aid;
  final int ep;
  final bool done;
  const _ResumeWatch({
    required this.aid,
    required this.ep,
    required this.done,
  });

  @override
  State<_ResumeWatch> createState() => _ResumeWatchState();
}

class _ResumeWatchState extends State<_ResumeWatch> {
  late Future<({AnimeDetailData anime, List<EpisodeItem> eps, int no})> _f;

  @override
  void initState() {
    super.initState();
    _f = _prepare();
  }

  Future<({AnimeDetailData anime, List<EpisodeItem> eps, int no})>
  _prepare() async {
    final d = await savedDetail(widget.aid) ?? await getAnimeDetail(widget.aid);
    // cukup daftar nomor, halaman tonton tidak butuh judul episode
    var eps = quickEpisodes(d);
    if (!eps.any((e) => e.no == widget.ep)) {
      eps = mergeEpisodes(eps, [
        for (var i = 1; i <= widget.ep; i++) EpisodeItem(no: i),
      ]);
    }
    var no = widget.ep;
    if (widget.done && eps.any((e) => e.no == no + 1)) no++;
    return (anime: d, eps: eps, no: no);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _f,
    builder: (context, snap) {
      final ready = snap.connectionState == ConnectionState.done;
      final x = ready ? snap.data : null;
      if (x != null) {
        return WatchPage(anime: x.anime, eps: x.eps, epNo: x.no);
      }
      return Scaffold(
        appBar: AppBar(title: Text('Eps ${widget.ep}')),
        body: Center(
          child: !ready
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Gagal memuat. Cek koneksi internet.'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => setState(() {
                        _f = _prepare();
                      }),
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
        ),
      );
    },
  );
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
