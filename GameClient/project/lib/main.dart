import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import 'game_service_theme.dart';
import 'server_settings_dialog.dart';

void main() => runApp(const GameClientApp());

class GameClientApp extends StatefulWidget {
  const GameClientApp({super.key});

  @override
  State<GameClientApp> createState() => _GameClientAppState();
}

class _GameClientAppState extends State<GameClientApp> {
  static const _appName = '樱花游戏';
  static const _serviceUrl = String.fromEnvironment('GAME_SERVICE_URL');
  static const _serverPreference = 'gameServerUrl';

  late final _preferences = SharedPreferencesAsync();
  late final _startupUrl = _restoreServer();
  Uri? _updatedUrl;

  Future<Uri> _restoreServer() async {
    final host = defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : '127.0.0.1';
    final fallback = Uri.parse(
      _serviceUrl.isEmpty ? 'http://$host:9000/' : _serviceUrl,
    );

    try {
      final saved = Uri.tryParse(
        await _preferences.getString(_serverPreference) ?? '',
      );
      if (saved != null &&
          const {'http', 'https'}.contains(saved.scheme) &&
          saved.host.isNotEmpty &&
          saved.port >= 1 &&
          saved.port <= 65535) {
        return saved;
      }
    } on PlatformException {
      return fallback;
    }
    return fallback;
  }

  Future<void> _saveServer(Uri url) async {
    await _preferences.setString(_serverPreference, url.toString());
    if (mounted) setState(() => _updatedUrl = url);
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb ||
        !const {
          TargetPlatform.android,
          TargetPlatform.iOS,
          TargetPlatform.macOS,
        }.contains(defaultTargetPlatform)) {
      return MaterialApp(
        title: _appName,
        debugShowCheckedModeBanner: false,
        theme: GameServiceTheme.data,
        home: const Scaffold(
          body: Center(child: Text('请在 Android、iOS 或 macOS 上运行樱花游戏。')),
        ),
      );
    }

    return MaterialApp(
      title: _appName,
      debugShowCheckedModeBanner: false,
      theme: GameServiceTheme.data,
      home: FutureBuilder<Uri>(
        future: _startupUrl,
        builder: (context, snapshot) {
          final url = _updatedUrl ?? snapshot.data;
          if (url == null) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return GameWebView(
            key: ValueKey(url),
            initialUrl: url,
            onServerChanged: _saveServer,
          );
        },
      ),
    );
  }
}

class GameWebView extends StatefulWidget {
  const GameWebView({
    super.key,
    required this.initialUrl,
    required this.onServerChanged,
  });

  final Uri initialUrl;
  final Future<void> Function(Uri) onServerChanged;

  @override
  State<GameWebView> createState() => _GameWebViewState();
}

class _GameWebViewState extends State<GameWebView> {
  static const _webViewFocus = MethodChannel('sakura_game/webview_focus');

