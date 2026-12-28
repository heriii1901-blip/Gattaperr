import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:material_ui/material_ui.dart';

import '../state/category_store.dart';
import '../widgets/category_picker.dart';
import '../data/manga_models.dart';
import '../services/manga_cache.dart';
import '../services/sources/manga/hub.dart';
import '../state/app_store.dart';
import '../state/read_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/detail_bar.dart';
import '../state/reader_prefs.dart';
import 'anime_detail_page.dart' show zoomCover;
import 'manga_reader_page.dart';

String _p2(int x) => x.toString().padLeft(2, '0');
String _tgl(DateTime? t) =>
    t == null ? '' : '${_p2(t.day)}/${_p2(t.month)}/${t.year}';
String _bhs(String l) => l == 'id' ? 'IN' : l.toUpperCase();

/// Halaman detail manga/manhwa/manhua: cover, info, deskripsi, genre, daftar chapter.
/// Dipakai dari Koleksi, Cari, dan Riwayat.
class MangaDetailPage extends StatefulWidget {
  final String mid;
  final AppStore store;
  final VoidCallback onBack;
  final bool fromCari; // dibuka dari menu Cari
  const MangaDetailPage({
    super.key,
    required this.mid,
    required this.store,
    required this.onBack,
    this.fromCari = false,
  });

  @override
  State<MangaDetailPage> createState() => _MangaDetailPageState();
}

class _MangaDetailPageState extends State<MangaDetailPage> {
  final _sc = ScrollController();
  Manga? _m;
  List<MangaChapter> _chs = []; // urut lama -> baru
  String _status = 'loading'; // loading | done | error
  bool _chLoading = true;
  bool get _newestFirst => ReaderPrefs.instance.newestFirst;
  bool _fullDesc = false;
  bool _fabOpen = true; // tombol Mulai/Lanjut: terbuka (ada teks) atau cuma ▶

