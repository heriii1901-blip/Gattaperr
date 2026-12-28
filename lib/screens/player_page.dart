import 'dart:async';
import 'dart:collection';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

import '../state/watch_store.dart';

// Disuntik ke halaman dan semua iframe:
// - cari <video> asli (durasi >= 120 detik, di bawah itu dianggap iklan)
// - lanjutkan dari posisi terakhir
// - lapor posisi/durasi/status ke Flutter tiap 0,5 detik
// - terima perintah dari Flutter: play, pause, seek, rate
String _tracker(int start) => '''
(function () {
  var isTop = window === window.top;
  function vid() {
    var all = document.querySelectorAll('video');
    for (var i = 0; i < all.length; i++) {
      var v = all[i];
      if (isFinite(v.duration) && v.duration >= 120) return v;
    }
    return null;
  }
  function kids(msg) {
    var f = document.querySelectorAll('iframe');
    for (var i = 0; i < f.length; i++) {
      try { f[i].contentWindow.postMessage(msg, '*'); } catch (e) {}
    }
  }
  window.addEventListener('message', function (e) {
    var d = e.data;
    if (!d || typeof d !== 'object') return;
    if (d.gattaper) {
      if (isTop && window.flutter_inappwebview) {
        window.flutter_inappwebview.callHandler(
          'progress', d.pos, d.dur, !!d.paused, d.rate);
      }
      return;
    }
    if (d.gattaperCmd) {
      var v = vid();
      if (v) {
        if (d.gattaperCmd === 'play') v.play();
        else if (d.gattaperCmd === 'pause') v.pause();
        else if (d.gattaperCmd === 'seek') v.currentTime = d.val;
        else if (d.gattaperCmd === 'rate') v.playbackRate = d.val;
      }
      kids(d);
    }
  });
  var sought = false;
  var hid = false;
  setInterval(function () {
    var v = vid();
    if (!v) return;
    v.controls = false;
    if (!hid) {
      hid = true;
      // sembunyikan kontrol bawaan pemutar situs (nama kelas pemutar yang umum)
      var s = document.createElement('style');
      s.textContent = 'video::-webkit-media-controls{display:none!important}.jw-controls,.jw-display-container,.vjs-control-bar,.vjs-big-play-button,.plyr__controls,.plyr__control--overlaid,.dplayer-controller,.art-bottom,.fp-controls{display:none!important}';
      (document.head || document.documentElement).appendChild(s);
    }
    if (!sought) {
      sought = true;
      if ($start > 0 && $start < v.duration - 5) v.currentTime = $start;
    }
    window.top.postMessage({
      gattaper: 1, pos: v.currentTime, dur: v.duration,
      paused: v.paused, rate: v.playbackRate
    }, '*');
  }, 500);
})();
''';

// Paksa iframe dan video mengisi penuh kotak pemutar (tanpa celah hitam)
const _fit = '''
(function () {
  var css = 'html,body{margin:0!important;padding:0!important;width:100%!important;height:100%!important;background:#000!important;overflow:hidden!important}video{width:100%!important;height:100%!important;object-fit:contain!important}';
  if (window === window.top) {
    css += 'iframe{position:fixed!important;top:0!important;left:0!important;width:100%!important;height:100%!important;border:0!important}';
  }
  var s = document.createElement('style');
  s.textContent = css;
  (document.head || document.documentElement).appendChild(s);
})();
''';

// Host iklan yang umum dipakai situs streaming: permintaannya diblokir
final List<ContentBlocker> _adBlock = [
  for (final h in const [
    'doubleclick',
    'popads',
    'popcash',
    'propellerads',
    'adsterra',
    'exoclick',
    'juicyads',
    'clickadu',
    'hilltopads',
    'monetag',
    'adcash',
    'onclickads',
    'popunder',
  ])
    ContentBlocker(
      trigger: ContentBlockerTrigger(urlFilter: '.*$h.*'),
      action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
    ),
];

