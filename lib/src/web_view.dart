part of 'doc_viewer.dart';

/// 每个文档创建一个独立容器。传入构造函数即可，例如 InAppDocWebView.new。
typedef DocWebViewAdapter = DocWebView Function(String html);

/// 执行页面脚本，返回解码后的 JS 布尔值或数字。
typedef DocJavaScriptEvaluator = Future<Object?> Function(String source);

/// 宿主实现的本地 WebView。仅加载 [html]，禁止后续导航及本地文件访问。
abstract class DocWebView {
  DocWebView(this.html);

  /// 随包提供的 HTML 外壳，含内容安全策略。
  final String html;

  /// 每个会话调用一次。将消息通道与页面加载回调接到 [bridge]。
  Widget build(DocWebViewBridge bridge);

  /// 可选。提前加载空外壳，成功时在 [build] 中接管同一实例。
  Future<bool> warmUp() async => false;

  /// 页面关闭或预热被丢弃时调用一次，释放未挂载的原生资源。
  Future<void> dispose() async {}
}

/// 每个 WebView 专用的消息通道。适配器只负责转发，不解析文档协议。
final class DocWebViewBridge {
  DocWebViewBridge._(this._session);

  _SessionState? _session;
  DocJavaScriptEvaluator? _evaluate;
  // 没有主框架标志的消息通道也必须匹配当前外壳注入的会话标识。
  final String _token = base64UrlEncode(
    List<int>.generate(16, (_) => _random.nextInt(256)),
  );
  static final _random = Random.secure();

  /// 主页面与通道就绪后调用一次。[postMessage] 是受信任的 JS 函数表达式，
  /// 接受一个字符串。默认使用名为 FlDocChannel 的 JavaScriptChannel。
  void ready(
    DocJavaScriptEvaluator evaluate, {
    String postMessage = 'message => window.FlDocChannel.postMessage(message)',
  }) {
    final session = _session;
    if (session == null || !session._active || _evaluate != null) return;
    _evaluate = evaluate;
    final setup =
        '''
window.flDocSend = (id, method, value) =>
  ($postMessage)(JSON.stringify(['$_token', id, method, value]));
''';
    unawaited(session._load(evaluate, setup));
  }

  /// 仅转发当前页面的字符串消息。回复由核心通过 [ready] 提供的执行器发送。
  Future<void> onMessage(String message) async {
    final session = _session;
    final evaluate = _evaluate;
    if (session == null || !session._active || evaluate == null) return;
    final Object? data;
    try {
      data = jsonDecode(message);
    } on FormatException {
      return;
    }
    if (data case [String token, int id, String method, final value]) {
      if (token != _token || id < 0) return;
      if (id == 0) {
        if (method == 'flDocEvent') {
          final event = DocEvent.fromMessage(value);
          if (event != null) session._event(event);
        }
        return;
      }
      try {
        final result = await session._request(method, value);
        if (_session == null || !session._active) return;
        await evaluate('window.flDocReply($id, ${jsonEncode(result)})');
      } catch (_) {
        fail();
      }
    }
  }

  /// 主页面加载失败或 WebView 进程终止。
  void fail() => _session?._fail('engine');

  void _detach() {
    _session = null;
    _evaluate = null;
  }
}
