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

class _WatchPageState extends State<WatchPage> {
  late int _ep;
  late Future<OtakuStream> _f;
  bool _full = false;
  bool _fs = false; // layar penuh
  String? _override;

  @override
  void initState() {
    super.initState();
    _play(widget.epNo);
  }

  @override
  void dispose() {
    // Keluar dari halaman saat layar penuh: kembalikan tampilan normal
    if (_fs) _applyFs(false);
    super.dispose();
  }

  void _applyFs(bool v) {
    SystemChrome.setEnabledSystemUIMode(
      v ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
    SystemChrome.setPreferredOrientations(
      v
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : DeviceOrientation.values,
    );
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
    // situs yang gagal ikut ditampilkan beserta alasannya
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => ListView(
        children: [
          for (final m in s.mirrors)
            if ((m['url'] ?? '').isNotEmpty)
              ListTile(
                leading: const Icon(Icons.dns_rounded),
                title: Text(m['name'] ?? 'Server'),
                selected: (_override ?? s.streamUrl) == m['url'],
                onTap: () {
                  Navigator.pop(context);
                  setState(() => _override = m['url']);
                },
              )
            else
              ListTile(
                enabled: false,
                leading: const Icon(Icons.error_outline_rounded),
                title: Text('${m['name']} gagal'),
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
        appBar: _fs ? null : AppBar(title: Text('Episode $_ep')),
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
              onPressed: () =>
                  _say('Pilihan kualitas belum ada. Coba menu di pemutar.'),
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
    return Opacity(
      opacity: done && no != _ep ? .45 : 1,
      child: Material(
        color: no == _ep ? g.ac2 : g.sf,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(14),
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
