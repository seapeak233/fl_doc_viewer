part of 'doc_viewer.dart';

/// 由宿主创建并释放，同一时间绑定一个 DocViewer。
class DocViewerController extends ChangeNotifier {
  _SessionState? _session;
  bool _disposed = false;

  bool get isReady => _session?._rendered == true && _session?._active == true;

  /// 从 1 开始。无分页能力时返回 0。
  int get page => _session?._page ?? 0;
  int get pageCount => _session?._pageCount ?? 0;

  /// 仅文本、Markdown 和 RTF 提供字号，单位为 CSS 像素。
  double? get fontSize => _session?._fontSize;

  /// 设置为 8 到 72 之间的字号。
  Future<bool> setFontSize(double size) async {
    if (!isReady ||
        fontSize == null ||
        !size.isFinite ||
        size < 8 ||
        size > 72) {
      return false;
    }
    return _session!._command('setFontSize', size);
  }

  /// 只包含可见的工作表。
  List<String> get sheets => _session?._sheets ?? const [];

  /// 从 0 开始。没有工作表时返回 -1。
  int get sheetIndex => _session?._sheetIndex ?? -1;

  /// 返回指令是否被接受。实际页码或工作表变化由监听器通知。
  Future<bool> goToPage(int number) async {
    if (!isReady || number < 1 || number > pageCount) return false;
    return _session!._command('goToPage', number);
  }

  Future<bool> nextPage() => goToPage(page + 1);
  Future<bool> previousPage() => goToPage(page - 1);

  Future<bool> selectSheet(int index) async {
    if (!isReady || index < 0 || index >= sheets.length) return false;
    return _session!._command('selectSheet', index);
  }

  void _bind(_SessionState state) {
    assert(!_disposed);
    _session = state;
    scheduleMicrotask(() => _update(state));
  }

  void _unbind(_SessionState state) {
    if (_session != state) return;
    _session = null;
    scheduleMicrotask(() {
      if (!_disposed && _session == null) notifyListeners();
    });
  }

  void _update(_SessionState state) {
    if (!_disposed && _session == state) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _session = null;
    super.dispose();
  }
}
