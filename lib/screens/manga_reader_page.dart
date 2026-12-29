import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/manga_models.dart';
import '../services/sources/manga/hub.dart';
import '../state/read_store.dart';
import '../state/reader_prefs.dart';
import '../widgets/comic_loader.dart';

/// Pembaca manga layar penuh.
/// Mode: ltr, rtl, vertical (per halaman), webtoon, gap (webtoon berjarak).
/// Mode baca dan pengaturan lain (ReaderPrefs) berlaku untuk semua judul.
/// Cubit untuk zoom.
/// Chapter menyambung: chapter berikutnya dimuat otomatis menjelang akhir.
const _panel = Color(0xF022242B);

/// Satu chapter yang sudah dimuat di reader.
class _Seg {
  final int ch; // indeks di daftar chapter
  final List<String> pages;
  _Seg(this.ch, this.pages);
}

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
  late String _mode = ReaderPrefs.instance.mode;
  // Urutan item di reader: halaman chapter A, kartu pemisah, halaman B, dst.
  final List<_Seg> _segs = [];
  int _seg = 0; // chapter yang sedang dilihat (indeks _segs)
  bool _appending = false;
  bool _appendError = false;
  final Map<int, GlobalKey> _keys = {}; // posisi item di mode webtoon
  final GlobalKey _listKey = GlobalKey();
  bool _seeking = false;
  int _seekId = 0;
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
  bool _autoPanel = false; // panel gulir otomatis di bawah judul
  Timer? _auto;
  int _speed = 3; // 1 (pelan) - 10 (cepat)
  int _ticks = 0;

  bool get _strip => _mode == 'webtoon' || _mode == 'gap'; // gulir bersambung
  bool get _lock => _zoomed || _fingers > 1;
  Color get _bg => const [Colors.black, Color(0xFF2B2B2B), Colors.white][_prefs.bg];
  Color get _fg => _prefs.bg == 2 ? Colors.black : Colors.white;

  List<String> get _pages => _seg < _segs.length ? _segs[_seg].pages : const [];
  int get _count => _segs.fold(0, (n, s) => n + s.pages.length + 1);

  // posisi item pertama milik chapter ke-s
  int _baseOf(int s) =>
      _segs.take(s).fold(0, (n, x) => n + x.pages.length + 1);

  // posisi item -> (chapter, halaman). halaman == jumlah halaman: kartu pemisah
  (int, int) _at(int flat) {
    var rest = flat;
    for (var s = 0; s < _segs.length; s++) {
      final n = _segs[s].pages.length;
      if (rest <= n) return (s, rest);
      rest -= n + 1;
    }
    return (_segs.length - 1, _segs.last.pages.length);
  }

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
    _auto?.cancel();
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

  void _setAuto(bool on) {
    _auto?.cancel();
    _auto = null;
    _ticks = 0;
    if (on) {
      _auto = Timer.periodic(const Duration(milliseconds: 16), (_) => _autoStep());
      _ui = false;
      _applySystem();
    }
    setState(() {});
  }

  // berhenti sementara selama menu terbuka atau layar disentuh
  void _autoStep() {
    if (_ui || _fingers > 0 || _zoomed || _status != 'done') return;
    if (_strip) {
      if (!_sc.hasClients) return;
      final max = _sc.position.maxScrollExtent;
      if (_sc.offset < max) {
        _sc.jumpTo((_sc.offset + _speed * .6).clamp(0.0, max));
      }
    } else if (++_ticks >= (11 - _speed) * 60) {
      _ticks = 0; // per halaman: ganti tiap beberapa detik
      _turn(1);
    }
  }

  Future<void> _openWeb() async {
    final ok = await launchUrl(
      Uri.parse(mangaWebUrl(widget.manga.id)),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak bisa membuka web')),
      );
    }
  }

  void _openChapters() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListView.builder(
        itemCount: widget.chapters.length,
        itemBuilder: (_, i) {
          final n = widget.chapters.length - 1 - i; // terbaru di atas
          final c = widget.chapters[n];
          return ListTile(
            selected: n == _idx,
            title: Text(c.label, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: ReadStore.instance.isRead(widget.manga.id, c.id)
                ? const Icon(Icons.check_rounded, size: 18)
                : null,
            onTap: () {
              Navigator.pop(ctx);
              _goChapter(n - _idx);
            },
          );
        },
      ),
    );
  }

  void _openModes() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in _modes.entries)
              ListTile(
                title: Text(e.value),
                trailing: e.key == _mode
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () {
                  Navigator.pop(ctx);
                  _setMode(e.key);
                },
              ),
          ],
        ),
      ),
    );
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
    _seekId++;
    _seeking = false;
    setState(() {
      _status = 'loading';
      _segs.clear();
      _keys.clear();
      _seg = 0;
      _page = 0;
      _appending = false;
      _appendError = false;
    });
    try {
      final p = await mangaPages(c.id);
      if (!mounted || gen != _gen) return;
      if (p.isEmpty) throw Exception('kosong');
      final start = resume.clamp(0, p.length - 1);
      final old = _pc;
      setState(() {
        _segs.add(_Seg(_idx, p));
        _page = start;
        _pc = PageController(initialPage: start);
        _status = 'done';
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        old?.dispose();
        if (!mounted || gen != _gen) return;
        if (_strip && start > 0) {
          _seekStrip(start);
        } else if (_sc.hasClients) {
          _sc.jumpTo(0);
        }
        _maybeAppend(start);
      });
    } catch (_) {
      if (!mounted || gen != _gen) return;
      setState(() => _status = 'error');
    }
  }

  // menjelang akhir chapter terakhir yang dimuat -> ambil chapter berikutnya
  void _maybeAppend(int page) {
    if (_appendError || _segs.isEmpty || _seg != _segs.length - 1) return;
    if (page >= _pages.length - 4) _append();
  }

  Future<void> _append() async {
    if (_appending || _segs.isEmpty) return;
    final next = _segs.last.ch + 1;
    if (next >= widget.chapters.length) return;
    final gen = _gen;
    setState(() {
      _appending = true;
      _appendError = false;
    });
    try {
      final p = await mangaPages(widget.chapters[next].id);
      if (!mounted || gen != _gen) return;
      if (p.isEmpty) throw Exception('kosong');
      setState(() {
        _segs.add(_Seg(next, p));
        _appending = false;
      });
    } catch (_) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _appending = false;
        _appendError = true;
      });
    }
  }

  void _markRead() {
    if (_marked) return;
    _marked = true;
    ReadStore.instance.markRead(widget.manga.id, _ch.id);
  }

  // dipanggil tiap item yang sedang dilihat berubah
  void _visit(int flat) {
    if (_segs.isEmpty) return;
    final (s, local) = _at(flat);
    final seg = _segs[s];
    final last = seg.pages.length - 1;
    final p = local > last ? last : local;
    final changed = seg.ch != _idx;
    if (changed) {
      // lewat ke chapter berikutnya: chapter lama dianggap selesai
      if (seg.ch > _idx) _markRead();
      _idx = seg.ch;
      _marked = false;
      ReadStore.instance.open(widget.manga, _ch);
    }
    if (changed || p != _page) {
      setState(() {
        _seg = s;
        _page = p;
      });
      ReadStore.instance.savePage(widget.manga.id, p);
    }
    if (local >= last) _markRead();
    _maybeAppend(p);
  }

  // webtoon: halaman yang berada di tengah layar
  void _onScroll() {
    if (!_strip || _seeking || _segs.isEmpty || !_sc.hasClients) return;
    final box = _listKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final mid = box.size.height / 2;
    for (final e in _keys.entries) {
      final item = e.value.currentContext?.findRenderObject() as RenderBox?;
      if (item == null || !item.attached || !item.hasSize) continue;
      final top = item.localToGlobal(Offset.zero, ancestor: box).dy;
      if (top <= mid && mid < top + item.size.height) {
        _visit(e.key);
        return;
      }
    }
  }

  // loncat ke item tertentu di mode webtoon (tinggi gambar tidak seragam)
  void _seekStrip(int flat) {
    final id = ++_seekId;
    var tries = 0;
    _seeking = true;
    void step() {
      if (!mounted || id != _seekId) return;
      if (!_sc.hasClients || ++tries > 30) {
        _seeking = false;
        return;
      }
      final target = _keys[flat]?.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target);
        _seeking = false;
        return;
      }
      // belum dibangun: dekati dulu pakai item terdekat yang sudah ada
      int? near;
      for (final e in _keys.entries) {
        if (e.value.currentContext == null) continue;
        if (near == null || (e.key - flat).abs() < (near - flat).abs()) {
          near = e.key;
        }
      }
      if (near != null) {
        final item = _keys[near]!.currentContext!.findRenderObject() as RenderBox;
        final to = _sc.offset + (flat - near) * item.size.height;
        _sc.jumpTo(to.clamp(0.0, _sc.position.maxScrollExtent));
      }
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => step())
        ..scheduleFrame();
    }

    step();
  }

  void _onPage(int i) {
    _zoom.value = Matrix4.identity();
    _visit(i);
    final (s, local) = _at(i);
    final pages = _segs[s].pages;
    for (final k in [local + 1, local + 2]) {
      if (k < pages.length) {
        precacheImage(
          NetworkImage(pages[k], headers: mangaHeaders(widget.manga.id)),
          context,
        ).catchError((Object _) {});
      }
    }
  }

  void _setMode(String m) {
    if (m == _mode) return;
    _prefs.update(() => _prefs.mode = m);
    final old = _pc;
    final at = _baseOf(_seg) + _page;
    _zoom.value = Matrix4.identity();
    setState(() {
      _mode = m;
      if (!_strip && _segs.isNotEmpty) {
        _pc = PageController(initialPage: at);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old?.dispose();
      if (mounted && _strip) _seekStrip(at);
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
    if (t < 0 || t >= _count) return;
    pc.animateToPage(
      t,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  // geser bar progres -> loncat ke halaman p (0-based) di chapter ini
  void _seek(int p) {
    if (_pages.isEmpty) return;
    final t = p.clamp(0, _pages.length - 1);
    final flat = _baseOf(_seg) + t;
    if (!_strip) {
      _pc?.jumpToPage(flat);
      return;
    }
    _seekStrip(flat);
    setState(() => _page = t);
    ReadStore.instance.savePage(widget.manga.id, t);
    if (t == _pages.length - 1) _markRead();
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
      key: _listKey,
      controller: _sc,
      physics: _lock ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.zero,
      cacheExtent: size.height * 3,
      itemCount: _count,
      itemBuilder: (_, i) {
        final (s, local) = _at(i);
        final pages = _segs[s].pages;
        return KeyedSubtree(
          key: _keys.putIfAbsent(i, GlobalKey.new),
          child: local < pages.length
              ? Padding(
                  padding: EdgeInsets.fromLTRB(
                    pad,
                    0,
                    pad,
                    _mode == 'gap' ? 16 : 0,
                  ),
                  child: _Pic(
                    key: ValueKey(pages[local]),
                    crop: _prefs.crop,
                    sidesOnly: true,
                    url: pages[local],
                    fill: true,
                    color: _fg,
                    headers: mangaHeaders(widget.manga.id),
                  ),
                )
              : _end(s),
        );
      },
    );
  }

  Widget _paged() {
    final wide = _prefs.fitWidth && _mode != 'vertical';
    return PageView.builder(
      key: ValueKey('$_gen-$_mode'),
      controller: _pc,
      scrollDirection: _mode == 'vertical' ? Axis.vertical : Axis.horizontal,
      reverse: _mode == 'rtl',
      physics: _lock ? const NeverScrollableScrollPhysics() : null,
      itemCount: _count,
      onPageChanged: _onPage,
      itemBuilder: (_, i) {
        final (s, local) = _at(i);
        final pages = _segs[s].pages;
        if (local >= pages.length) return _end(s);
        final pic = _Pic(
          key: ValueKey(pages[local]),
          crop: _prefs.crop,
          url: pages[local],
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
                    toggle(
                      'Potong pinggiran kosong',
                      _prefs.crop,
                      (v) => _prefs.crop = v,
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

  // kartu pemisah antar chapter
  Widget _end(int s) {
    final ch = _segs[s].ch;
    final hasNext = ch + 1 < widget.chapters.length;
    final loaded = s + 1 < _segs.length;
    final bold = TextStyle(
      color: _fg,
      fontSize: 16,
      fontWeight: FontWeight.w700,
    );
    return SizedBox(
      height: 240,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Selesai: ${widget.chapters[ch].short}', style: bold),
            const SizedBox(height: 14),
            if (!hasNext) ...[
              Text('Ini chapter terakhir.', style: TextStyle(color: _fg)),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Kembali ke daftar chapter'),
              ),
            ] else ...[
              Text(
                'Berikutnya: ${widget.chapters[ch + 1].short}',
                style: TextStyle(color: _fg),
              ),
              if (!loaded) ...[
                const SizedBox(height: 12),
                if (_appendError)
                  FilledButton(
                    onPressed: _append,
                    child: const Text('Coba lagi'),
                  )
                else if (_appending)
                  const CircularProgressIndicator()
                else
                  FilledButton(
                    onPressed: _append,
                    child: const Text('Muat chapter berikutnya'),
                  ),
              ],
            ],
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
          color: _panel,
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 6),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 6),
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
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          _ch.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
              ),
              IconButton(
                tooltip: 'Gulir otomatis',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _autoPanel
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: Colors.white,
                ),
                onPressed: () => setState(() => _autoPanel = !_autoPanel),
              ),
              if (_autoPanel) ...[
                SwitchListTile(
                  title: const Text(
                    'Gulir otomatis',
                    style: TextStyle(color: Colors.white),
                  ),
                  value: _auto != null,
                  onChanged: _setAuto,
                ),
                Slider(
                  min: 1,
                  max: 10,
                  divisions: 9,
                  value: _speed.toDouble(),
                  onChanged: (v) => setState(() => _speed = v.round()),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  // lima tombol: daftar chapter, web, potong pinggiran, mode baca, pengaturan
  Widget _toolbar() {
    Widget b(IconData i, String tip, VoidCallback f, [bool on = false]) =>
        IconButton(
          tooltip: tip,
          iconSize: 26,
          icon: Icon(i, color: on ? const Color(0xFF8AB4F8) : Colors.white),
          onPressed: f,
        );
    return Container(
      color: _panel,
      padding: EdgeInsets.fromLTRB(
        8,
        8,
        8,
        8 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          b(Icons.format_list_numbered_rounded, 'Daftar chapter', _openChapters),
          b(Icons.public_rounded, 'Buka di web', _openWeb),
          b(
            Icons.crop_rounded,
            'Potong pinggiran',
            () => _prefs.update(() => _prefs.crop = !_prefs.crop),
            _prefs.crop,
          ),
          b(Icons.menu_book_rounded, 'Mode baca', _openModes),
          b(Icons.settings_outlined, 'Pengaturan', _openSettings),
        ],
      ),
    );
  }

  // Bar bawah ala Tachiyomi: tombol chapter di kiri-kanan bar progres.
  // Muncul/hilang kalau layar diketuk (bukan saat digeser).
  Widget _bottomBar() {
    final rtl = _mode == 'rtl';
    final prevOk = _idx > 0;
    final nextOk = _idx + 1 < widget.chapters.length;
    final total = _pages.length;
    final ready = _status == 'done' && total > 0;
    const bg = _panel;

    Widget side(IconData icon, bool ok, int d, String tip) => Material(
      color: bg,
      shape: const CircleBorder(),
      child: IconButton(
        iconSize: 28,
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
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
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(26),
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
                                trackHeight: 16,
                                thumbShape: const _BarThumb(),
                                tickMarkShape: const RoundSliderTickMarkShape(
                                  tickMarkRadius: 2,
                                ),
                                overlayShape: SliderComponentShape.noOverlay,
                                activeTrackColor: const Color(0xFF0B459A),
                                inactiveTrackColor: const Color(0xFF3A4766),
                                activeTickMarkColor: const Color(0xFFAFC6F5),
                                inactiveTickMarkColor: const Color(0xFFAFC6F5),
                                thumbColor: const Color(0xFFAFC6F5),
                              ),
                              child: Slider(
                                value: ready
                                    ? _page.clamp(0, total - 1).toDouble()
                                    : 0,
                                min: 0,
                                max: total > 1 ? (total - 1).toDouble() : 1,
                                divisions: total > 1 && total <= 30
                                    ? total - 1
                                    : null,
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
              _toolbar(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Gagang bar progres berbentuk garis tegak.
class _BarThumb extends SliderComponentShape {
  const _BarThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(6, 40);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: 5, height: 40),
        const Radius.circular(3),
      ),
      Paint()..color = sliderTheme.thumbColor ?? Colors.white,
    );
  }
}

/// Satu gambar halaman. Gagal dimuat -> ketuk untuk ulang.
class _Pic extends StatefulWidget {
  final String url;
  final bool fill; // true = lebar penuh, false = muat di layar
  final Color color; // warna teks sesuai latar
  final bool crop; // buang pinggiran putih/hitam
  final bool sidesOnly; // webtoon: cukup kiri-kanan
  final Map<String, String> headers; // Referer dll sesuai web sumbernya
  const _Pic({
    super.key,
    required this.url,
    required this.fill,
    required this.color,
    this.crop = false,
    this.sidesOnly = false,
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
    final normal = Image.network(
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
                child: ComicLoader(
                  color: widget.color,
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
    if (!widget.crop) return normal;
    return _Cropped(
      image: NetworkImage(widget.url, headers: widget.headers),
      fill: fill,
      sidesOnly: widget.sidesOnly,
      fallback: normal,
    );
  }
}

/// Gambar tanpa pinggiran polos. Selama belum siap, tampilkan gambar biasa.
class _Cropped extends StatefulWidget {
  final ImageProvider image;
  final bool fill, sidesOnly;
  final Widget fallback;
  const _Cropped({
    required this.image,
    required this.fill,
    required this.sidesOnly,
    required this.fallback,
  });
  @override
  State<_Cropped> createState() => _CroppedState();
}

class _CroppedState extends State<_Cropped> {
  ImageStream? _stream;
  late final _listener = ImageStreamListener(_ready, onError: (_, __) {});
  ui.Image? _img;
  Rect? _src;

  @override
  void initState() {
    super.initState();
    _stream = widget.image.resolve(ImageConfiguration.empty)
      ..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _img?.dispose();
    super.dispose();
  }

  Future<void> _ready(ImageInfo info, bool _) async {
    final img = info.image.clone();
    info.dispose();
    final data = await img.toByteData();
    if (!mounted || data == null) {
      img.dispose();
      return;
    }
    final w = img.width, h = img.height;
    int lum(int x, int y) {
      final o = (y * w + x) * 4;
      return (data.getUint8(o) + data.getUint8(o + 1) + data.getUint8(o + 2)) ~/
          3;
    }

    bool plain(int v) => v > 240 || v < 15;
    bool col(int x) {
      final first = lum(x, 0);
      if (!plain(first)) return false;
      for (var y = 0; y < h; y += 6) {
        if ((lum(x, y) - first).abs() > 20) return false;
      }
      return true;
    }

    bool row(int y) {
      final first = lum(0, y);
      if (!plain(first)) return false;
      for (var x = 0; x < w; x += 6) {
        if ((lum(x, y) - first).abs() > 20) return false;
      }
      return true;
    }

    // paling banyak 25% tiap sisi, biar halaman kosong tidak hilang
    var l = 0, r = w, t = 0, b = h;
    while (l < w ~/ 4 && col(l)) {
      l++;
    }
    while (r > w - w ~/ 4 && col(r - 1)) {
      r--;
    }
    if (!widget.sidesOnly) {
      while (t < h ~/ 4 && row(t)) {
        t++;
      }
      while (b > h - h ~/ 4 && row(b - 1)) {
        b--;
      }
    }
    setState(() {
      _img?.dispose();
      _img = img;
      _src = Rect.fromLTRB(
        l.toDouble(),
        t.toDouble(),
        r.toDouble(),
        b.toDouble(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final img = _img, src = _src;
    if (img == null || src == null) return widget.fallback;
    final box = AspectRatio(
      aspectRatio: src.width / src.height,
      child: CustomPaint(painter: _CropPainter(img, src)),
    );
    return widget.fill ? box : Center(child: box);
  }
}

class _CropPainter extends CustomPainter {
  final ui.Image img;
  final Rect src;
  const _CropPainter(this.img, this.src);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    img,
    src,
    Offset.zero & size,
    Paint()..filterQuality = FilterQuality.medium,
  );

  @override
  bool shouldRepaint(_CropPainter old) => old.img != img || old.src != src;
}
