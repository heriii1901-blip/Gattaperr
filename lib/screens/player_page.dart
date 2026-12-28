import 'dart:async';
import 'dart:collection';

import 'package:flutter/services.dart';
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
          'progress', d.pos, d.dur, !!d.paused, d.rate, !!d.buf);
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
  // tekan tombol play situs sendiri selama belum ada video yang jalan
  var tries = 0;
  var kick = setInterval(function () {
    var all = document.querySelectorAll('video');
    for (var i = 0; i < all.length; i++) {
      if (!all[i].paused) { if (vid()) clearInterval(kick); return; }
    }
    var v = vid();
    if (v && v.currentTime > 0) { clearInterval(kick); return; }
    if (++tries > 8) { clearInterval(kick); return; }
    // utamakan tombol play milik situs, supaya tampilan pemutarnya ikut berubah
    var b = document.querySelector('.jw-icon-display,.vjs-big-play-button,.plyr__control--overlaid,.art-state,.dplayer-mobile-play,.fp-play');
    if (b && b.getClientRects().length && tries <= 3) { b.click(); return; }
    if (all.length) {
      var p = all[0].play();
      if (p && p.catch) p.catch(function () {});
    }
  }, 1000);
  setInterval(function () {
    var v = vid();
    if (!v) return;
    v.controls = false;
    // tandai video utama supaya ditaruh paling depan, menutupi sisa tampilan situs
    v.setAttribute('data-gt', '1');
    v.removeAttribute('poster');
    if (!hid) {
      hid = true;
      // sembunyikan kontrol bawaan pemutar situs (nama kelas pemutar yang umum)
      var s = document.createElement('style');
      s.textContent = 'video::-webkit-media-controls{display:none!important}.jw-controls,.jw-display-container,.vjs-control-bar,.vjs-big-play-button,.plyr__controls,.plyr__control--overlaid,.dplayer-controller,.art-bottom,.fp-controls{display:none!important}';
      s.textContent += 'video[data-gt]{position:fixed!important;top:0!important;left:0!important;width:100%!important;height:100%!important;z-index:2147483647!important;display:block!important;visibility:visible!important;opacity:1!important;transform:none!important;background:#000!important}.jw-preview,.vjs-poster,.plyr__poster,.art-poster{display:none!important}';
      (document.head || document.documentElement).appendChild(s);
    }
    if (!sought) {
      sought = true;
      if ($start > 0 && $start < v.duration - 5) v.currentTime = $start;
    }
    window.top.postMessage({
      gattaper: 1, pos: v.currentTime, dur: v.duration,
      paused: v.paused, rate: v.playbackRate,
      buf: !v.paused && (v.seeking || v.readyState < 3)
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

// Penanda "2x ▶▶▶" saat layar kanan ditahan
class _BoostBadge extends StatefulWidget {
  const _BoostBadge();

  @override
  State<_BoostBadge> createState() => _BoostBadgeState();
}

class _BoostBadgeState extends State<_BoostBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  )..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x99000000),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: AnimatedBuilder(
          animation: _anim,
          builder: (_, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '2x',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 6),
              // tiga segitiga menyala bergantian
              for (var i = 0; i < 3; i++)
                Align(
                  widthFactor: .55,
                  child: Icon(
                    Icons.play_arrow_rounded,
                    size: 18,
                    color: Colors.white.withValues(
                      alpha: (_anim.value * 3).floor() == i ? 1 : .35,
                    ),
                  ),
                ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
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
  bool _giveUp = false; // pemutar situs gagal dikuasai otomatis
  Timer? _giveUpTimer;
  bool _drag = false;
  double _dragVal = 0;
  Timer? _hide;
  // penanda +10/-10: total detik, arah, dan titik sentuhan untuk animasi
  Timer? _markTimer;
  int _mark = 0;
  int _tapId = 0;
  Offset? _tapAt;
  bool _ended = false; // supaya pindah episode cuma sekali
  double? _boostFrom; // kecepatan sebelum ditahan; null = tidak ditahan
  bool _buf = false; // video sedang memuat di tengah jalan
  // static supaya kunci tetap aktif saat pindah episode otomatis
  static bool _lock = false;
  bool get _locked => widget.full && _lock;

  @override
  void didUpdateWidget(PlayerPage old) {
    super.didUpdateWidget(old);
    if (!widget.full) _lock = false; // keluar layar penuh = kunci lepas
  }
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);

  // Sebelum <video> asli ketemu, WebView ditutup layar hitam + tombol sendiri.
  bool get _has => _dur > 0;

  // Dibuat sekali supaya WebView tidak ikut dibangun ulang tiap 0,5 detik
  late final Widget _view = _buildWeb();

  @override
  void initState() {
    super.initState();
    final w = WatchStore.instance.get(widget.aid, widget.epNo);
    _start = (w == null || (w.dur > 0 && w.pos >= w.dur - 15))
        ? 0
        : w.pos.floor();
    // video tidak ketemu juga setelah 12 detik: buka penutup biar bisa disentuh
    _giveUpTimer = Timer(const Duration(seconds: 12), () {
      if (mounted) setState(() => _giveUp = true);
    });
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
    _giveUpTimer?.cancel();
    // simpan posisi terakhir; ditunda supaya tidak membangun ulang UI saat dispose
    if (_has && _pos > 0) {
      final aid = widget.aid, ep = widget.epNo, pos = _pos, dur = _dur;
      Future.microtask(
        () => WatchStore.instance.saveProgress(aid, ep, pos, dur),
      );
    }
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
    WatchStore.instance.saveProgress(widget.aid, widget.epNo, t, _dur);
    _arm(); // kontrol tetap tampil/sembunyi seperti sebelumnya
  }

  void _startBoost() {
    if (!_has || _paused || _boostFrom != null) return;
    HapticFeedback.mediumImpact();
    _hide?.cancel();
    _cmd('rate', 2);
    setState(() {
      _boostFrom = _rate;
      _rate = 2;
      _show = false;
    });
  }

  void _endBoost() {
    final r = _boostFrom;
    if (r == null) return;
    _cmd('rate', r);
    setState(() {
      _boostFrom = null;
      _rate = r;
    });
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
      _buf = args.length > 4 && args[4] == true;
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
            if (_has) Positioned.fill(child: _controls()),
            if (!_has && !_giveUp) Positioned.fill(child: _loading()),
            if (_has && _buf)
              const Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: SizedBox(
                      width: 64,
                      height: 64,
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Tampilan sendiri selama video disiapkan, pemutar situs ada di belakangnya
  Widget _loading() => ColoredBox(
    color: Colors.black,
    child: Stack(
      children: [
        const Center(child: CircularProgressIndicator(color: Colors.white)),
        if (widget.full) Positioned(left: 16, top: 12, child: _label()),
        Positioned(
          right: 4,
          bottom: 4,
          child: IconButton(
            color: Colors.white,
            icon: Icon(
              widget.full
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
            ),
            onPressed: widget.onFullscreen,
          ),
        ),
      ],
    ),
  );

  Widget _label() => ConstrainedBox(
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width * .7,
    ),
    child: Text(
      'Eps ${widget.epNo} · ${widget.animeTitle}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 15,
        fontWeight: FontWeight.w700,
        shadows: [Shadow(blurRadius: 6, color: Colors.black)],
      ),
    ),
  );

  Widget _slot(Widget? child) => SizedBox(width: 52, child: child);

  Widget _controls() {
    final cur = (_drag ? _dragVal : _pos).clamp(0.0, _dur).toDouble();
    const white = Colors.white;
    // Terkunci: semua sentuhan diabaikan, cuma bisa memunculkan tombol buka
    if (_locked) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleShow,
        child: Stack(
          children: [
            if (_show)
              Positioned(
                left: 0,
                right: 0,
                bottom: 16,
                child: Center(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      backgroundColor: const Color(0x99000000),
                      foregroundColor: white,
                    ),
                    icon: const Icon(Icons.lock_rounded, size: 18),
                    label: const Text('Buka kunci'),
                    onPressed: () {
                      setState(() => _lock = false);
                      _arm();
                    },
                  ),
                ),
              ),
          ],
        ),
      );
    }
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
            // Listener: jari diangkat atau sentuhan batal = kecepatan balik
            builder: (context, c) => Listener(
              onPointerUp: (_) => _endBoost(),
              onPointerCancel: (_) => _endBoost(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleShow,
                onDoubleTapDown: (d) {
                  _tapAt = d.localPosition;
                  _tapId++;
                  _skip(d.localPosition.dx < c.maxWidth / 2 ? -10 : 10);
                },
                onDoubleTap: () {},
                onLongPressStart: (d) {
                  if (d.localPosition.dx > c.maxWidth / 2) _startBoost();
                },
              ),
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
        if (_boostFrom != null)
          const Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: IgnorePointer(child: Center(child: _BoostBadge())),
          ),
        // Judul (layar penuh) di kiri atas
        if (_show && widget.full)
          Positioned(left: 16, top: 12, child: IgnorePointer(child: _label())),
        // Waktu, kecepatan, layar penuh, lalu garis progres paling bawah
        if (_show)
          Positioned(
            left: widget.full ? 16 : 10,
            right: widget.full ? 16 : 10,
            bottom: widget.full ? 10 : 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(
                      '${_fmt(cur)} / ${_fmt(_dur)}',
                      style: const TextStyle(color: white, fontSize: 12),
                    ),
                    if (cur < 300)
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: white,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _skip(85),
                        child: const Text('+85 dtk'),
                      ),
                    const Spacer(),
                    if (widget.full)
                      IconButton(
                        tooltip: 'Kunci layar',
                        color: white,
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.lock_open_rounded),
                        onPressed: () {
                          setState(() {
                            _lock = true;
                            _show = true;
                          });
                          _arm();
                        },
                      ),
                    PopupMenuButton<double>(
                      tooltip: 'Kecepatan',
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
                        padding: const EdgeInsets.all(10),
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
                    IconButton(
                      color: white,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        widget.full
                            ? Icons.fullscreen_exit_rounded
                            : Icons.fullscreen_rounded,
                      ),
                      onPressed: widget.onFullscreen,
                    ),
                  ],
                ),
                SizedBox(
                  height: 20,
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
                        WatchStore.instance.saveProgress(
                          widget.aid,
                          widget.epNo,
                          v,
                          _dur,
                        );
                        _arm();
                      },
                    ),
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
