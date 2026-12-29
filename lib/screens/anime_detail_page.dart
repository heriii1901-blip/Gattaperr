import 'dart:ui' show ImageFilter;

import 'package:flutter/rendering.dart' show ScrollDirection;

import 'package:material_ui/material_ui.dart';

import '../state/category_store.dart';
import '../widgets/category_picker.dart';
import '../data/media_models.dart';
import '../services/anime.dart';
import '../services/sources/otakudesu.dart';
import 'watch_page.dart';
import 'player_page.dart';
import '../state/app_store.dart';
import '../state/watch_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/detail_bar.dart';
import '../widgets/episode_card.dart';
import '../state/reader_prefs.dart';

const _hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
const _bulan = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

// Waktu tayang episode berikutnya, mis. "Eps. 5 · Jumat, 21 Nov 19.30"
String _airing(NextEp n) {
  final t = DateTime.fromMillisecondsSinceEpoch(n.airingAt * 1000);
  String p(int x) => x.toString().padLeft(2, '0');
  return 'Eps. ${n.episode} · ${_hari[t.weekday - 1]}, ${t.day} ${_bulan[t.month - 1]} ${p(t.hour)}.${p(t.minute)}';
}

/// Cover diperbesar di tengah layar, sekelilingnya diburamkan.
/// Tutup lewat tombol X di kanan atas atau tap di luar cover.
void zoomCover(BuildContext context, String name, String url) {
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Tutup',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 220),
    transitionBuilder: (_, anim, __, child) =>
        FadeTransition(opacity: anim, child: child),
    pageBuilder: (ctx, anim, __) {
      final size = MediaQuery.sizeOf(ctx);
      return Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => Navigator.of(ctx).pop(),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: .45),
                  ),
                ),
              ),
            ),
            Center(
              child: ScaleTransition(
                scale: Tween<double>(begin: .9, end: 1).animate(
                  CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: size.width * .85,
                    maxHeight: size.height * .75,
                  ),
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: InteractiveViewer(
                      child: CoverBox(name: name, url: url, radius: 16),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: MediaQuery.paddingOf(ctx).top + 8,
              right: 12,
              child: IconButton.filled(
                tooltip: 'Tutup',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Halaman detail anime ala Tachiyomi: cover, info, deskripsi, genre, lalu daftar episode.
/// Data utama dari AniList, daftar episode dari Jikan (cadangan: daftar bernomor AniList).
class AnimeDetailPage extends StatefulWidget {
  final int aid;
  final AppStore store;
  final VoidCallback onBack;
  final bool fromCari; // dibuka dari menu Cari
  const AnimeDetailPage({
    super.key,
    required this.aid,
    required this.store,
    required this.onBack,
    this.fromCari = false,
  });

  @override
  State<AnimeDetailPage> createState() => _AnimeDetailPageState();
}

class _AnimeDetailPageState extends State<AnimeDetailPage> {
  final _sc = ScrollController();
  AnimeDetailData? _d;
  String _status = 'loading'; // loading | done | error
  List<EpisodeItem> _eps = [];
  Map<int, String> _dates = {}; // tanggal rilis sub Indo per episode
  int _page = 0;
  bool _hasNext = false;
  bool _epsLoading = false;
  bool _fullDesc = false;
  bool _fabOpen = true; // tombol Mulai/Lanjut: ada teks atau cuma ▶
  // urutan tersimpan permanen, sama untuk semua judul
  bool get _newestFirst => ReaderPrefs.instance.newestFirst;
  int _run = 0; // penanda "sesi" buka detail, biar pemuatan lama berhenti kalau pindah/keluar

  @override
  void initState() {
    super.initState();
    _sc.addListener(_onScroll);
    _load();
  }

  @override
  void didUpdateWidget(covariant AnimeDetailPage old) {
    super.didUpdateWidget(old);
    if (old.aid != widget.aid) _load();
  }

  @override
  void dispose() {
    _run++;
    _sc.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_sc.hasClients) return;
    final open =
        _sc.offset < 80 ||
        _sc.position.userScrollDirection == ScrollDirection.forward;
    if (open != _fabOpen) setState(() => _fabOpen = open);
  }

  // Lanjut = episode terakhir ditonton (kalau sudah tamat, episode sesudahnya)
  void _resume() {
    final d = _d;
    if (d == null || _eps.isEmpty) return;
    final nos = [for (final e in _eps) e.no]..sort();
    var no = nos.first;
    for (final w in WatchStore.instance.history) {
      if (w.aid != d.aid) continue;
      no = w.done
          ? nos.firstWhere((n) => n > w.ep, orElse: () => w.ep)
          : w.ep;
      break;
    }
    _openEp(_eps.firstWhere((e) => e.no == no, orElse: () => _eps.first));
  }

  Widget _fab(AnimeDetailData d, GColors g) {
    final started = WatchStore.instance.history.any((w) => w.aid == d.aid);
    final on = Theme.of(context).colorScheme.onPrimary;
    return Positioned(
      right: 16,
      bottom: 20 + MediaQuery.of(context).viewPadding.bottom,
      child: Material(
        color: g.ac,
        elevation: 4,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _resume,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: _fabOpen ? 18 : 14,
                vertical: 14,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.play_arrow_rounded, size: 24, color: on),
                  if (_fabOpen) ...[
                    const SizedBox(width: 6),
                    Text(
                      started ? 'Lanjut' : 'Mulai',
                      style: TextStyle(
                        color: on,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _load() async {
    final token = ++_run;
    setState(() {
      _d = null;
      _status = 'loading';
      _eps = [];
      _page = 0;
      _hasNext = false;
      _epsLoading = false;
    });
    try {
      final det = await getAnimeDetail(widget.aid);
      if (!mounted || token != _run) return;
      setState(() {
        _d = det;
        _status = 'done';
        _eps = quickEpisodes(det);
        _epsLoading = _eps.isEmpty;
      });
      prefetchStream(det); // siapin pencocokan situs tonton di latar belakang
      _dates = {};
      episodeDates(det).then((m) {
        if (mounted && token == _run) setState(() => _dates = m);
      });
      if (_eps.isNotEmpty) return; // nomor sudah ada, tidak perlu Jikan
      final r = await getEpisodes(det, 1);
      if (!mounted || token != _run) return;
      setState(() {
        _eps = mergeEpisodes(_eps, r.items);
        _page = 1;
        _hasNext = r.hasNext;
        _epsLoading = false;
      });
      if (_newestFirst) _loadAll();
    } catch (_) {
      if (mounted && token == _run) setState(() => _status = 'error');
    }
  }

  // Muat 1 halaman berikutnya (tombol "Muat lagi")
  Future<void> _more() async {
    final d = _d;
    if (d == null || _epsLoading || !_hasNext) return;
    final token = _run;
    setState(() => _epsLoading = true);
    final r = await getEpisodes(d, _page + 1);
    if (!mounted || token != _run) return;
    setState(() {
      _eps = mergeEpisodes(_eps, r.items);
      _page += 1;
      _hasNext = r.hasNext;
      _epsLoading = false;
    });
  }

  // Muat semua halaman sisa (dipakai waktu urutan "Terbaru dulu", biar episode terakhir beneran muncul).
  // Dikasih jeda kecil antar halaman supaya nggak kena batas request Jikan.
  Future<void> _loadAll() async {
    final d = _d;
    if (d == null || _epsLoading || !_hasNext) return;
    final token = _run;
    setState(() => _epsLoading = true);
    var page = _page;
    var hasNext = true;
    while (hasNext && mounted && token == _run) {
      final r = await getEpisodes(d, page + 1);
      if (!mounted || token != _run) return;
      page += 1;
      hasNext = r.hasNext && r.items.isNotEmpty;
      setState(() {
        _eps = mergeEpisodes(_eps, r.items);
        _page = page;
        _hasNext = hasNext;
        _epsLoading = hasNext;
      });
      if (hasNext)
        await Future<void>.delayed(const Duration(milliseconds: 400));
    }
  }

  void _toggleSort() {
    final p = ReaderPrefs.instance;
    p.update(() => p.newestFirst = !p.newestFirst);
    setState(() {});
    if (_newestFirst) _loadAll();
  }

  // klik genre -> balik ke Koleksi, genre-nya masuk ke kolom cari
  void _goGenre(String genre) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    widget.store.searchGenre(genre);
  }

  void _openEp(EpisodeItem e) {
    final d = _d;
    if (d == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => WatchPage(anime: d, eps: _eps, epNo: e.no),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    final d = _d;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onBack();
      },
      child: ListenableBuilder(
        listenable: Listenable.merge([
          widget.store,
          WatchStore.instance,
          ReaderPrefs.instance,
        ]),
        builder: (context, _) {
          final fav = d != null && widget.store.isFav(d.aid);
          final total = d == null
              ? 0
              : (d.episodes ?? (d.nextEp != null ? d.nextEp!.episode - 1 : 0));

          final list = CustomScrollView(
            controller: _sc,
            slivers: [
              DetailBar(
                controller: _sc,
                title: d?.title ?? 'Anime',
                onBack: widget.onBack,
                onRefresh: _load,
                onCategory: d == null ? null : () => _categories(d),
              ),
              if (_status == 'loading')
                SliverToBoxAdapter(child: _Note('Memuat…', g.mu)),
              if (_status == 'error')
                SliverToBoxAdapter(
                  child: _Note('Gagal memuat detail anime.', g.mu),
                ),
              if (d != null) ...[
                SliverToBoxAdapter(child: _top(d, g)),
                SliverToBoxAdapter(child: _actions(d, fav, g)),
                if (d.description.isNotEmpty)
                  SliverToBoxAdapter(child: _desc(d, g)),
                if (d.genres.isNotEmpty)
                  SliverToBoxAdapter(child: _genres(d, g)),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 8, 4),
                    child: Row(
                      children: [
                        Text(
                          total > 0 ? '$total eps' : 'Eps',
                          style: TextStyle(
                            color: g.tx,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: _toggleSort,
                          icon: const Icon(Icons.unfold_more_rounded, size: 16),
                          label: Text(
                            _newestFirst ? 'Terbaru dulu' : 'Terlama dulu',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                  sliver: SliverList.separated(
                    itemCount: _eps.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final e = _newestFirst ? _eps[_eps.length - 1 - i] : _eps[i];
                      return EpisodeCard(
                        aid: d.aid,
                        ep: EpisodeItem(no: e.no, aired: _dates[e.no] ?? ''),
                        onTap: () => _openEp(e),
                      );
                    },
                  ),
                ),
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      if (_epsLoading) _Note('Memuat episode…', g.mu),
                      if (!_epsLoading && _eps.isEmpty)
                        _Note('Belum ada daftar episode.', g.mu),
                      if (_hasNext && !_epsLoading && !_newestFirst)
                        TextButton(
                          onPressed: _more,
                          child: const Text('Muat lagi'),
                        ),
                      const SizedBox(height: 96), // ruang buat tombol Mulai
                    ],
                  ),
                ),
              ],
            ],
          );
          return Stack(
            children: [
              Positioned.fill(child: list),
              if (d != null && _eps.isNotEmpty) _fab(d, g),
            ],
          );
        },
      ),
    );
  }

  Widget _top(AnimeDetailData d, GColors g) {
    final rows = <(String, String)>[
      ('Studio', d.studios.join(', ')),
      ('Sumber asli', d.source),
      ('Status', d.status),
      (
        'Format',
        [
          d.format,
          if (d.year != null) '${d.year}',
        ].where((e) => e.isNotEmpty).join(' • '),
      ),
      ('Skor', d.score != null ? '${d.score}/100' : ''),
      ('Episode berikut', d.nextEp != null ? _airing(d.nextEp!) : ''),
    ].where((r) => r.$2.isNotEmpty).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: d.cover.isEmpty
                ? null
                : () => zoomCover(context, d.title, d.cover),
            child: SizedBox(
              width: 110,
              height: 160,
              child: CoverBox(name: d.title, url: d.cover),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.title,
                  style: TextStyle(
                    color: g.tx,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (d.altTitle.isNotEmpty)
                  Text(d.altTitle, style: TextStyle(color: g.mu, fontSize: 12)),
                const SizedBox(height: 8),
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${r.$1}: ',
                            style: TextStyle(
                              color: g.mu,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextSpan(
                            text: r.$2,
                            style: TextStyle(color: g.tx),
                          ),
                        ],
                      ),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // simpan ke kategori sekaligus masuk Koleksi kalau belum
  Future<void> _categories(AnimeDetailData d) async {
    final key = CategoryStore.keyOf(aid: d.aid);
    final ids = await pickCategories(
      context,
      key,
      fresh: !widget.store.isFav(d.aid),
    );
    if (ids == null) return;
    CategoryStore.instance.setOf(key, ids);
    if (!widget.store.isFav(d.aid)) widget.store.toggleFav(d);
  }
  Widget _actions(AnimeDetailData d, bool fav, GColors g) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
    child: Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: () => widget.fromCari && !fav
              ? _categories(d)
              : widget.store.toggleFav(d),
          onLongPress: () => _categories(d),
          icon: Icon(
            fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            size: 18,
          ),
          label: Text(fav ? 'Difavoritkan' : 'Favorit'),
          style: OutlinedButton.styleFrom(
            foregroundColor: fav ? g.ac : g.tx,
            backgroundColor: fav ? g.ac2 : null,
            side: BorderSide(color: fav ? g.ac : g.ln),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => openUrl('https://anilist.co/anime/${d.aid}'),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: const Text('AniList'),
          style: OutlinedButton.styleFrom(
            foregroundColor: g.tx,
            side: BorderSide(color: g.ln),
          ),
        ),
      ],
    ),
  );

  Widget _desc(AnimeDetailData d, GColors g) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          d.description,
          maxLines: _fullDesc ? null : 4,
          overflow: _fullDesc ? TextOverflow.visible : TextOverflow.ellipsis,
          style: TextStyle(color: g.tx, fontSize: 13, height: 1.45),
        ),
        if (d.description.length > 180)
          TextButton(
            onPressed: () => setState(() => _fullDesc = !_fullDesc),
            child: Text(_fullDesc ? 'Sembunyikan' : 'Selengkapnya'),
          ),
      ],
    ),
  );

  Widget _genres(AnimeDetailData d, GColors g) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final x in d.genres)
          _GenreChip(label: x, onTap: () => _goGenre(x)),
      ],
    ),
  );
}