  @override
  void initState() {
    super.initState();
    _sc.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  // terbuka di paling atas atau saat scroll naik, mengecil jadi ▶ saat scroll turun
  void _onScroll() {
    if (!_sc.hasClients) return;
    final open =
        _sc.offset < 80 ||
        _sc.position.userScrollDirection == ScrollDirection.forward;
    if (open != _fabOpen) setState(() => _fabOpen = open);
  }

  /// Tampil dulu dari cache (kalau ada), lalu segarkan dari situs di belakang.
  /// Detail dan chapter diambil barengan. force = abaikan cache (tombol segarkan).
  Future<void> _load({bool force = false}) async {
    final id = widget.mid;
    var hasCache = false;
    if (!force) {
      final cm = await MangaCache.detail(id);
      final cc = await MangaCache.chapters(id);
      if (!mounted) return;
      if (cm != null) {
        hasCache = true;
        setState(() {
          _m = cm;
          _status = 'done';
          if (cc != null) {
            _chs = cc;
            _chLoading = false;
          }
        });
        // cache masih baru: tidak perlu ke situs
        if (cc != null && await MangaCache.isFresh(id, cm.status)) return;
      }
    }
    await Future.wait([_loadDetail(id, hasCache), _loadChapters(id)]);
  }

  Future<void> _loadDetail(String id, bool hasCache) async {
    try {
      final m = await mangaDetail(id);
      if (!mounted) return;
      setState(() {
        _m = m;
        _status = 'done';
      });
      MangaCache.saveDetail(id, m);
    } catch (_) {
      if (!mounted) return;
      // ada cache: biarkan tampil, jangan diganti layar error
      if (!hasCache) setState(() => _status = 'error');
    }
  }

  Future<void> _loadChapters(String id) async {
    try {
      final c = await mangaChapters(id);
      if (!mounted) return;
      setState(() {
        _chs = c;
        _chLoading = false;
      });
      MangaCache.saveChapters(id, c);
    } catch (_) {
      if (!mounted) return;
      setState(() => _chLoading = false); // chapter cache lama tetap tampil
    }
  }
  void _refresh() {
    setState(() {
      _status = 'loading';
      _chLoading = true;
    });
    _load(force: true);
  }

  void _read(int i) {
    final m = _m;
    if (m == null || i < 0 || i >= _chs.length) return;
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => MangaReaderPage(manga: m, chapters: _chs, index: i),
          ),
        )
        .then((_) {
          // balik dari pembaca: segarkan info halaman di daftar chapter
          if (mounted) setState(() {});
        });
  }

  // chapter yang dilanjutkan: habis chapter terakhir dibaca tamat -> chapter berikutnya
  int _resumeIndex() {
    final st = ReadStore.instance.of(widget.mid);
    if (st == null || st.lastId.isEmpty) return 0;
    final i = _chs.indexWhere((c) => c.id == st.lastId);
    if (i < 0) return 0;
    if (st.read.contains(st.lastId) && i + 1 < _chs.length) return i + 1;
    return i;
  }

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    final m = _m;
    final list = _newestFirst ? _chs.reversed.toList() : _chs;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onBack();
      },
      child: ListenableBuilder(
        listenable: Listenable.merge([
          widget.store,
          ReadStore.instance,
          ReaderPrefs.instance,
        ]),
        builder: (context, _) {
          final fav = m != null && widget.store.isFavManga(m.id);
          return Stack(
            children: [
              CustomScrollView(
                controller: _sc,
                slivers: [
                  DetailBar(
                    controller: _sc,
                    title: m?.title ?? 'Manga',
                    onBack: widget.onBack,
                    onRefresh: _refresh,
                    onCategory: m == null ? null : () => _categories(m),
                  ),
                  if (_status == 'loading')
                    SliverToBoxAdapter(child: _Note('Memuat…', g.mu)),
                  if (_status == 'error')
                    SliverToBoxAdapter(
                      child: _Note('Gagal memuat detail manga.', g.mu),
                    ),
                  if (m != null) ...[
                    SliverToBoxAdapter(child: _top(m, g)),
                    SliverToBoxAdapter(child: _actions(m, fav, g)),
                    if (m.description.isNotEmpty)
                      SliverToBoxAdapter(child: _desc(m, g)),
                    if (m.genres.isNotEmpty)
                      SliverToBoxAdapter(child: _genres(m, g)),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 8, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _chLoading
                                    ? 'Chapter'
                                    : '${_chs.length} chapter',
                                style: TextStyle(
                                  color: g.tx,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: _newestFirst
                                  ? 'Terbaru dulu'
                                  : 'Terlama dulu',
                              onPressed: () =>
                                  setState(() {
                                final p = ReaderPrefs.instance;
                                p.update(() => p.newestFirst = !p.newestFirst);
                              }),
                              icon: const Icon(Icons.swap_vert_rounded),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_chLoading)
                      SliverToBoxAdapter(child: _Note('Memuat chapter…', g.mu))
                    else if (_chs.isEmpty)
                      SliverToBoxAdapter(
                        child: _Note(
                          'Belum ada chapter berbahasa Indonesia/Inggris yang bisa dibaca di sini.',
                          g.mu,
                        ),
                      )
                    else
                      SliverList(
                        delegate: SliverChildBuilderDelegate((context, i) {
                          final real = _newestFirst ? _chs.length - 1 - i : i;
                          return _chapter(list[i], real, m, g);
                        }, childCount: list.length),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 96)),
                  ],
                ],
              ),
              _fab(g),
            ],
          );
        },
      ),
    );
  }

  // Kartu chapter: "Bab 8 - judul", lalu "IN - 30/08/2026 • Halaman: 6".
  // Halaman cuma muncul kalau chapter dibuka tapi belum dibaca sampai habis.
  Widget _chapter(MangaChapter c, int real, Manga m, GColors g) {
    final rs = ReadStore.instance;
    final done = rs.isRead(m.id, c.id);
    final pg = rs.pageOf(m.id, c.id); // null = belum dibuka atau sudah tamat
    final sub = [
      [
        if (c.lang.isNotEmpty) _bhs(c.lang),
        if (c.at != null) _tgl(c.at),
      ].join(' - '),
      if (pg != null) 'Halaman: ${pg + 1}',
    ].where((e) => e.isNotEmpty).join(' • ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 5),
      child: Opacity(
        // redup cuma kalau sudah tamat dibaca
        opacity: done ? 0.45 : 1,
        child: Material(
          color: g.sf,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: g.ln),
          ),
          child: InkWell(
            onTap: () => _read(real),
            onLongPress: () => rs.toggleRead(m.id, c.id),
            onSecondaryTap: () => rs.toggleRead(m.id, c.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: g.tx,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (sub.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              sub,
                              style: TextStyle(color: g.mu, fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (done)
                    Icon(Icons.check_rounded, size: 18, color: g.tx),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Tombol mengambang ala Tachiyomi: "▶ Mulai" / "▶ Lanjut", mengecil jadi ▶ saat scroll turun.
  Widget _fab(GColors g) {
    if (_chLoading || _chs.isEmpty) return const SizedBox.shrink();
    final started = ReadStore.instance.of(widget.mid)?.lastId.isNotEmpty == true;
    final on = Theme.of(context).colorScheme.onPrimary;
    return Positioned(
      right: 16,
      // navigasi bawah sudah disembunyikan di halaman judul, jadi tombol turun
      bottom: 20 + MediaQuery.of(context).viewPadding.bottom,
      child: Material(
        color: g.ac,
        elevation: 4,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _read(_resumeIndex()),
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

  Widget _top(Manga m, GColors g) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: m.cover.isEmpty
              ? null
              : () => zoomCover(context, m.title, m.cover),
          child: SizedBox(
            width: 110,
            height: 160,
            child: CoverBox(name: m.title, url: m.cover),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                m.title,
                style: TextStyle(
                  color: g.tx,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              for (final r in <(String, String)>[
                ('Pengarang', m.author),
                ('Artis', m.artist == m.author ? '' : m.artist),
                ('Status', m.status),
                ('Sumber', mangaSiteName(m.id)),
              ])
                if (r.$2.isNotEmpty)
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

  // simpan ke kategori sekaligus masuk Koleksi kalau belum
  Future<void> _categories(Manga m) async {
    final key = CategoryStore.keyOf(mid: m.id);
    final ids = await pickCategories(
      context,
      key,
      fresh: !widget.store.isFavManga(m.id),
    );
    if (ids == null) return;
    CategoryStore.instance.setOf(key, ids);
    if (!widget.store.isFavManga(m.id)) widget.store.toggleFavManga(m);
  }

  // 3 tombol ikon: favorit, buka di web, dan logo web sumber
  Widget _actions(Manga m, bool fav, GColors g) {
    final web = mangaWebUrl(m.id);
    final host = Uri.tryParse(web)?.host ?? '';
    ButtonStyle st(bool on) => IconButton.styleFrom(
      foregroundColor: on ? g.ac : g.tx,
      backgroundColor: on ? g.ac2 : null,
      side: BorderSide(color: on ? g.ac : g.ln),
      visualDensity: VisualDensity.compact,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Row(
        children: [
          IconButton.outlined(
            style: st(fav),
            onPressed: () => widget.fromCari && !fav
                ? _categories(m)
                : widget.store.toggleFavManga(m),
            onLongPress: () => _categories(m),
            icon: Icon(
              fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            ),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: 'Buka di web',
            style: st(false),
            onPressed: () => openUrl(web),
            icon: const Icon(Icons.public_rounded),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: mangaSiteName(m.id),
            child: Container(
              width: 40,
              height: 40,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: g.ln),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.network(
                  'https://www.google.com/s2/favicons?domain=$host&sz=64',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      Icon(Icons.language_rounded, size: 18, color: g.mu),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _desc(Manga m, GColors g) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          m.description,
          maxLines: _fullDesc ? null : 4,
          overflow: _fullDesc ? TextOverflow.visible : TextOverflow.ellipsis,
          style: TextStyle(color: g.tx, fontSize: 13, height: 1.45),
        ),
        if (m.description.length > 180)
          TextButton(
            onPressed: () => setState(() => _fullDesc = !_fullDesc),
            child: Text(_fullDesc ? 'Sembunyikan' : 'Selengkapnya'),
          ),
      ],
    ),
  );

  Widget _genres(Manga m, GColors g) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final x in m.genres)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: g.sf,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: g.ln),
            ),
            child: Text(x, style: TextStyle(color: g.tx, fontSize: 12)),
          ),
      ],
    ),
  );
}

class _Note extends StatelessWidget {
  final String text;
  final Color color;
  const _Note(this.text, this.color);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
    child: Text(text, style: TextStyle(color: color)),
  );
}
