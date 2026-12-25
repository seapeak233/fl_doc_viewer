import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'document.dart';
import 'password_prompt.dart';
import 'reader.dart';

part 'controller.dart';

const _assets = 'packages/fl_doc_viewer/assets/';
String _inflate(Uint8List data) => utf8.decode(gzip.decode(data));

/// 本地只读预览。纯文本使用 Flutter，其余格式使用独立 WebView。父组件需要提供有限宽高。
class DocViewer extends StatelessWidget {
  const DocViewer({
    super.key,
    required this.path,
    this.fileName,
    this.type,
    this.onEvent,
    this.controller,
    this.textStyle,
    this.loadingBuilder,
    this.errorBuilder,
    this.maxBytes = 32 * 1024 * 1024,
    this.timeout = const Duration(seconds: 60),
  }) : assert(maxBytes > 0);

  /// 本地绝对路径。使用原始文件名或 [type] 识别无后缀缓存文件。
  final String path;
  final String? fileName;
  final DocType? type;
  final ValueChanged<DocEvent>? onEvent;
  final DocViewerController? controller;
  final TextStyle? textStyle;
  final WidgetBuilder? loadingBuilder;
  final Widget Function(BuildContext, DocEvent)? errorBuilder;
  final int maxBytes;
  final Duration timeout;

  @override
  Widget build(BuildContext context) {
    final format =
        type ?? DocType.detect(fileName ?? '') ?? DocType.detect(path);
    return _Session(
      key: ValueKey((path, fileName, format, maxBytes, timeout)),
      options: this,
      format: format,
    );
  }
}

// 文件切换时销毁整份会话，避免旧页面的事件传给下一份文档。
class _Session extends StatefulWidget {
  const _Session({super.key, required this.options, required this.format});
  final DocViewer options;
  final DocType? format;

  @override
  State<_Session> createState() => _SessionState();
}

class _SessionState extends State<_Session> {
  DocEvent? _error;
  InAppWebViewController? _webView;
  TextDocument? _text;
  int _page = 0;
  int _pageCount = 0;
  int _sheetIndex = -1;
  List<String> _sheets = const [];
  Timer? _timer;
  Completer<String?>? _password;
  bool _retry = false;
  String? _html;
  late int _length;
  bool _started = false;
  bool _rendered = false;
  bool get _active => mounted && _error == null;

  @override
  void initState() {
    super.initState();
    widget.options.controller?._bind(this);
    _prepare();
  }

