import 'package:material_ui/material_ui.dart';

import '../data/manga_models.dart';
import '../services/sources/manga/hub.dart';
import '../state/read_store.dart';

/// Pembaca manga layar penuh.
/// Mode: webtoon (scroll vertikal), rtl (per halaman, kanan ke kiri), ltr (per halaman, kiri ke kanan).
/// Pilihan mode diingat per judul. Ketuk tengah = tampil/sembunyi menu; ketuk kiri/kanan = ganti halaman.
class MangaReaderPage extends StatefulWidget {
  final Manga manga;
  final List<MangaChapter> chapters; // urut lama -> baru
  final int index;
  const MangaReaderPage({
    super.key,
    required this.manga,
    required this.chapters,
    required this.index,
  });

  @override
  State<MangaReaderPage> createState() => _MangaReaderPageState();
}

class _MangaReaderPageState extends State<MangaReaderPage> {
  late int _idx = widget.index;
  late String _mode = ReadStore.instance.modeOf(widget.manga.id);
  List<String> _pages = [];
  String _status = 'loading'; // loading | done | error
  bool _ui = false; // menu muncul kalau layar diketuk
  bool _marked = false;
  int _page = 0; // 0-based
  PageController? _pc;
  final ScrollController _sc = ScrollController();
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _sc.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _sc.dispose();
    _pc?.dispose();
    super.dispose();
  }

  MangaChapter get _ch => widget.chapters[_idx];

  Future<void> _load() async {
    final gen = ++_gen;
    final c = _ch;
    final rs = ReadStore.instance;
    final resume = rs.resumePage(widget.manga.id, c.id);
    rs.open(widget.manga, c);
    _marked = false;
    setState(() {
      _status = 'loading';
      _pages = [];
      _page = 0;
    });
    try {
      final p = await mangaPages(c.id);
      if (!mounted || gen != _gen) return;
      if (p.isEmpty) throw Exception('kosong');
      final start = resume.clamp(0, p.length - 1);
      final old = _pc;
      setState(() {
        _pages = p;
        _page = start;
        _pc = PageController(initialPage: start);
        _status = 'done';
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        old?.dispose();
        if (_sc.hasClients) _sc.jumpTo(0);
      });
    } catch (_) {
      if (!mounted || gen != _gen) return;
      setState(() => _status = 'error');
    }
  }

  void _markRead() {
    if (_marked) return;
    _marked = true;
    ReadStore.instance.markRead(widget.manga.id, _ch.id);
  }

  // webtoon: halaman diperkirakan dari posisi scroll
  void _onScroll() {
    if (_mode != 'webtoon' || _pages.isEmpty || !_sc.hasClients) return;
    final max = _sc.position.maxScrollExtent;
    if (max <= 0) return;
    final p = ((_sc.offset / max) * (_pages.length - 1)).round().clamp(
      0,
      _pages.length - 1,
    );
    if (p != _page) {
      setState(() => _page = p);
      ReadStore.instance.savePage(widget.manga.id, p);
    }
    if (_sc.offset >= max - 40) _markRead();
  }

  void _onPage(int i) {
    final last = _pages.length - 1;
    final p = i > last ? last : i;
    setState(() => _page = p);
    ReadStore.instance.savePage(widget.manga.id, p);
    if (i >= last) _markRead();
    for (final k in [i + 1, i + 2]) {
      if (k <= last) {
        precacheImage(
          NetworkImage(_pages[k], headers: mangaHeaders(widget.manga.id)),
          context,
        ).catchError((Object _) {});
      }
    }
  }

  void _setMode(String m) {
    if (m == _mode) return;
    ReadStore.instance.setMode(widget.manga.id, m);
    final old = _pc;
    setState(() {
      _mode = m;
      if (m != 'webtoon' && _pages.isNotEmpty) {
        _pc = PageController(initialPage: _page.clamp(0, _pages.length - 1));
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  void _goChapter(int d) {
    final n = _idx + d;
    if (n < 0 || n >= widget.chapters.length) return;
    setState(() => _idx = n);
    _load();
  }

  void _turn(int d) {
    final pc = _pc;
    if (pc == null || !pc.hasClients) return;
    final t = (pc.page ?? _page.toDouble()).round() + d;
    if (t < 0 || t > _pages.length) return; // _pages.length = kartu akhir chapter
    pc.animateToPage(
      t,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  // geser bar progres -> loncat ke halaman p (0-based)
  void _seek(int p) {
    if (_pages.isEmpty) return;
    final t = p.clamp(0, _pages.length - 1);
    if (_mode == 'webtoon') {
      if (_sc.hasClients) {
        final max = _sc.position.maxScrollExtent;
        _sc.jumpTo(_pages.length > 1 ? max * t / (_pages.length - 1) : 0);
      }
    } else {
      _pc?.jumpToPage(t);
    }
    setState(() => _page = t);
  }

  void _tap(TapUpDetails d) {
    final w = MediaQuery.sizeOf(context).width;
    final x = d.globalPosition.dx;
    if (_mode == 'webtoon' || (x > w / 3 && x < w * 2 / 3)) {
      setState(() => _ui = !_ui);
      return;
    }
    final left = x <= w / 3;
    final next = _mode == 'rtl' ? left : !left;
    _turn(next ? 1 : -1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: _body()),
          _topBar(),
          _bottomBar(),
        ],
      ),
    );
  }

  Widget _body() {
    if (_status == 'loading') {
      return const Center(child: CircularProgressIndicator());
    }
    if (_status == 'error') {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Gagal memuat halaman.',
              style: TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 10),
            FilledButton(onPressed: _load, child: const Text('Coba lagi')),
          ],
        ),
      );
    }
    if (_mode == 'webtoon') {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapUp: _tap,
        child: ListView.builder(
          controller: _sc,
          cacheExtent: MediaQuery.sizeOf(context).height * 3,
          itemCount: _pages.length + 1,
          itemBuilder: (_, i) => i < _pages.length
              ? _Pic(
                  key: ValueKey(_pages[i]),
                  url: _pages[i],
                  fill: true,
                  headers: mangaHeaders(widget.manga.id),
                )
              : _end(),
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapUp: _tap,
      child: PageView.builder(
        key: ValueKey('$_idx-$_mode'),
        controller: _pc,
        reverse: _mode == 'rtl',
        itemCount: _pages.length + 1,
        onPageChanged: _onPage,
        itemBuilder: (_, i) => i < _pages.length
            ? SizedBox.expand(
                child: _Pic(
                  key: ValueKey(_pages[i]),
                  url: _pages[i],
                  fill: false,
                  headers: mangaHeaders(widget.manga.id),
                ),
              )
            : _end(),
      ),
    );
  }

  // kartu di ujung chapter
  Widget _end() {
    final hasNext = _idx + 1 < widget.chapters.length;
    return SizedBox(
      height: 360,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Selesai: ${_ch.short}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            if (hasNext)
              FilledButton.icon(
                onPressed: () => _goChapter(1),
                icon: const Icon(Icons.skip_next_rounded),
                label: Text(widget.chapters[_idx + 1].short),
              )
            else
              const Text(
                'Ini chapter terakhir.',
                style: TextStyle(color: Colors.white70),
              ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Kembali ke daftar chapter'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topBar() => Positioned(
    top: 0,
    left: 0,
    right: 0,
    child: IgnorePointer(
      ignoring: !_ui,
      child: AnimatedOpacity(
        opacity: _ui ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: Container(
          color: Colors.black.withValues(alpha: .78),
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.manga.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      _ch.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Mode baca',
                icon: const Icon(Icons.tune_rounded, color: Colors.white),
                onSelected: _setMode,
                itemBuilder: (_) => [
                  CheckedPopupMenuItem<String>(
                    value: 'webtoon',
                    checked: _mode == 'webtoon',
                    child: const Text('Vertikal (webtoon)'),
                  ),
                  CheckedPopupMenuItem<String>(
                    value: 'rtl',
                    checked: _mode == 'rtl',
                    child: const Text('Halaman: kanan ke kiri (manga)'),
                  ),
                  CheckedPopupMenuItem<String>(
                    value: 'ltr',
                    checked: _mode == 'ltr',
                    child: const Text('Halaman: kiri ke kanan (manhwa/manhua)'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  // Bar bawah ala Tachiyomi: tombol chapter di kiri-kanan bar progres.
  // Muncul/hilang kalau layar diketuk (bukan saat digeser).
  Widget _bottomBar() {
    final rtl = _mode == 'rtl';
    final prevOk = _idx > 0;
    final nextOk = _idx + 1 < widget.chapters.length;
    final total = _pages.length;
    final ready = _status == 'done' && total > 0;
    const bg = Color(0xC7000000);

    Widget side(IconData icon, bool ok, int d, String tip) => Material(
      color: bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: IconButton(
        tooltip: tip,
        icon: Icon(icon, color: ok ? Colors.white : Colors.white30),
        onPressed: ok ? () => _goChapter(d) : null,
      ),
    );

    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !_ui,
        child: AnimatedOpacity(
          opacity: _ui ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              12,
              0,
              12,
              10 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Row(
              children: [
                // manga RTL: arah dibalik, chapter berikutnya ada di kiri
                side(
                  rtl ? Icons.skip_next_rounded : Icons.skip_previous_rounded,
                  rtl ? nextOk : prevOk,
                  rtl ? 1 : -1,
                  rtl ? 'Chapter berikutnya' : 'Chapter sebelumnya',
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      children: [
                        Text(
                          ready ? '${rtl ? total : _page + 1}' : '',
                          style: const TextStyle(color: Colors.white),
                        ),
                        Expanded(
                          child: Directionality(
                            textDirection: rtl
                                ? TextDirection.rtl
                                : TextDirection.ltr,
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 6,
                                ),
                                overlayShape: SliderComponentShape.noOverlay,
                                activeTrackColor: Colors.white,
                                inactiveTrackColor: Colors.white24,
                                thumbColor: Colors.white,
                              ),
                              child: Slider(
                                value: ready
                                    ? _page.clamp(0, total - 1).toDouble()
                                    : 0,
                                min: 0,
                                max: total > 1 ? (total - 1).toDouble() : 1,
                                onChanged: ready && total > 1
                                    ? (v) => _seek(v.round())
                                    : null,
                              ),
                            ),
                          ),
                        ),
                        Text(
                          ready ? '${rtl ? _page + 1 : total}' : '',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                side(
                  rtl ? Icons.skip_previous_rounded : Icons.skip_next_rounded,
                  rtl ? prevOk : nextOk,
                  rtl ? -1 : 1,
                  rtl ? 'Chapter sebelumnya' : 'Chapter berikutnya',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Satu gambar halaman. Gagal dimuat -> ketuk untuk ulang.
class _Pic extends StatefulWidget {
  final String url;
  final bool fill; // true = lebar penuh (webtoon), false = muat di layar (per halaman)
  final Map<String, String> headers; // Referer dll sesuai web sumbernya
  const _Pic({
    super.key,
    required this.url,
    required this.fill,
    required this.headers,
  });
  @override
  State<_Pic> createState() => _PicState();
}

class _PicState extends State<_Pic> {
  int _try = 0;

  @override
  Widget build(BuildContext context) {
    final fill = widget.fill;
    return Image.network(
      widget.url,
      key: ValueKey(_try),
      headers: widget.headers,
      width: fill ? double.infinity : null,
      fit: fill ? BoxFit.fitWidth : BoxFit.contain,
      loadingBuilder: (_, child, p) => p == null
          ? child
          : SizedBox(
              height: fill ? 420 : null,
              child: Center(
                child: CircularProgressIndicator(
                  value: p.expectedTotalBytes == null
                      ? null
                      : p.cumulativeBytesLoaded / p.expectedTotalBytes!,
                ),
              ),
            ),
      errorBuilder: (_, __, ___) => GestureDetector(
        onTap: () => setState(() => _try++),
        child: SizedBox(
          height: fill ? 300 : null,
          child: const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.refresh_rounded, color: Colors.white70),
                SizedBox(height: 6),
                Text(
                  'Gagal memuat. Ketuk untuk ulang.',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
