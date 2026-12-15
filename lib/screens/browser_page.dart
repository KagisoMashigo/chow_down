import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../import/page_reader.dart';
import '../ui/look.dart';
import '../ui/native.dart';

/// A small browser, for sites that only open for people and for looking around. The person
/// visits the page, and the recipe is read from what's in front of them when they ask.
class BrowserPage extends StatefulWidget {
  const BrowserPage({super.key, required this.url});

  final Uri url;

  @override
  State<BrowserPage> createState() => _BrowserPageState();
}

class _BrowserPageState extends State<BrowserPage> {
  late final WebViewController _web;
  late Uri _url = widget.url;
  int _progress = 0;
  bool _reading = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) => _update(() => _progress = p),
          onUrlChange: (c) => _update(() => _url = Uri.tryParse(c.url ?? '') ?? _url),
          onNavigationRequest: (request) {
            // Sites like to push their own apps. Stay here.
            final scheme = Uri.tryParse(request.url)?.scheme;
            return const {'http', 'https', 'about', 'blob', 'data'}.contains(scheme)
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(widget.url);
    // Swipe from the edge to go back a page, as in Safari.
    final platform = _web.platform;
    if (platform is WebKitWebViewController) platform.setAllowsBackForwardNavigationGestures(true);
  }

  void _update(VoidCallback change) {
    if (mounted) setState(change);
  }

  Future<void> _grab() async {
    setState(() => _reading = true);
    FoundRecipe? found;
    try {
      final result = await _web.runJavaScriptReturningResult('document.documentElement.outerHTML');
      var source = result.toString();
      // Android hands it over as a JSON string, iOS as it is.
      if (defaultTargetPlatform == TargetPlatform.android && source.startsWith('"')) {
        source = jsonDecode(source) as String;
      }
      found = readPage(source, _url);
    } catch (e) {
      debugPrint('Browser: $e');
    }
    if (!mounted) return;
    if (found != null) {
      HapticFeedback.mediumImpact();
      Navigator.pop(context, found);
      return;
    }
    setState(() => _reading = false);
    context.say('No recipe found on this page. Open a recipe and try again.');
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) async {
      if (popped) return;
      if (await _web.canGoBack()) {
        _web.goBack();
      } else if (context.mounted) {
        Navigator.pop(context);
      }
    },
    child: Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _url.host.replaceFirst('www.', ''),
          style: display(18, weight: FontWeight.w600, color: Colors.white),
        ),
        actions: [
          IconButton(tooltip: 'Back', icon: Icon(context.backIcon), onPressed: () => _web.goBack()),
          IconButton(
            tooltip: 'Open in browser',
            icon: const Icon(Icons.open_in_new),
            onPressed: () => launchUrl(_url, mode: LaunchMode.externalApplication),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: _progress < 100
              ? LinearProgressIndicator(
                  value: _progress / 100,
                  minHeight: 3,
                  color: Accent.mango.color,
                  backgroundColor: Colors.black,
                )
              : const SizedBox(height: 3),
        ),
      ),
      body: WebViewWidget(controller: _web),
      bottomNavigationBar: Material(
        color: Colors.black,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Accent.raspberry.color,
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFF3A3A3A),
                disabledForegroundColor: Colors.white70,
                minimumSize: const Size.fromHeight(54),
              ),
              onPressed: _reading ? null : _grab,
              child: Text(_reading ? 'Reading…' : 'Save recipe'),
            ),
          ),
        ),
      ),
    ),
  );
}
