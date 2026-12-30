import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

/// Situs sumber dibuka di dalam app.
class WebSourcePage extends StatefulWidget {
  final String title, url;
  const WebSourcePage({super.key, required this.title, required this.url});

  @override
  State<WebSourcePage> createState() => _WebSourcePageState();
}

class _WebSourcePageState extends State<WebSourcePage> {
  InAppWebViewController? _c;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (done, _) async {
      if (done) return;
      final nav = Navigator.of(context);
      if (await _c?.canGoBack() ?? false) {
        _c!.goBack();
      } else {
        nav.pop();
      }
    },
    child: Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(widget.title),
      ),
      body: InAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(widget.url)),
        onWebViewCreated: (c) => _c = c,
      ),
    ),
  );
}
