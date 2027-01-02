import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:webkit_webview/webkit_webview.dart';

/// App callbacks and initialization for the Linux WebView plugin.
class LinuxWebview extends StatefulWidget {
  final String? initialUrl;
  final String? initialHtml;
  final String? userAgent;
  final bool incognito;
  final List<WebkitUserScript> userScripts;
  final ValueChanged<WebkitEmbeddedWebview>? onWebViewCreated;
  final ValueChanged<String>? onUrlChanged;
  final ValueChanged<double>? onProgress;
  final ValueChanged<String>? onTitleChanged;
  final ValueChanged<String>? onWebMessageReceived;
  final FutureOr<bool> Function(WebkitNavigationRequest request)?
  onNavigationRequest;

  const LinuxWebview({
    super.key,
    this.initialUrl,
    this.initialHtml,
    this.userAgent,
    this.incognito = false,
    this.userScripts = const [],
    this.onWebViewCreated,
    this.onUrlChanged,
    this.onProgress,
    this.onTitleChanged,
    this.onWebMessageReceived,
    this.onNavigationRequest,
  });

  @override
  State<LinuxWebview> createState() => _LinuxWebviewState();
}

class _LinuxWebviewState extends State<LinuxWebview> {
  WebkitEmbeddedWebview? _webview;
  VoidCallback? _urlListener;
  VoidCallback? _titleListener;
  VoidCallback? _progressListener;
  WebkitMessageCallback? _messageCallback;
  bool _ready = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      final webview = await WebkitWindow.createEmbedded(
        configuration: WebkitConfiguration(
          userAgent: widget.userAgent,
          incognito: widget.incognito,
          userScripts: widget.userScripts,
        ),
      );
      if (!mounted) {
        webview.close();
        return;
      }
      _webview = webview;
      if (widget.onNavigationRequest case final onNavigationRequest?) {
        webview.setOnNavigationRequestCallback((request) {
          if (!mounted) return false;
          return onNavigationRequest(request);
        });
      }
      _urlListener = () {
        if (mounted) {
          if (webview.url.value case final url?) {
            widget.onUrlChanged?.call(url);
          }
        }
      };
      _titleListener = () {
        if (mounted) widget.onTitleChanged?.call(webview.title.value);
      };
      _progressListener = () {
        if (mounted) widget.onProgress?.call(webview.progress.value);
      };
      _messageCallback = (message) {
        if (mounted) widget.onWebMessageReceived?.call(message);
      };
      webview.url.addListener(_urlListener!);
      webview.title.addListener(_titleListener!);
      webview.progress.addListener(_progressListener!);
      webview.addOnWebMessageReceivedCallback(_messageCallback!);
      widget.onWebViewCreated?.call(webview);
      if (!mounted) return;
      setState(() => _ready = true);
      if (widget.initialHtml case final html?) {
        webview.loadHtml(html);
      } else if (widget.initialUrl case final url?) {
        webview.launch(url);
      }
    } catch (error) {
      if (!mounted) return;
      debugPrint('LinuxWebview initialization failed: $error');
      setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    if (_webview case final webview?) {
      if (_urlListener case final listener?) {
        webview.url.removeListener(listener);
      }
      if (_titleListener case final listener?) {
        webview.title.removeListener(listener);
      }
      if (_progressListener case final listener?) {
        webview.progress.removeListener(listener);
      }
      if (_messageCallback case final callback?) {
        webview.removeOnWebMessageReceivedCallback(callback);
      }
      webview.setOnNavigationRequestCallback(null);
      webview.close();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return const Center(child: Text('网页加载失败'));
    }
    if (!_ready) {
      return const Center(child: CircularProgressIndicator());
    }
    return WebkitView(webview: _webview!);
  }
}