  late final WebViewController _controller;
  late final _returnHomeScript = rootBundle.loadString('assets/return_home.js');
  late Uri _loadingUrl;
  Uri? _failedUrl;
  bool _loadedInitialPage = false;
  bool _requestedWebViewFocus = false;
  bool _canGoBack = false;
  bool _canGoForward = false;
  int _historyRequest = 0;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController();
    _loadingUrl = widget.initialUrl;
    unawaited(_loadHome());
  }

  Future<void> _loadHome() async {
    await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    // The macOS plugin does not expose its native background color setter.
    if (defaultTargetPlatform != TargetPlatform.macOS) {
      await _controller.setBackgroundColor(GameServiceTheme.canvas);
    }
    await _controller.setNavigationDelegate(
      NavigationDelegate(
        onPageStarted: (url) {
          if (!mounted) return;
          _loadingUrl = Uri.tryParse(url) ?? widget.initialUrl;
          if (_failedUrl != null) setState(() => _failedUrl = null);
        },
        onUrlChange: (_) => unawaited(_updateHistory()),
        onPageFinished: (url) {
          if (!mounted) return;
          if (!_loadedInitialPage && _failedUrl == null) {
            setState(() => _loadedInitialPage = true);
          }
          unawaited(_updateHistory());
          unawaited(_installReturnHomeShortcut(url));
        },
        onWebResourceError: (error) {
          if (!mounted || error.isForMainFrame != true) return;
          final url = Uri.tryParse(error.url ?? '');
          setState(() {
            _failedUrl = url?.hasAuthority == true ? url : _loadingUrl;
            _loadedInitialPage = false;
          });
          unawaited(_updateHistory());
        },
      ),
    );
    if (mounted) await _controller.loadRequest(widget.initialUrl);
  }

  Future<void> _installReturnHomeShortcut(String url) async {
    final page = Uri.tryParse(url);
    final home = widget.initialUrl;
    if (!mounted ||
        page == null ||
        !const {'http', 'https'}.contains(page.scheme) ||
        !page.hasAuthority ||
        page.origin != home.origin) {
      return;
    }

    final homePath = home.path.endsWith('/index.html')
        ? home.resolve('.').path
        : home.path;
    final portalPath = homePath.endsWith('/') ? homePath : '$homePath/';
    if (!page.path.startsWith(portalPath)) return;

    final game = page.path.substring(portalPath.length).split('/').first;
    final gamePath = '$portalPath$game/';
    if (game.isEmpty ||
        const {'icons', '_portal'}.contains(game) ||
        !page.path.startsWith(gamePath)) {
      return;
    }

    final script = await _returnHomeScript;
    if (!mounted) return;
    await _controller.runJavaScript(
      '$script(${jsonEncode(home.toString())}, ${jsonEncode(gamePath)});',
    );
  }

  Future<void> _updateHistory() async {
    if (!mounted) return;
    final request = ++_historyRequest;
    final [canGoBack, canGoForward] = await Future.wait([
      _controller.canGoBack(),
      _controller.canGoForward(),
    ]);
    if (!mounted || request != _historyRequest) return;
    setState(() {
      _canGoBack = canGoBack;
      _canGoForward = canGoForward;
    });
  }

  Future<void> _refresh() async {
    final failedUrl = _failedUrl;
    if (failedUrl == null) {
      await _controller.reload();
    } else {
      await _controller.loadRequest(failedUrl);
    }
  }

  Future<void> _requestWebViewFocus() async {
    final identifier = switch (_controller.platform) {
      AndroidWebViewController controller => controller.webViewIdentifier,
      WebKitWebViewController controller => controller.webViewIdentifier,
      _ => null,
    };
    if (identifier == null) return;

    // A fast page load can finish before the native view is in the window.
    for (var attempt = 0; attempt < 3; attempt++) {
      if (!mounted) return;
      if (!_loadedInitialPage || ModalRoute.of(context)?.isCurrent != true) {
        _requestedWebViewFocus = false;
        return;
      }
      final focused = await _webViewFocus.invokeMethod<bool>(
        'requestFocus',
        identifier,
      );
      if (focused == true) return;
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  Future<void> _showSettings() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ServerSettingsDialog(
        url: widget.initialUrl,
        onSave: widget.onServerChanged,
      ),
    );
    if (mounted) setState(() => _requestedWebViewFocus = false);
  }

  @override
  Widget build(BuildContext context) {
    final failedUrl = _failedUrl;

    if (_loadedInitialPage &&
        !_requestedWebViewFocus &&
        ModalRoute.isCurrentOf(context) == true) {
      _requestedWebViewFocus = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_requestWebViewFocus());
      });
    }

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: GameServiceTheme.canvas,
      body: Stack(
        fit: StackFit.expand,
        children: [
          WebViewWidget(controller: _controller),
          if (failedUrl != null ||
              (defaultTargetPlatform == TargetPlatform.macOS &&
                  !_loadedInitialPage))
            const ColoredBox(color: GameServiceTheme.canvas),
          if (failedUrl != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('页面加载失败'),
                        const SizedBox(height: 8),
                        Text(
                          failedUrl.toString(),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: _refresh,
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Material(
                  color: GameServiceTheme.surface,
                  shape: const StadiumBorder(
                    side: BorderSide(color: GameServiceTheme.edge),
                  ),
                  elevation: 4,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '后退',
                          onPressed: _canGoBack ? _controller.goBack : null,
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        IconButton(
                          tooltip: '前进',
                          onPressed: _canGoForward
                              ? _controller.goForward
                              : null,
                          icon: const Icon(Icons.arrow_forward_rounded),
                        ),
                        IconButton(
                          tooltip: '刷新',
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                        IconButton(
                          tooltip: '设置',
                          onPressed: _showSettings,
                          icon: const Icon(Icons.settings_outlined),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
