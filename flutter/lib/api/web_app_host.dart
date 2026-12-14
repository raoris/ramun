import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../hardware_system.dart';
import '../src/config_service.dart';
import '../src/stark_hud_shell.dart';
import 'api_engine.dart';

class WebAppHost extends StatefulWidget {
  const WebAppHost({super.key});
  @override
  State<WebAppHost> createState() => _WebAppHostState();
}

class _WebAppHostState extends State<WebAppHost> {
  late final WebViewController _controller;
  late final ApiEngine _api;
  final _hardware = HardwareSystem();
  final _ui = WebUiBundleService();
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _api = ApiEngine(
      hardware: _hardware,
      onNavigate: _onNavigate,
      onBack: _onBack,
      onExit: _onExit,
      onEvent: _onEvent,
    );
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF07141A))
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) => setState(() => _ready = true),
        onWebResourceError: (e) => setState(() => _error = e.description),
        onNavigationRequest: (req) {
          final uri = Uri.tryParse(req.url);
          if (uri == null) return NavigationDecision.prevent;
          final u = uri.toString();
          final isLocal = uri.scheme == 'file' || uri.scheme == 'about' || uri.scheme == 'data' || u.contains('flutter_assets/assets/web') || u.contains('android_asset/flutter_assets/assets/web');
          if (isLocal) return NavigationDecision.navigate;
          return NavigationDecision.prevent;
        },
      ))
      ..addJavaScriptChannel('AlsefaApi', onMessageReceived: _onJsMessage);
    _loadUi();
  }

  Future<void> _loadUi({bool forceRefresh = false}) async {
    setState(() { _ready = false; _error = null; });
    try {
      final remote = await _ui.load(forceRefresh: forceRefresh);
      if (remote != null && remote.containsKey('index.html')) {
        final html = _composeHtml(remote);
        await _controller.loadHtmlString(html);
        return;
      }
    } catch (_) {}
    await _controller.loadFlutterAsset('assets/web/index.html');
  }

  String _composeHtml(Map<String, String> files) {
    var html = files['index.html'] ?? '';
    final css = files['css/app.css'] ?? '';
    final bridge = files['js/core/bridge.js'] ?? '';
    final app = files['js/app.js'] ?? '';
    if (css.isNotEmpty) {
      html = html.replaceFirst(RegExp(r'<link[^>]*href="css/app\.css"[^>]*>'), '<style>\n$css\n</style>');
    }
    if (bridge.isNotEmpty) {
      html = html.replaceFirst(RegExp(r'<script[^>]*src="js/core/bridge\.js"[^>]*></script>'), '<script>\n$bridge\n</script>');
    }
    if (app.isNotEmpty) {
      html = html.replaceFirst(RegExp(r'<script[^>]*src="js/app\.js"[^>]*></script>'), '<script>\n$app\n</script>');
    }
    return html;
  }

  Future<dynamic> _onNavigate(String route, Map<String, dynamic> args) async {
    final js = 'window.AlsefaApp && window.AlsefaApp.navigate(${jsonEncode(route)}, ${jsonEncode(args)});';
    await _controller.runJavaScript(js);
    return {'ok': true, 'route': route};
  }

  Future<dynamic> _onBack() async {
    final js = 'window.AlsefaApp && window.AlsefaApp.back();';
    await _controller.runJavaScript(js);
    return {'ok': true};
  }

  Future<dynamic> _onExit() async {
    await SystemNavigator.pop();
    return {'ok': true};
  }

  void _onEvent(String name, Map<String, dynamic> data) {
    final js = 'window.AlsefaBridge && window.AlsefaBridge._emit(${jsonEncode(name)}, ${jsonEncode(data)});';
    _controller.runJavaScript(js);
  }

  Future<void> _onJsMessage(JavaScriptMessage message) async {
    final response = await _api.handle(message.message);
    final js = 'window.AlsefaBridge && window.AlsefaBridge._resolve(${jsonEncode(response)});';
    await _controller.runJavaScript(js);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _controller.runJavaScript('window.AlsefaApp && window.AlsefaApp.back();');
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF07141A),
        body: SafeArea(
          top: false,
          bottom: false,
          child: Stack(children: [
            WebViewWidget(controller: _controller),
            if (!_ready && _error == null)
              const Center(child: CircularProgressIndicator(color: StarkColors.cyan)),
            if (_error != null)
              Center(child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('UI load error: $_error', style: const TextStyle(color: StarkColors.danger), textAlign: TextAlign.center),
              )),
          ]),
        ),
      ),
    );
  }
}
