import 'package:material_ui/material_ui.dart';

import '../data/manga_models.dart';
import '../services/sources/mangadex.dart';
import '../state/app_store.dart';
import '../state/read_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'anime_detail_page.dart' show zoomCover;
import 'manga_reader_page.dart';

String _tgl(DateTime? t) => t == null ? '' : '${t.day}/${t.month}/${t.year}';

/// Halaman detail manga/manhwa/manhua: cover, info, deskripsi, genre, daftar chapter.
/// Dipakai dari Koleksi, Cari, dan Riwayat.
class MangaDetailPage extends StatefulWidget {
  final String mid;
  final AppStore store;
  final VoidCallback onBack;
  const MangaDetailPage({
    super.key,
    required this.mid,
    required this.store,
    required this.onBack,
  });

  @override
  State<MangaDetailPage> createState() => _MangaDetailPageState();
}

class _MangaDetailPageState extends State<MangaDetailPage> {
  Manga? _m;
  List<MangaChapter> _chs = []; // urut lama -> baru
  String _status = 'loading'; // loading | done | error
  bool _chLoading = true;
  bool _newestFirst = true;
  bool _fullDesc = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.mid;
    try {
      final m = await mdDetail(id);
      if (!mounted) return;
      setState(() {
        _m = m;
        _status = 'done';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = 'error');
      return;
    }
    try {
      final c = await mdChapters(id);
      if (!mounted) return;
      setState(() {
        _chs = c;
        _chLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _chLoading = false);
    }
  }

  void _read(int i) {
    final m = _m;
    if (m == null || i < 0 || i >= _chs.length) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MangaReaderPage(manga: m, chapters: _chs, index: i),
      ),
    );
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
        listenable: Listenable.merge([widget.store, ReadStore.instance]),
        builder: (context, _) {
          final fav = m != null && widget.store.isFavManga(m.id);
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 20, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: widget.onBack,
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 16,
                      ),
                      label: const Text('Kembali'),
                    ),
                  ),
                ),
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
                if (m.genres.isNotEmpty) SliverToBoxAdapter(child: _genres(m, g)),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 8, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _chLoading ? 'Chapter' : '${_chs.length} chapter',
                            style: TextStyle(
                              color: g.tx,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: _newestFirst ? 'Terbaru dulu' : 'Terlama dulu',
                          onPressed: () =>
                              setState(() => _newestFirst = !_newestFirst),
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
                      final c = list[i];
                      final real = _newestFirst ? _chs.length - 1 - i : i;
                      final done = ReadStore.instance.isRead(m.id, c.id);
                      final sub = [
                        if (c.lang.isNotEmpty) c.lang.toUpperCase(),
                        if (c.at != null) _tgl(c.at),
                      ].join(' • ');
                      return InkWell(
                        onTap: () => _read(real),
                        onLongPress: () =>
                            ReadStore.instance.toggleRead(m.id, c.id),
                        onSecondaryTap: () =>
                            ReadStore.instance.toggleRead(m.id, c.id),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.label,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: done ? g.dis : g.tx,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (sub.isNotEmpty)
                                      Text(
                                        sub,
                                        style: TextStyle(
                                          color: g.mu,
                                          fontSize: 12,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (done)
                                Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color: g.dis,
                                ),
                            ],
                          ),
                        ),
                      );
                    }, childCount: list.length),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: kNavSpace)),
              ],
            ],
          );
        },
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
              const SizedBox(height: 6),
              if (m.status.isNotEmpty)
                Text(m.status, style: TextStyle(color: g.mu)),
              Text('MangaDex', style: TextStyle(color: g.mu)),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _actions(Manga m, bool fav, GColors g) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
    child: Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        if (!_chLoading && _chs.isNotEmpty)
          FilledButton.icon(
            onPressed: () => _read(_resumeIndex()),
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: Text(
              ReadStore.instance.of(m.id)?.lastId.isNotEmpty == true
                  ? 'Lanjut ${_chs[_resumeIndex()].short}'
                  : 'Mulai baca',
            ),
          ),
        OutlinedButton.icon(
          onPressed: () => widget.store.toggleFavManga(m),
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
          onPressed: () => openUrl('https://mangadex.org/title/${m.id}'),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: const Text('MangaDex'),
          style: OutlinedButton.styleFrom(
            foregroundColor: g.tx,
            side: BorderSide(color: g.ln),
          ),
        ),
      ],
    ),
  );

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