String _fmt(double s) {
  final t = s.isFinite && s > 0 ? s.floor() : 0;
  final h = t ~/ 3600;
  final m = (t % 3600) ~/ 60;
  final sec = t % 60;
  final mm = m.toString().padLeft(h > 0 ? 2 : 1, '0');
  final ss = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

class PlayerPage extends StatefulWidget {
  final String title;
  final String url;
  final int aid;
  final int epNo;
  final String animeTitle;
  final String cover;
  final bool embedded;
  final String referer;

  /// Status layar penuh dan tombolnya dipegang halaman induk (WatchPage)
  final bool full;
  final VoidCallback? onFullscreen;
  /// null = tidak ada episode sebelumnya / berikutnya
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  const PlayerPage({
    super.key,
    required this.title,
    required this.url,
    required this.aid,
    required this.epNo,
    required this.animeTitle,
    required this.cover,
    this.embedded = false,
    this.referer = '',
    this.full = false,
    this.onFullscreen,
    this.onPrev,
    this.onNext,
  });

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  String? _host;
  late final int _start;
  InAppWebViewController? _web;

  double _pos = 0, _dur = 0, _rate = 1;
  bool _paused = true;
  bool _show = true; // kontrol sedang tampil
  bool _hostUi = false; // user memilih kontrol bawaan situs
  bool _drag = false;
  double _dragVal = 0;
  Timer? _hide;
  // penanda +10/-10: total detik, arah, dan titik sentuhan untuk animasi
  Timer? _markTimer;
  int _mark = 0;
  int _tapId = 0;
  Offset? _tapAt;
  bool _ended = false; // supaya pindah episode cuma sekali
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);

  // Kontrol sendiri baru muncul setelah <video> asli ketemu.
  // Sebelum itu (tombol play situs, splash) WebView tetap bisa disentuh.
  bool get _has => _dur > 0;

  // Dibuat sekali supaya WebView tidak ikut dibangun ulang tiap 0,5 detik
  late final Widget _view = _buildWeb();

  @override
  void initState() {
    super.initState();
    final w = WatchStore.instance.get(widget.aid, widget.epNo);
    _start = (w == null || w.done) ? 0 : w.pos.floor();
    // Catat ke riwayat setelah frame pertama selesai digambar
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WatchStore.instance.record(
        widget.aid,
        widget.epNo,
        widget.animeTitle,
        widget.cover,
      );
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    _markTimer?.cancel();
    super.dispose();
  }

  void _cmd(String c, [num v = 0]) => _web?.evaluateJavascript(
    source: "window.postMessage({gattaperCmd:'$c',val:$v},'*')",
  );

  void _arm() {
    _hide?.cancel();
    if (_show && !_paused) {
      _hide = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _show = false);
      });
    }
  }

  void _toggleShow() {
    setState(() => _show = !_show);
    _arm();
  }

  void _playPause() {
    _cmd(_paused ? 'play' : 'pause');
    setState(() => _paused = !_paused);
    _arm();
  }

  void _skip(double sec) {
    final t = (_pos + sec).clamp(0.0, _dur).toDouble();
    _cmd('seek', t);
    _markTimer?.cancel();
    setState(() {
      _pos = t;
      // skip beruntun ke arah yang sama dijumlah: +10, +20, +30
      _mark = _mark.sign == sec.sign ? _mark + sec.toInt() : sec.toInt();
    });
    _markTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) {
        setState(() {
          _mark = 0;
          _tapAt = null;
        });
      }
    });
    _arm(); // kontrol tetap tampil/sembunyi seperti sebelumnya
  }

  void _onProgress(List<dynamic> args) {
    final pos = (args[0] as num).toDouble();
    final dur = (args[1] as num).toDouble();
    final paused = args.length > 2 && args[2] == true;
    final rate = args.length > 3 && args[3] is num
        ? (args[3] as num).toDouble()
        : 1.0;
    if (!mounted) return;
    final wasPaused = _paused;
    setState(() {
      _pos = pos;
      _dur = dur;
      _paused = paused;
      _rate = rate;
    });
    // Muncul-hilang kontrol mengikuti status play/pause dari video
    if (wasPaused != paused) {
      if (paused) {
        setState(() => _show = true);
        _hide?.cancel();
      } else {
        _arm();
      }
    }
    // Episode habis: tandai selesai lalu lanjut otomatis
    if (!_ended && !_drag && dur > 0 && pos >= dur - 1.5) {
      _ended = true;
      WatchStore.instance.saveProgress(widget.aid, widget.epNo, pos, dur);
      widget.onNext?.call();
      return;
    }
    // Simpan progres tiap >= 2 detik (bukan tiap laporan)
    if (!paused && DateTime.now().difference(_lastSave).inSeconds >= 2) {
      _lastSave = DateTime.now();
      WatchStore.instance.saveProgress(widget.aid, widget.epNo, pos, dur);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: widget.embedded
          ? null
          : AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              title: Text(widget.title, style: const TextStyle(fontSize: 14)),
            ),
      body: SafeArea(
        top: !widget.embedded,
        bottom: !widget.embedded,
        child: Stack(
          children: [
            Positioned.fill(child: _view),
            if (_has && !_hostUi) Positioned.fill(child: _controls()),
            if (_has && _hostUi)
              Positioned(
                top: 4,
                right: 4,
                child: IconButton(
                  tooltip: 'Pakai kontrol sendiri',
                  color: Colors.white70,
                  icon: const Icon(Icons.tune_rounded),
                  onPressed: () => setState(() => _hostUi = false),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _slot(Widget? child) => SizedBox(width: 52, child: child);

  Widget _controls() {
    final cur = (_drag ? _dragVal : _pos).clamp(0.0, _dur).toDouble();
    const white = Colors.white;
    return Stack(
      children: [
        // Latar gelap tipis, hanya saat kontrol tampil
        if (_show)
          const Positioned.fill(
            child: IgnorePointer(child: ColoredBox(color: Color(0x66000000))),
          ),
        // Lapisan sentuh: ketuk = tampil/sembunyi,
        // ketuk dua kali kiri/kanan = mundur/maju 10 detik
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, c) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleShow,
              onDoubleTapDown: (d) {
                _tapAt = d.localPosition;
                _tapId++;
                _skip(d.localPosition.dx < c.maxWidth / 2 ? -10 : 10);
              },
              onDoubleTap: () {},
            ),
          ),
        ),
        // Riak di titik yang diketuk dua kali
        if (_tapAt != null)
          Positioned(
            left: _tapAt!.dx - 70,
            top: _tapAt!.dy - 70,
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(_tapId),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 450),
                curve: Curves.easeOut,
                builder: (_, v, _) => Opacity(
                  opacity: (1 - v) * .45,
                  child: Transform.scale(
                    scale: .25 + v * .75,
                    child: const SizedBox(
                      width: 140,
                      height: 140,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: white,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        // Play/pause dan kawan-kawan: selalu persis di tengah pemutar.
        // Slot episode sebelum/berikut tetap makan tempat walau kosong.
        if (_show)
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _slot(
                  widget.onPrev == null
                      ? null
                      : IconButton(
                          tooltip: 'Episode sebelumnya',
                          iconSize: 30,
                          color: white,
                          icon: const Icon(Icons.skip_previous_rounded),
                          onPressed: widget.onPrev,
                        ),
                ),
                _slot(
                  IconButton(
                    iconSize: 34,
                    color: white,
                    icon: const Icon(Icons.replay_10_rounded),
                    onPressed: () => _skip(-10),
                  ),
                ),
                SizedBox(
                  width: 80,
                  child: IconButton(
                    iconSize: 56,
                    color: white,
                    icon: Icon(
                      _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    ),
                    onPressed: _playPause,
                  ),
                ),
                _slot(
                  IconButton(
                    iconSize: 34,
                    color: white,
                    icon: const Icon(Icons.forward_10_rounded),
                    onPressed: () => _skip(10),
                  ),
                ),
                _slot(
                  widget.onNext == null
                      ? null
                      : IconButton(
                          tooltip: 'Episode berikutnya',
                          iconSize: 30,
                          color: white,
                          icon: const Icon(Icons.skip_next_rounded),
                          onPressed: widget.onNext,
                        ),
                ),
              ],
            ),
          ),
        // +10 / -10 di posisi tetap, tampil walau kontrol sedang sembunyi
        if (_mark != 0)
          Center(
            child: IgnorePointer(
              child: Transform.translate(
                offset: Offset(_mark < 0 ? -66 : 66, -40),
                child: Text(
                  _mark > 0 ? '+$_mark' : '$_mark',
                  style: const TextStyle(
                    color: white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    shadows: [Shadow(blurRadius: 6, color: Colors.black)],
                  ),
                ),
              ),
            ),
          ),
        // Tombol atas dan bawah
        if (_show)
          Positioned.fill(
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      tooltip: 'Kontrol bawaan situs',
                      color: white,
                      icon: const Icon(Icons.tune_rounded),
                      onPressed: () => setState(() => _hostUi = true),
                    ),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Text(
                          _fmt(cur),
                          style: const TextStyle(color: white, fontSize: 12),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                              overlayShape: SliderComponentShape.noOverlay,
                              activeTrackColor: Colors.red,
                              inactiveTrackColor: Colors.white24,
                              thumbColor: Colors.red,
                            ),
                            child: Slider(
                              value: cur,
                              max: _dur,
                              onChangeStart: (v) {
                                _hide?.cancel();
                                setState(() {
                                  _drag = true;
                                  _dragVal = v;
                                });
                              },
                              onChanged: (v) => setState(() => _dragVal = v),
                              onChangeEnd: (v) {
                                _cmd('seek', v);
                                setState(() {
                                  _drag = false;
                                  _pos = v;
                                });
                                _arm();
                              },
                            ),
                          ),
                        ),
                        Text(
                          _fmt(_dur),
                          style: const TextStyle(color: white, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 12, right: 4),
                    child: Row(
                      children: [
                        PopupMenuButton<double>(
                          initialValue: _rate,
                          onSelected: (r) {
                            _cmd('rate', r);
                            setState(() => _rate = r);
                            _arm();
                          },
                          itemBuilder: (_) => [
                            for (final r in const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                              PopupMenuItem(value: r, child: Text('${r}x')),
                          ],
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Text(
                              '${_rate}x',
                              style: const TextStyle(
                                color: white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          color: white,
                          icon: Icon(
                            widget.full
                                ? Icons.fullscreen_exit_rounded
                                : Icons.fullscreen_rounded,
                          ),
                          onPressed: widget.onFullscreen,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
          ),
      ],
    );
  }

  Widget _buildWeb() {
    return InAppWebView(
      initialUrlRequest: URLRequest(
        url: WebUri(widget.url),
        headers: widget.referer.isEmpty ? null : {'Referer': widget.referer},
      ),
      initialUserScripts: UnmodifiableListView([
        UserScript(
          source: _tracker(_start),
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
          forMainFrameOnly: false,
        ),
        UserScript(
          source: _fit,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
          forMainFrameOnly: false,
        ),
      ]),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        useShouldOverrideUrlLoading: true,
        supportMultipleWindows: true,
        javaScriptCanOpenWindowsAutomatically: false,
        contentBlockers: _adBlock,
      ),
      onWebViewCreated: (controller) {
        _web = controller;
        controller.addJavaScriptHandler(
          handlerName: 'progress',
          callback: _onProgress,
        );
      },
      // Tahan pop-up iklan: dianggap sudah ditangani, tapi tidak dibuka
      onCreateWindow: (controller, action) async => true,
      shouldOverrideUrlLoading: (controller, action) async {
        final sch = action.request.url?.scheme ?? '';
        if (!{'http', 'https', 'about', 'data', 'blob'}.contains(sch)) {
          return NavigationActionPolicy.CANCEL;
        }
        final host = action.request.url?.host;
        if (_host != null && action.isForMainFrame && host != _host) {
          return NavigationActionPolicy.CANCEL;
        }
        return NavigationActionPolicy.ALLOW;
      },
      onLoadStop: (controller, url) => _host ??= url?.host,
    );
  }
}
