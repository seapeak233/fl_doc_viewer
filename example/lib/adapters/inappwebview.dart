import 'dart:async';

import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Adapter for flutter_inappwebview ^6.2.0-beta.3.
class InAppDocWebView extends DocWebView {
  InAppDocWebView(super.html);

  HeadlessInAppWebView? _warm;
  bool _loaded = false;
  final _prepared = Completer<bool>();

  InAppWebViewSettings _settings() => InAppWebViewSettings(
    allowFileAccess: false,
    allowContentAccess: false,
    allowFileAccessFromFileURLs: false,
    allowUniversalAccessFromFileURLs: false,
    blockNetworkLoads: true,
    javaScriptBridgeForMainFrameOnly: true,
    javaScriptHandlersForMainFrameOnly: true,
    useShouldOverrideUrlLoading: true,
    allowsLinkPreview: false,
    disableContextMenu: false,
    supportZoom: true,
    displayZoomControls: false,
    builtInZoomControls: true,
    domStorageEnabled: false,
    cacheEnabled: false,
  );

  Future<NavigationActionPolicy> _navigate(
    InAppWebViewController controller,
    NavigationAction action,
  ) async => !_loaded && action.request.url?.toString() == 'about:blank'
      ? NavigationActionPolicy.ALLOW
      : NavigationActionPolicy.CANCEL;

  void _finish(bool ok) {
    if (!_prepared.isCompleted) _prepared.complete(ok);
  }

  @override
  Future<bool> warmUp() async {
    final view = _warm = HeadlessInAppWebView(
      initialData: InAppWebViewInitialData(data: html),
      initialSettings: _settings(),
      shouldOverrideUrlLoading: _navigate,
      onLoadStop: (_, _) => _finish(true),
      onReceivedError: (_, request, _) {
        if (request.isForMainFrame == true) _finish(false);
      },
      onWebContentProcessDidTerminate: (_) => _finish(false),
    );
    await view.run();
    if (_warm == null) {
      await view.dispose();
      return false;
    }
    return await _prepared.future && view.isRunning();
  }

  @override
  Widget build(DocWebViewBridge bridge) {
    void ready(InAppWebViewController controller) {
      _loaded = true;
      bridge.ready(
        (source) => controller.evaluateJavascript(source: source),
        postMessage: "message => window.flutter_inappwebview.callHandler('FlDocChannel', message)",
      );
    }

    return InAppWebView(
      headlessWebView: _warm,
      initialData: _warm == null ? InAppWebViewInitialData(data: html) : null,
      initialSettings: _settings(),
      shouldOverrideUrlLoading: _navigate,
      onWebViewCreated: (controller) {
        controller.addJavaScriptHandler(
          handlerName: 'FlDocChannel',
          callback: (JavaScriptHandlerFunctionData request) {
            if (!request.isMainFrame) return;
            if (request.args case [String message]) {
              unawaited(bridge.onMessage(message));
            }
          },
        );
        if (_warm != null) {
          _warm = null; // The mounted platform view now owns the instance.
          ready(controller);
        }
      },
      onLoadStop: (controller, _) => ready(controller),
      onReceivedError: (_, request, _) {
        if (request.isForMainFrame == true) bridge.fail();
      },
      onWebContentProcessDidTerminate: (_) => bridge.fail(),
    );
  }

  @override
  Future<void> dispose() async {
    _finish(false);
    final view = _warm;
    _warm = null;
    if (view != null && view.isRunning()) await view.dispose();
  }
}
