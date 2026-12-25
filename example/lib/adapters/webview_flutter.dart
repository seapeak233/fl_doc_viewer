import 'dart:async';

import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

/// Adapter for webview_flutter on Android and iOS.
class FlutterDocWebView extends DocWebView {
  FlutterDocWebView(super.html);

  final _controller = WebViewController.fromPlatformCreationParams(
    WebViewPlatform.instance is WebKitWebViewPlatform
        ? WebKitWebViewControllerCreationParams(
            javaScriptCanOpenWindowsAutomatically: false,
          )
        : const PlatformWebViewControllerCreationParams(),
  );
  final _loaded = Completer<bool>();
  DocWebViewBridge? _bridge;
  bool _started = false;
  bool _disposed = false;

  void _fail() {
    if (!_loaded.isCompleted) _loaded.complete(false);
    _bridge?.fail();
  }

  Future<void> _load() async {
    _started = true;
    try {
      final platform = _controller.platform;
      if (platform is AndroidWebViewController) {
        await platform.setAllowFileAccess(false);
        await platform.setAllowContentAccess(false);
      } else if (platform is WebKitWebViewController) {
        await platform.setAllowsBackForwardNavigationGestures(false);
        await platform.setAllowsLinkPreview(false);
      }
      await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) =>
              !_loaded.isCompleted &&
                  request.isMainFrame &&
                  (request.url == 'about:blank' ||
                      (platform is WebKitWebViewController &&
                          request.url.isEmpty))
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageFinished: (_) {
            if (!_loaded.isCompleted) _loaded.complete(true);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) _fail();
          },
        ),
      );
      if (_disposed) return;
      await _controller.addJavaScriptChannel(
        'FlDocChannel',
        onMessageReceived: (message) => _bridge?.onMessage(message.message),
      );
      if (!_disposed) await _controller.loadHtmlString(html);
    } catch (_) {
      _fail();
    }
  }

  @override
  Future<bool> warmUp() async {
    await _load();
    return _loaded.future;
  }

  @override
  Widget build(DocWebViewBridge bridge) {
    _bridge = bridge;
    if (!_started) unawaited(_load());
    _loaded.future.then((ok) {
      if (_disposed) return;
      if (ok) {
        bridge.ready(_controller.runJavaScriptReturningResult);
      } else {
        bridge.fail();
      }
    });
    return WebViewWidget(controller: _controller);
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _bridge = null;
    if (!_loaded.isCompleted) _loaded.complete(false);
    // The platform widget owns its native view. Drop callbacks to this session.
  }
}
