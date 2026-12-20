import 'dart:collection';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

import '../state/watch_store.dart';

// Disuntik ke halaman dan semua iframe: cari <video>, lanjutkan, lalu lapor posisinya
String _tracker(int start) => '''
(function () {
  if (window === window.top) {
    window.addEventListener('message', function (e) {
      var d = e.data;
      if (d && d.gattaper && window.flutter_inappwebview) {
        window.flutter_inappwebview.callHandler('progress', d.pos, d.dur);
      }
    });
  }
  var sought = false;
  setInterval(function () {
    var v = document.querySelector('video');
    // durasi pendek dianggap iklan
    if (!v || v.paused || !isFinite(v.duration) || v.duration < 120) return;
    if (!sought) {
      sought = true;
      if ($start > 0 && $start < v.duration - 5) {
        v.currentTime = $start;
        return;
      }
    }
    window.top.postMessage(
      { gattaper: 1, pos: v.currentTime, dur: v.duration }, '*');
  }, 2000);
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

class PlayerPage extends StatefulWidget {
  final String title;
  final String url;
  final int aid;
  final int epNo;
  final String animeTitle;
  final String cover;
  final bool embedded;
  final String referer;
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
  });

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  String? _host;
  late final int _start;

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
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: widget.embedded ? null : AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title, style: const TextStyle(fontSize: 14)),
      ),
      body: SafeArea(
        top: !widget.embedded,
        bottom: !widget.embedded,
        child: InAppWebView(
          initialUrlRequest: URLRequest(
            url: WebUri(widget.url),
            headers: widget.referer.isEmpty
                ? null
                : {'Referer': widget.referer},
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
            controller.addJavaScriptHandler(
              handlerName: 'progress',
              callback: (args) {
                WatchStore.instance.saveProgress(
                  widget.aid,
                  widget.epNo,
                  (args[0] as num).toDouble(),
                  (args[1] as num).toDouble(),
                );
              },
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
        ),
      ),
    );
  }
}
