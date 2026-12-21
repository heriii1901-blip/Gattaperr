import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/manga_models.dart';
import '../services/sources/manga/hub.dart';
import '../state/read_store.dart';
import '../state/reader_prefs.dart';

/// Pembaca manga layar penuh.
/// Mode: ltr, rtl, vertical (per halaman), webtoon, gap (webtoon berjarak).
/// Mode diingat per judul; pengaturan lain (ReaderPrefs) berlaku untuk semua judul.
/// Cubit untuk zoom.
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
  final _prefs = ReaderPrefs.instance;
  final TransformationController _zoom = TransformationController();
  int _fingers = 0;
  bool _zoomed = false;

  bool get _strip => _mode == 'webtoon' || _mode == 'gap'; // gulir bersambung
  bool get _lock => _zoomed || _fingers > 1;
  Color get _bg => const [Colors.black, Color(0xFF2B2B2B), Colors.white][_prefs.bg];
  Color get _fg => _prefs.bg == 2 ? Colors.black : Colors.white;

  @override
  void initState() {
    super.initState();
    _sc.addListener(_onScroll);
    _zoom.addListener(_onZoom);
    _prefs.addListener(_onPrefs);
    _applySystem();
    _load();
  }

  @override
  void dispose() {
    _prefs.removeListener(_onPrefs);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const []);
    _zoom.dispose();
    _sc.dispose();
    _pc?.dispose();
    super.dispose();
  }

  void _onPrefs() {
    if (!mounted) return;
    _applySystem();
    setState(() {});
  }

  void _applySystem() {
    SystemChrome.setEnabledSystemUIMode(
      _prefs.fullscreen && !_ui
          ? SystemUiMode.immersiveSticky
          : SystemUiMode.edgeToEdge,
    );
    SystemChrome.setPreferredOrientations(switch (_prefs.orient) {
      1 => const [DeviceOrientation.portraitUp],
      2 => const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
      _ => const [],
    });
  }

  void _toggleUi() {
    setState(() => _ui = !_ui);
    _applySystem();
  }

  void _onZoom() {
    final z = _zoom.value.getMaxScaleOnAxis() > 1.01;
    if (z != _zoomed) setState(() => _zoomed = z);
  }

  MangaChapter get _ch => widget.chapters[_idx];

  Future<void> _load() async {
    final gen = ++_gen;
    final c = _ch;
    final rs = ReadStore.instance;
    final resume = rs.resumePage(widget.manga.id, c.id);
    rs.open(widget.manga, c);
    _marked = false;
    _zoom.value = Matrix4.identity();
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
    if (!_strip || _pages.isEmpty || !_sc.hasClients) return;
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
    _zoom.value = Matrix4.identity();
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
    final at = _page;
    _zoom.value = Matrix4.identity();
    setState(() {
      _mode = m;
      if (!_strip && _pages.isNotEmpty) {
        _pc = PageController(initialPage: at.clamp(0, _pages.length - 1));
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old?.dispose();
      if (mounted && _strip) _seek(at);
    });
  }

  void _goChapter(int d) {
    final n = _idx + d;
    if (n < 0 || n >= widget.chapters.length) return;
    setState(() => _idx = n);
    _load();
  }

  void _turn(int d) {
    _zoom.value = Matrix4.identity();
    if (_strip) {
      // webtoon: gulir 3/4 layar
      if (!_sc.hasClients) return;
      final t = _sc.offset + d * MediaQuery.sizeOf(context).height * .75;
      _sc.animateTo(
        t.clamp(0.0, _sc.position.maxScrollExtent),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
      return;
    }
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
    if (_strip) {
      if (_sc.hasClients) {
        final max = _sc.position.maxScrollExtent;
        _sc.jumpTo(_pages.length > 1 ? max * t / (_pages.length - 1) : 0);
      }
    } else {
      _pc?.jumpToPage(t);
    }
    setState(() => _page = t);
  }

  // zona ketuk: -1 mundur, 1 maju, 0 buka menu
  int _zone(Offset o) {
    final size = MediaQuery.sizeOf(context);
    final x = o.dx / size.width;
    final y = o.dy / size.height;
    var z = 0;
    switch (_prefs.tap) {
      case 0: // kiri-kanan
        z = x < 1 / 3 ? -1 : (x > 2 / 3 ? 1 : 0);
      case 1: // bentuk L
        if (y < 1 / 3) {
          z = -1;
        } else if (y > 2 / 3) {
          z = 1;
        } else {
          z = x < 1 / 3 ? -1 : (x > 2 / 3 ? 1 : 0);
        }
      case 2: // kindle: atas menu, tepi kiri mundur, sisanya maju
        z = y < 1 / 4 ? 0 : (x < 1 / 3 ? -1 : 1);
    }
    if (_mode == 'rtl') z = -z;
    return _prefs.invertTap ? -z : z;
  }

  void _tap(TapUpDetails d) {
    final z = _ui ? 0 : _zone(d.globalPosition);
    if (z == 0) {
      _toggleUi();
    } else {
      _turn(z);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: Stack(
        children: [
          Positioned.fill(child: _filtered(_body())),
          if (_prefs.dim > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: _prefs.dim),
                ),
              ),
            ),
          if (_prefs.showPage && !_ui && _status == 'done') _pageNumber(),
          _topBar(),
          _bottomBar(),
        ],
      ),
    );
  }

  Widget _filtered(Widget child) {
    var w = child;
    if (_prefs.gray) {
      w = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.2126, 0.7152, 0.0722, 0, 0, //
          0.2126, 0.7152, 0.0722, 0, 0, //
          0.2126, 0.7152, 0.0722, 0, 0, //
          0, 0, 0, 1, 0,
        ]),
        child: w,
      );
    }
    if (_prefs.invert) {
      w = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          -1, 0, 0, 0, 255, //
          0, -1, 0, 0, 255, //
          0, 0, -1, 0, 255, //
          0, 0, 0, 1, 0,
        ]),
        child: w,
      );
    }
    return w;
  }

  Widget _pageNumber() => Positioned(
    left: 0,
    right: 0,
    bottom: 6,
    child: IgnorePointer(
      child: Center(
        child: Text(
          '${_page + 1} / ${_pages.length}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            shadows: [Shadow(blurRadius: 3, color: Colors.black)],
          ),
        ),
      ),
    ),
  );

  Widget _body() {
    if (_status == 'loading') {
      return const Center(child: CircularProgressIndicator());
    }
    if (_status == 'error') {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Gagal memuat halaman.', style: TextStyle(color: _fg)),
            const SizedBox(height: 10),
            FilledButton(onPressed: _load, child: const Text('Coba lagi')),
          ],
        ),
      );
    }
    return Listener(
      onPointerDown: (_) => setState(() => _fingers++),
      onPointerUp: (_) => setState(() => _fingers--),
      onPointerCancel: (_) => setState(() => _fingers--),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapUp: _tap,
        child: InteractiveViewer(
          transformationController: _zoom,
          minScale: 1,
          maxScale: 4,
          panEnabled: _zoomed,
          child: _strip ? _list() : _paged(),
        ),
      ),
    );
  }

  Widget _list() {
    final size = MediaQuery.sizeOf(context);
    final pad = size.width * _prefs.side / 100;
    return ListView.builder(
      controller: _sc,
      physics: _lock ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.zero,
      cacheExtent: size.height * 3,
      itemCount: _pages.length + 1,
      itemBuilder: (_, i) => i < _pages.length
          ? Padding(
              padding: EdgeInsets.fromLTRB(
                pad,
                0,
                pad,
                _mode == 'gap' ? 16 : 0,
              ),
              child: _Pic(
                key: ValueKey(_pages[i]),
                url: _pages[i],
                fill: true,
                color: _fg,
                headers: mangaHeaders(widget.manga.id),
              ),
            )
          : _end(),
    );
  }

  Widget _paged() {
    final wide = _prefs.fitWidth && _mode != 'vertical';
    return PageView.builder(
      key: ValueKey('$_idx-$_mode'),
      controller: _pc,
      scrollDirection: _mode == 'vertical' ? Axis.vertical : Axis.horizontal,
      reverse: _mode == 'rtl',
      physics: _lock ? const NeverScrollableScrollPhysics() : null,
      itemCount: _pages.length + 1,
      onPageChanged: _onPage,
      itemBuilder: (_, i) {
        if (i >= _pages.length) return _end();
        final pic = _Pic(
          key: ValueKey(_pages[i]),
          url: _pages[i],
          fill: wide,
          color: _fg,
          headers: mangaHeaders(widget.manga.id),
        );
        if (!wide) return SizedBox.expand(child: pic);
        return LayoutBuilder(
          builder: (_, c) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: Center(child: pic),
            ),
          ),
        );
      },
    );
  }

  // ---------- lembar pengaturan ----------
  static const _modes = {
    'ltr': 'Geser kiri ke kanan',
    'rtl': 'Geser kanan ke kiri (manga)',
    'vertical': 'Geser atas-bawah',
    'webtoon': 'Webtoon',
    'gap': 'Webtoon berjarak',
  };

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => ListenableBuilder(
        listenable: _prefs,
        builder: (ctx, _) => StatefulBuilder(
          builder: (ctx, refresh) {
            Widget title(String t) => Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 6),
              child: Text(
                t,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            );
            Widget chips<T>(Map<T, String> m, T now, void Function(T) pick) =>
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final e in m.entries)
                      ChoiceChip(
                        label: Text(e.value),
                        selected: e.key == now,
                        onSelected: (_) => pick(e.key),
                      ),
                  ],
                );
            Widget toggle(String t, bool v, void Function(bool) set) =>
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t),
                  value: v,
                  onChanged: (x) => _prefs.update(() => set(x)),
                );
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * .7,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title('Mode baca (judul ini)'),
                    chips(_modes, _mode, (m) {
                      _setMode(m);
                      refresh(() {});
                    }),
                    if (_mode == 'ltr' || _mode == 'rtl') ...[
                      title('Ukuran gambar'),
                      chips(
                        {false: 'Muat layar', true: 'Lebar penuh'},
                        _prefs.fitWidth,
                        (v) => _prefs.update(() => _prefs.fitWidth = v),
                      ),
                    ],
                    if (_strip) ...[
                      title('Jarak pinggir: ${_prefs.side}%'),
                      Slider(
                        max: 25,
                        divisions: 5,
                        value: _prefs.side.toDouble(),
                        onChanged: (v) =>
                            _prefs.update(() => _prefs.side = v.round()),
                      ),
                    ],
                    title('Zona ketuk'),
                    chips(
                      {0: 'Kiri-kanan', 1: 'Bentuk L', 2: 'Kindle', 3: 'Mati'},
                      _prefs.tap,
                      (v) => _prefs.update(() => _prefs.tap = v),
                    ),
                    toggle(
                      'Balik arah ketuk',
                      _prefs.invertTap,
                      (v) => _prefs.invertTap = v,
                    ),
                    title('Latar'),
                    chips(
                      {0: 'Hitam', 1: 'Abu', 2: 'Putih'},
                      _prefs.bg,
                      (v) => _prefs.update(() => _prefs.bg = v),
                    ),
                    title('Rotasi'),
                    chips(
                      {0: 'Otomatis', 1: 'Potret', 2: 'Lanskap'},
                      _prefs.orient,
                      (v) => _prefs.update(() => _prefs.orient = v),
                    ),
                    title('Redupkan layar'),
                    Slider(
                      max: .7,
                      value: _prefs.dim,
                      onChanged: (v) => _prefs.update(() => _prefs.dim = v),
                    ),
                    toggle(
                      'Layar penuh',
                      _prefs.fullscreen,
                      (v) => _prefs.fullscreen = v,
                    ),
                    toggle(
                      'Nomor halaman',
                      _prefs.showPage,
                      (v) => _prefs.showPage = v,
                    ),
                    toggle('Hitam putih', _prefs.gray, (v) => _prefs.gray = v),
                    toggle(
                      'Balik warna',
                      _prefs.invert,
                      (v) => _prefs.invert = v,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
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
              style: TextStyle(
                color: _fg,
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
              Text('Ini chapter terakhir.', style: TextStyle(color: _fg)),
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
              IconButton(
                tooltip: 'Pengaturan baca',
                icon: const Icon(Icons.tune_rounded, color: Colors.white),
                onPressed: _openSettings,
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
  final bool fill; // true = lebar penuh, false = muat di layar
  final Color color; // warna teks sesuai latar
  final Map<String, String> headers; // Referer dll sesuai web sumbernya
  const _Pic({
    super.key,
    required this.url,
    required this.fill,
    required this.color,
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
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.refresh_rounded, color: widget.color),
                SizedBox(height: 6),
                Text(
                  'Gagal memuat. Ketuk untuk ulang.',
                  style: TextStyle(color: widget.color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