  @override
  void didUpdateWidget(_Session oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.options.controller != widget.options.controller) {
      oldWidget.options.controller?._unbind(this);
      widget.options.controller?._bind(this);
    }
  }

  @override
  void dispose() {
    widget.options.controller?._unbind(this);
    _timer?.cancel();
    _password?.complete(null);
    super.dispose();
  }

  void _event(DocEvent event) {
    if (!_active) return;
    if (event.type == 'error' || event.type == 'rendered') {
      _timer?.cancel();
      _password?.complete(null);
      _password = null;
      setState(() {
        if (event.type == 'error') {
          _error = event;
        } else {
          _rendered = true;
        }
      });
    }
    final data = event.data;
    if (event.type == 'pageChanged' &&
        data['page'] is int &&
        data['pageCount'] is int) {
      _page = data['page'];
      _pageCount = data['pageCount'];
    } else if (event.type == 'sheetChanged' && data['index'] is int) {
      _sheetIndex = data['index'];
      _page = 1;
      _pageCount = data['pageCount'] is int ? data['pageCount'] : 0;
    } else if (event.type == 'rendered' && data['sheets'] is List) {
      _sheets = List.unmodifiable((data['sheets'] as List).whereType<String>());
    }
    if (const {
      'pageChanged',
      'sheetChanged',
      'rendered',
      'error',
    }.contains(event.type)) {
      widget.options.controller?._update(this);
    }
    widget.options.onEvent?.call(event);
  }

  Future<bool> _command(String method, int value) async {
    if (!_active || _webView == null) return false;
    try {
      final result = await _webView!.evaluateJavascript(
        source: 'window.flDoc.$method($value)',
      );
      return _active && result == true;
    } catch (_) {
      return false;
    }
  }

  void _fail(String code) => _event(DocEvent('error', {'code': code}));

  Future<void> _prepare() async {
    final options = widget.options;
    _timer = Timer(options.timeout, () => _fail('timeout'));
    try {
      _length = await checkFile(options.path, options.maxBytes);
      if (!_active) return;
      if (widget.format == null) return _fail('unsupported');
      if (widget.format == DocType.text) {
        _event(const DocEvent('ready'));
        final text = await compute(readTextFile, (options.path, _length));
        if (!_active) return;
        _text = text;
        _event(DocEvent('progress', {'loaded': _length, 'total': _length}));
        _event(DocEvent('rendered', {'encoding': text.encoding}));
        return;
      }
      final html = await rootBundle.loadString('${_assets}shell.html');
      if (_active) setState(() => _html = html);
    } on DocEvent catch (error) {
      _event(error);
    } on FileSystemException {
      _fail('unreadable');
    } catch (_) {
      _fail('assets');
    }
  }

  Future<String?> _requestPassword(
    JavaScriptHandlerFunctionData request,
  ) async {
    if (!_active ||
        _rendered ||
        _password != null ||
        !request.isMainFrame ||
        request.args.length != 1 ||
        request.args.first is! bool) {
      return null;
    }
    _timer?.cancel();
    final pending = Completer<String?>();
    setState(() {
      _retry = request.args.first as bool;
      _password = pending;
    });
    _event(DocEvent('passwordRequired', {'retry': _retry}));
    return pending.future;
  }

  void _submit(String password) {
    final pending = _password;
    if (pending == null || !_active) return;
    setState(() => _password = null);
    _timer = Timer(widget.options.timeout, () => _fail('timeout'));
    pending.complete(password);
  }

  void _register(InAppWebViewController controller) {
    _webView = controller;
    if (widget.format != DocType.markdown) {
      controller.addJavaScriptHandler(
        handlerName: 'flDocPassword',
        callback: _requestPassword,
      );
    }
    controller.addJavaScriptHandler(
      handlerName: 'flDocEvent',
      callback: (JavaScriptHandlerFunctionData request) {
        if (!request.isMainFrame || request.args.length != 1) return;
        final event = DocEvent.fromMessage(request.args.first);
        if (event != null) _event(event);
      },
    );
    if (widget.format != DocType.pdf) return;
    controller.addJavaScriptHandler(
      handlerName: 'flDocPdfAsset',
      callback: (JavaScriptHandlerFunctionData request) async {
        if (!_active || !request.isMainFrame || request.args.length != 1) {
          return null;
        }
        final name = request.args.first;
        if (name is! String ||
            !RegExp(r'^[a-zA-Z0-9_-]+\.(bcmap|ttf|pfb|wasm)$').hasMatch(name)) {
          return null;
        }
        try {
          final data = await rootBundle.load('${_assets}pdf/$name');
          final bytes = Uint8List.sublistView(data);
          if (bytes.length > 64 * 1024) {
            return await compute(base64Encode, bytes);
          }
          return base64Encode(bytes);
        } on FlutterError {
          return null;
        }
      },
    );
  }

  Future<String> _script(String name) async {
    final asset = await rootBundle.load('$_assets$name.js.gz');
    return compute(_inflate, Uint8List.sublistView(asset));
  }

  Future<void> _load(InAppWebViewController controller) async {
    if (_started || !_active) return;
    _started = true;
    try {
      final format = widget.format!;
      final script = await _script(format.name);
      if (!_active) return;
      final ready = await controller.evaluateJavascript(
        source: '$script\nwindow.flDoc.begin($_length)',
      );
      if (!_active) return;
      if (ready != true) return _fail('engine');
      _event(const DocEvent('ready'));
      var sent = 0;
      // 每块等待 WebView 确认。JS 只接收 Base64 字符，不接收文件路径。
      final stream = encodedFile(widget.options.path, _length);
      await for (final chunk in stream) {
        if (!_active) return;
        // 旧版 Office 和受密码保护的 OOXML 使用 OLE 容器。
        if (sent == 0 &&
            chunk.ole &&
            const {
              DocType.doc,
              DocType.docx,
              DocType.excel,
              DocType.pptx,
            }.contains(format)) {
          final office = await _script('office');
          if (!_active) return;
          await controller.evaluateJavascript(source: office);
          if (!_active) return;
        }
        final ack = await controller.evaluateJavascript(
          source: 'window.flDoc.append("${chunk.data}")',
        );
        if (!_active) return;
        sent += chunk.length;
        if (ack != sent) return _fail('transfer');
        _event(DocEvent('progress', {'loaded': sent, 'total': _length}));
      }
      if (!_active) return;
      if (sent != _length) return _fail('transfer');
      final accepted = await controller.evaluateJavascript(
        source: 'window.flDoc.finish()',
      );
      if (accepted != true) _fail('transfer');
    } on FileSystemException {
      _fail('unreadable');
    } catch (_) {
      _fail('engine');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error case final error?) {
      return widget.options.errorBuilder?.call(context, error) ??
          const Center(child: Text('无法预览此文档'));
    }
    if (_text case final text?) {
      final name = widget.options.fileName ?? widget.options.path;
      final ext = name.split('.').last.toLowerCase();
      final plain = const {
        'txt',
        'text',
        'csv',
        'tsv',
        'srt',
        'vtt',
        'ass',
        'rst',
        'adoc',
        'org',
      }.contains(ext);
      final style = TextStyle(
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: plain ? 16 : 14,
        height: 1.55,
        fontFamily: plain ? null : 'monospace',
      ).merge(widget.options.textStyle);
      return ListView.builder(
        primary: false,
        padding: const EdgeInsets.all(16),
        itemCount: text.blocks.length,
        itemBuilder: (_, index) => Text(text.blocks[index], style: style),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_html != null)
          InAppWebView(
            initialData: InAppWebViewInitialData(data: _html!),
            initialSettings: InAppWebViewSettings(
              allowFileAccess: false,
              allowContentAccess: false,
              allowFileAccessFromFileURLs: false,
              allowUniversalAccessFromFileURLs: false,
              blockNetworkLoads: true,
              javaScriptBridgeForMainFrameOnly: true,
              javaScriptHandlersForMainFrameOnly: true,
              useShouldOverrideUrlLoading: true,
              allowsLinkPreview: false,
              disableContextMenu: true,
              supportZoom: true,
              displayZoomControls: false,
              builtInZoomControls: true,
              domStorageEnabled: false,
              cacheEnabled: false,
            ),
            shouldOverrideUrlLoading: (_, action) async =>
                !_started && action.request.url?.toString() == 'about:blank'
                ? NavigationActionPolicy.ALLOW
                : NavigationActionPolicy.CANCEL,
            onWebViewCreated: _register,
            onLoadStop: (controller, _) => _load(controller),
            onReceivedError: (_, request, _) {
              if (request.isForMainFrame == true) _fail('engine');
            },
            onWebContentProcessDidTerminate: (_) => _fail('engine'),
          ),
        if (_password != null)
          PasswordPrompt(
            key: ObjectKey(_password),
            retry: _retry,
            onSubmit: _submit,
          )
        else if (!_rendered)
          widget.options.loadingBuilder?.call(context) ??
              const ColoredBox(
                color: Colors.white,
                child: Center(child: CircularProgressIndicator()),
              ),
      ],
    );
  }
}
