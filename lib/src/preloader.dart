part of 'doc_viewer.dart';

/// 在空闲时为指定适配器预热一个空容器。每个实例最多交给一个预览页面。
class DocViewerPreloader {
  DocViewerPreloader({DocWebViewAdapter? webViewAdapter})
    : webViewAdapter = webViewAdapter ?? DocViewer._defaultAdapter;

  /// 创建时选用的适配器。未显式传入时使用当时的全局配置。
  final DocWebViewAdapter? webViewAdapter;
  DocWebView? _ready;
  Future<bool>? _pending;
  bool _disposed = false;

  /// 失败、不支持或未配置时返回 false。正在预热时复用同一个 Future。
  Future<bool> warmUp() {
    final adapter = webViewAdapter;
    if (_disposed || adapter == null) return Future.value(false);
    if (_ready != null) return Future.value(true);
    return _pending ??= _start(adapter).whenComplete(() => _pending = null);
  }

  Future<bool> _start(DocWebViewAdapter adapter) async {
    DocWebView? view;
    try {
      final html = await rootBundle.loadString('${_assets}shell.html');
      if (_disposed) return false;
      view = adapter(html);
      final ok = await view.warmUp().timeout(const Duration(seconds: 8));
      if (_disposed || !ok) return false;
      _ready = view;
      return true;
    } catch (_) {
      return false;
    } finally {
      if (view != null && view != _ready) await view.dispose();
    }
  }

  DocWebView? _take(DocWebViewAdapter adapter) {
    if (_disposed || adapter != webViewAdapter) return null;
    final view = _ready;
    _ready = null;
    return view;
  }

  /// 释放未使用的容器。已经交给页面的实例由页面负责释放。
  Future<void> dispose() async {
    _disposed = true;
    final view = _ready;
    _ready = null;
    await view?.dispose();
    await _pending;
  }
}