/// Chip genre dengan sentuhan: mengecil pas ditekan, warnanya pindah ke aksen,
/// lalu baru pindah ke Koleksi (jeda singkat biar animasinya kelihatan).
class _GenreChip extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  const _GenreChip({required this.label, required this.onTap});

  @override
  State<_GenreChip> createState() => _GenreChipState();
}

class _GenreChipState extends State<_GenreChip> {
  bool _down = false;

  Future<void> _tap() async {
    if (_down) return;
    setState(() {
      _down = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;
    widget.onTap();
    if (mounted) {
      setState(() {
        _down = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return AnimatedScale(
      scale: _down ? 0.92 : 1,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: _down ? g.ac2 : g.sf,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _down ? g.ac : g.ln),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _tap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                style: TextStyle(
                  color: _down ? g.ac : g.tx,
                  fontSize: 12,
                  fontWeight: _down ? FontWeight.w700 : FontWeight.w400,
                ),
                child: Text(widget.label),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final String text;
  final Color color;
  const _Note(this.text, this.color);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Center(
      child: Text(text, style: TextStyle(color: color)),
    ),
  );
}

class _EpisodeSheet extends StatelessWidget {
  final AnimeDetailData anime;
  final EpisodeItem ep;
  const _EpisodeSheet({required this.anime, required this.ep});

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              anime.title,
              style: TextStyle(
                color: g.tx,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Episode ${ep.no}${ep.title.isNotEmpty ? ' · ${ep.title}' : ''}',
              style: TextStyle(color: g.mu, fontSize: 13),
            ),
            const SizedBox(height: 14),
              _OtakuPlay(anime: anime, ep: ep),
            const SizedBox(height: 14),
            if (anime.streams.isNotEmpty) ...[
              Text(
                'Tonton resmi di:',
                style: TextStyle(color: g.tx, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in anime.streams)
                    ActionChip(
                      label: Text(s.site),
                      avatar: const Icon(Icons.open_in_new_rounded, size: 16),
                      onPressed: () => openUrl(s.url),
                    ),
                ],
              ),
            ] else
              Text(
                'Belum ada link tonton resmi untuk anime ini.',
                style: TextStyle(color: g.mu, fontSize: 13),
              ),
          ],
        ),
      ),   
    );
  }
}

class _OtakuPlay extends StatefulWidget {
  final AnimeDetailData anime;
  final EpisodeItem ep;
  const _OtakuPlay({required this.anime, required this.ep});

  @override
  State<_OtakuPlay> createState() => _OtakuPlayState();
}

class _OtakuPlayState extends State<_OtakuPlay> {
  late final Future<OtakuStream> _f =
      otakudesuStream(widget.anime, widget.ep.no);

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return FutureBuilder<OtakuStream>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Text(
                'Nyari link tonton...',
                style: TextStyle(color: g.mu, fontSize: 13),
              ),
            ],
          );
        }
        if (snap.hasError) {
          return Text(
            'Gagal ambil link: ${snap.error}',
            style: TextStyle(color: g.mu, fontSize: 13),
          );
        }
        final s = snap.data!;
        return FilledButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PlayerPage(
                title: s.title,
                url: s.streamUrl,
                referer: s.referer,
                aid: widget.anime.aid,
                epNo: widget.ep.no,
                animeTitle: widget.anime.title,
                cover: widget.anime.cover,
              ),
            ),
          ),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Tonton (Otakudesu)'),
        );
      },
    );
  }
}
