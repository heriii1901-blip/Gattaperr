import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Pembuka umum untuk sumber yang belum punya scraper.
class WebSourcePage extends StatefulWidget {
  final String title;
  final String url;
  const WebSourcePage({super.key, required this.title, required this.url});

  @override
  State<WebSourcePage> createState() => _WebSourcePageState();
}

class _WebSourcePageState extends State<WebSourcePage> {
  InAppWebViewController? _web;
  double _progress = 0;

  Future<void> _back() async {
    final nav = Navigator.of(context);
    if (await _web?.canGoBack() ?? false) {
      await _web!.goBack();
    } else {
      nav.pop();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(widget.title),
            leading: IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(context).pop(),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                onPressed: () => _web?.reload(),
              ),
              IconButton(
                icon: const Icon(Icons.open_in_browser_rounded),
                onPressed: () => launchUrl(Uri.parse(widget.url),
                    mode: LaunchMode.externalApplication),
              ),
            ],
          ),
          body: Column(
            children: [
              if (_progress < 1) LinearProgressIndicator(value: _progress),
              Expanded(
                child: InAppWebView(
                  initialUrlRequest: URLRequest(url: WebUri(widget.url)),
                  initialSettings: InAppWebViewSettings(
                    javaScriptCanOpenWindowsAutomatically: false,
                    useShouldOverrideUrlLoading: true,
                  ),
                  shouldOverrideUrlLoading: (_, action) async {
                    final scheme = action.request.url?.scheme;
                    return scheme == 'http' || scheme == 'https'
                        ? NavigationActionPolicy.ALLOW
                        : NavigationActionPolicy.CANCEL;
                  },
                  onWebViewCreated: (c) => _web = c,
                  onProgressChanged: (_, p) {
                    if (mounted) setState(() => _progress = p / 100);
                  },
                ),
              ),
            ],
          ),
        ),
      );
}
