import 'dart:math' as math;

import 'package:flutter/services.dart'
    show
        Clipboard,
        ClipboardData,
        DeviceOrientation,
        SystemChrome,
        SystemUiMode;
import 'package:material_ui/material_ui.dart';

import '../data/media_models.dart';
import '../services/sources/otakudesu.dart';
import '../state/watch_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'player_page.dart';

class WatchPage extends StatefulWidget {
  final AnimeDetailData anime;
  final List<EpisodeItem> eps;
  final int epNo;
  const WatchPage({
    super.key,
    required this.anime,
    required this.eps,
    required this.epNo,
  });

  @override
  State<WatchPage> createState() => _WatchPageState();
}

class _WatchPageState extends State<WatchPage> with WidgetsBindingObserver {
  late int _ep;
  late Future<OtakuStream> _f;
  bool _full = false;
  bool _fs = false; // layar penuh
  String? _override;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _play(widget.epNo);
  }

  @override
  void dispose() {
    // Keluar dari halaman saat layar penuh: kembalikan tampilan normal
    WidgetsBinding.instance.removeObserver(this);
    if (_fs) {
      _fs = false; // supaya timer rotasi di _applyFs tidak mengunci lagi
      _applyFs(false);
    }
    super.dispose();
  }

  // keluar app saat layar penuh: langsung balikin ke tampilan normal
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _setFs(false);
    } else if (state == AppLifecycleState.resumed && !_fs) {
      _applyFs(false);
    }
  }

  void _applyFs(bool v) {
    SystemChrome.setEnabledSystemUIMode(
      v ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
    if (v) {
      // paksa HP miring dulu (satu arah), baru boleh dibalik kiri/kanan
      SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft]);
      Future<void>.delayed(const Duration(milliseconds: 700), () {
        if (_fs) {
          SystemChrome.setPreferredOrientations([
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]);
        }
      });
    } else {
      // daftar kosong = ikut pengaturan HP (termasuk kunci rotasi)
      SystemChrome.setPreferredOrientations(const []);
    }
  }

  void _setFs(bool v) {
    if (_fs == v) return;
    setState(() => _fs = v);
    _applyFs(v);
  }

  void _play(int no) {
    _ep = no;
    _override = null;
    _f = otakudesuStream(widget.anime, no);
  }

  void _say(String t) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(t)));

  // Nomor episode sebelum (-1) / sesudah (+1) episode yang lagi diputar
  int? _near(int d) {
    final nos = [for (final e in widget.eps) e.no]..sort();
    final i = nos.indexOf(_ep);
    final j = i + d;
    return (i < 0 || j < 0 || j >= nos.length) ? null : nos[j];
  }

  // Kualitas dibaca dari nama server (mis. "720p"). Kosong kalau sumbernya tidak menyebut.
  String? _qOf(Map<String, String> m) {
    final r = RegExp(
      r'(\d{3,4})\s*p',
      caseSensitive: false,
    ).firstMatch('${m['name']}');
    return r == null ? null : '${r.group(1)}p';
  }

  void _quality(OtakuStream s) {
    final by = <String, Map<String, String>>{};
    for (final m in s.mirrors) {
      if ((m['url'] ?? '').isEmpty) continue;
      final q = _qOf(m);
      if (q != null) by.putIfAbsent(q, () => m);
    }
    if (by.isEmpty) {
      _say('Sumber ini belum kasih pilihan kualitas. Coba ganti Stream.');
      return;
    }
    int n(String q) => int.parse(q.replaceAll('p', ''));
    final qs = by.keys.toList()..sort((a, b) => n(b).compareTo(n(a)));
    final now = _override ?? s.streamUrl;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => ListView(
        shrinkWrap: true,
        children: [
          for (final q in qs)
            ListTile(
              leading: const Icon(Icons.high_quality_rounded),
              title: Text(q),
              selected: by[q]!['url'] == now,
              onTap: () {
                Navigator.pop(context);
                setState(() => _override = by[q]!['url']);
              },
            ),
        ],
      ),
    );
  }

  void _download(OtakuStream s) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => ListView(
      children: [
        for (final q in s.download.values)
          if (q is Map)
            for (final l in (q['download_links'] as List? ?? const []))
              ListTile(
                title: Text('${q['quality']} - ${l['host']}'),
                subtitle: Text('${q['size']}'),
                onTap: () => openUrl('${l['link']}'),
              ),
      ],
    ),
  );

  void _servers(OtakuStream s) {
    // nama asal situs disembunyikan: semua server diberi nomor Stream 1, 2, 3, dst.
    final ok = [
      for (final m in s.mirrors)
        if ((m['url'] ?? '').isNotEmpty) m,
    ];
    final bad = [
      for (final m in s.mirrors)
        if ((m['url'] ?? '').isEmpty) m,
    ];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => ListView(
        shrinkWrap: true,
        children: [
          for (final (i, m) in ok.indexed)
            ListTile(
              leading: const Icon(Icons.dns_rounded),
              title: Text('Stream ${i + 1}'),
              selected: (_override ?? s.streamUrl) == m['url'],
              onTap: () {
                Navigator.pop(context);
                setState(() => _override = m['url']);
              },
            ),
          for (final m in bad)
            ListTile(
              enabled: false,
              leading: const Icon(Icons.error_outline_rounded),
              title: const Text('Stream tidak tersedia'),
              subtitle: Text(m['error'] ?? ''),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    final a = widget.anime;
    final size = MediaQuery.sizeOf(context);
    final h = math.min(size.width * 9 / 16, size.height * .5);
    return PopScope(
      // Tombol kembali saat layar penuh = keluar layar penuh dulu
      canPop: !_fs,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _setFs(false);
      },
      child: Scaffold(
        backgroundColor: _fs ? Colors.black : null,
        appBar: _fs ? null : AppBar(title: Text('Eps $_ep')),
        body: FutureBuilder<OtakuStream>(
          future: _f,
          builder: (context, snap) {
            final ready = snap.connectionState == ConnectionState.done;
            final s = ready ? snap.data : null;
            // Pemutar selalu di posisi yang sama di pohon widget (Stack),
            // jadi masuk/keluar layar penuh tidak memuat ulang video.
            return Stack(
              children: [
                Positioned.fill(
                  child: _fs
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: EdgeInsets.only(top: h),
                          child: _info(g, a, s, size),
                        ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  bottom: _fs ? 0 : null,
                  height: _fs ? null : h,
                  child: Container(
                    color: Colors.black,
                    child: s != null
                        ? PlayerPage(
                            key: ValueKey('$_ep-${_override ?? ''}'),
                            embedded: true,
                            title: s.title,
                            url: _override ?? s.streamUrl,
                            referer: s.referer,
                            aid: a.aid,
                            epNo: _ep,
                            animeTitle: a.title,
                            cover: a.cover,
                            full: _fs,
                            onFullscreen: () => _setFs(!_fs),
                            onPrev: _near(-1) == null
                                ? null
                                : () => setState(() => _play(_near(-1)!)),
                            onNext: _near(1) == null
                                ? null
                                : () => setState(() => _play(_near(1)!)),
                          )
                        : Center(
                            child: ready
                                ? Text(
                                    'Gagal ambil video: ${snap.error}',
                                    style: const TextStyle(color: Colors.white),
                                  )
                                : const CircularProgressIndicator(),
                          ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _info(GColors g, AnimeDetailData a, OtakuStream? s, Size size) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              avatar: const Icon(Icons.high_quality_rounded),
              label: const Text('Kualitas'),
              onPressed: s == null ? null : () => _quality(s),
            ),
            ActionChip(
              avatar: const Icon(Icons.dns_rounded),
              label: const Text('Server'),
              onPressed: s == null ? null : () => _servers(s),
            ),
            ActionChip(
              avatar: const Icon(Icons.download_rounded),
              label: const Text('Download'),
              onPressed: s == null ? null : () => _download(s),
            ),
            ActionChip(
              avatar: const Icon(Icons.share_rounded),
              label: const Text('Bagikan'),
              onPressed: s == null
                  ? null
                  : () async {
                      await Clipboard.setData(ClipboardData(text: s.streamUrl));
                      if (mounted) _say('Link disalin');
                    },
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            SizedBox(
              width: 52,
              height: 52,
              child: CoverBox(name: a.title, url: a.cover, radius: 26),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                a.title,
                style: TextStyle(
                  color: g.tx,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          a.description,
          maxLines: _full ? null : 3,
          overflow: _full ? null : TextOverflow.ellipsis,
          style: TextStyle(color: g.tx, fontSize: 13),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _full = !_full),
            child: Text(_full ? 'Sembunyikan' : 'Selengkapnya'),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _near(-1) == null
                    ? null
                    : () => setState(() => _play(_near(-1)!)),
                icon: const Icon(Icons.skip_previous_rounded, size: 18),
                label: const Text('Eps sebelumnya'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _near(1) == null
                    ? null
                    : () => setState(() => _play(_near(1)!)),
                icon: const Icon(Icons.skip_next_rounded, size: 18),
                label: const Text('Eps berikutnya'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: WatchStore.instance,
          builder: (context, _) => GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: size.width >= 700 ? 10 : 5,
            childAspectRatio: 1.6,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [for (final e in widget.eps) _pill(e.no, g)],
          ),
        ),
      ],
    );
  }

  Widget _pill(int no, GColors g) {
    final w = WatchStore.instance.get(widget.anime.aid, no);
    final done = w?.done ?? false;
    final seen = done || (w?.seen ?? false) || (w?.progress ?? 0) > 0;
    return Opacity(
      opacity: seen && no != _ep ? .45 : 1,
      child: Material(
        color: no == _ep ? g.ac2 : g.sf,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: () => setState(() => _play(no)),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Text(
                    '$no',
                    style: TextStyle(color: g.tx, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              LinearProgressIndicator(
                value: done ? 1 : (w?.progress ?? 0),
                minHeight: 4,
                color: Colors.red,
                backgroundColor: g.ln,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
