import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'document.dart';
import 'labels.dart';
import 'password_prompt.dart';
import 'pdf_assets.dart';
import 'reader.dart';

part 'controller.dart';
part 'preloader.dart';
part 'web_view.dart';

const _assets = 'packages/fl_doc_viewer/assets/';
String _inflate(Uint8List data) => utf8.decode(gzip.decode(data));

/// 文本、Markdown 和 RTF 的阅读配色。正文颜色由 [DocViewer.textStyle] 指定。
@immutable
class DocReaderColors {
  const DocReaderColors({
    this.background,
    this.blockBackground,
    this.border,
    this.secondaryText,
    this.link,
    this.inlineCode,
  });

  final Color? background;
  final Color? blockBackground;
  final Color? border;
  final Color? secondaryText;
  final Color? link;
  final Color? inlineCode;

  Map<String, String> _css() => {
    if (background != null) 'background': _cssColor(background!),
    if (blockBackground != null) 'block': _cssColor(blockBackground!),
    if (border != null) 'border': _cssColor(border!),
    if (secondaryText != null) 'secondary': _cssColor(secondaryText!),
    if (link != null) 'link': _cssColor(link!),
    if (inlineCode != null) 'inline': _cssColor(inlineCode!),
  };
}

String _cssColor(Color color) {
  final argb = color.toARGB32();
  final rgba = ((argb << 8) | (argb >> 24)) & 0xffffffff;
  return '#${rgba.toRadixString(16).padLeft(8, '0')}';
}

/// 本地只读预览。每个文件使用独立 WebView。父组件需要提供有限宽高。
class DocViewer extends StatelessWidget {
  /// 默认输入大小上限，宿主可在下载前复用此值。
  static const int defaultMaxBytes = 32 * 1024 * 1024;

  static DocWebViewAdapter? _defaultAdapter;

  /// 可在 runApp 前指定默认适配器。显式传给组件的适配器优先。
  static void configure({required DocWebViewAdapter webViewAdapter}) {
    _defaultAdapter = webViewAdapter;
  }

  const DocViewer({
    super.key,
    required this.path,
    this.fileName,
    this.type,
    this.onEvent,
    this.controller,
    this.textStyle,
    this.readerColors,
    this.labels,
    this.webViewAdapter,
    this.preloader,
    this.loadingBuilder,
    this.errorBuilder,
    this.maxBytes = defaultMaxBytes,
    this.timeout = const Duration(seconds: 60),
  }) : assert(maxBytes > 0);

  /// 本地绝对路径。使用原始文件名或 [type] 识别无后缀缓存文件。
  final String path;
  final String? fileName;
  final DocType? type;
  final ValueChanged<DocEvent>? onEvent;
  final DocViewerController? controller;

  /// 文本、Markdown 和 RTF 初始字号、字体族、颜色和行高。
  final TextStyle? textStyle;

  /// 初始阅读配色，仅作用于文本、Markdown 与 RTF。
  final DocReaderColors? readerColors;

  /// 覆盖内置密码框与预览失败提示。省略时跟随 [DocViewerLabels.of]。
  final DocViewerLabels? labels;

  /// 优先使用此适配器，其次使用预热器的适配器，最后使用全局配置。
  final DocWebViewAdapter? webViewAdapter;

  /// 可选，使用已完成预热的空 WebView。
  final DocViewerPreloader? preloader;
  final WidgetBuilder? loadingBuilder;
  final Widget Function(BuildContext, DocEvent)? errorBuilder;
  final int maxBytes;
  final Duration timeout;

  @override
  Widget build(BuildContext context) {
    final format =
        type ?? DocType.detect(fileName ?? '') ?? DocType.detect(path);
    final adapter =
        webViewAdapter ?? preloader?.webViewAdapter ?? _defaultAdapter;
    return _Session(
      key: ValueKey((path, fileName, format, maxBytes, timeout, adapter)),
      adapter: adapter,
      options: this,
      format: format,
    );
  }
}

// 文件切换时销毁整份会话，避免旧页面的事件传给下一份文档。
class _Session extends StatefulWidget {
  const _Session({
    super.key,
    required this.options,
    required this.format,
    required this.adapter,
  });
  final DocWebViewAdapter? adapter;
  final DocViewer options;
  final DocType? format;

  @override
  State<_Session> createState() => _SessionState();
}

class _SessionState extends State<_Session> {
  DocEvent? _error;
  late final _bridge = DocWebViewBridge._(this);
  DocWebView? _webView;
  Widget? _surface;
  TextIndex? _textIndex;
  final _pdfAssets = PdfAssets('${_assets}pdf/');
  double? _fontSize;
  bool get _isReader =>
      widget.format == DocType.text || widget.format == DocType.markdown;
  int _page = 0;
  int _pageCount = 0;
  int _sheetIndex = -1;
  List<String> _sheets = const [];
  Timer? _timer;
  Completer<String?>? _password;
  bool _retry = false;
  late int _length;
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
    _releaseView();
    _timer?.cancel();
    _password?.complete(null);
    super.dispose();
  }

  void _releaseView() {
    _bridge._detach();
    _surface = null;
    unawaited(_webView?.dispose());
    _webView = null;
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
          _releaseView();
        } else {
          _rendered = true;
        }
      });
    }
    final data = event.data;
    if ((event.type == 'rendered' || event.type == 'fontSizeChanged') &&
        data['fontSize'] is num) {
      _fontSize = (data['fontSize'] as num).toDouble();
    }
    if (event.type == 'pageChanged' &&
        data['page'] is int &&
        data['pageCount'] is int) {
      _page = data['page'];
      _pageCount = data['pageCount'];
    } else if (event.type == 'sheetChanged' && data['index'] is int) {
      _sheetIndex = data['index'];
      _pageCount = data['pageCount'] is int ? data['pageCount'] : 0;
      _page = _pageCount > 0 ? 1 : 0;
    } else if (event.type == 'rendered' && data['sheets'] is List) {
      _sheets = List.unmodifiable((data['sheets'] as List).whereType<String>());
    }
    if (const {
      'pageChanged',
      'sheetChanged',
      'fontSizeChanged',
      'rendered',
      'error',
    }.contains(event.type)) {
      widget.options.controller?._update(this);
    }
    widget.options.onEvent?.call(event);
  }

  Future<bool> _command(String method, num value) async {
    final evaluate = _bridge._evaluate;
    if (!_active || evaluate == null) return false;
    try {
      final result = await evaluate('window.flDoc.$method($value)');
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
      final adapter = widget.adapter;
      if (adapter == null) return _fail('missingAdapter');
      var view = options.preloader?._take(adapter);
      if (view == null) {
        final html = await rootBundle.loadString('${_assets}shell.html');
        if (!_active) return;
        view = adapter(html);
      }
      _webView = view;
      final surface = view.build(_bridge);
      if (_active) setState(() => _surface = surface);
    } on DocEvent catch (error) {
      _event(error);
    } on FileSystemException {
      _fail('unreadable');
    } on FlutterError {
      _fail('assets');
    } catch (_) {
      _fail('engine');
    }
  }

  Future<Object?> _request(String method, Object? value) async {
    if (!_active) return null;
    if (method == 'flDocPdfAsset' &&
        widget.format == DocType.pdf &&
        value is String) {
      try {
        return await _pdfAssets.fetch(value);
      } on FlutterError {
        return null;
      }
    }
    final index = _textIndex;
    if (method == 'flDocTextBlock' &&
        index != null &&
        value is int &&
        value >= 0 &&
        value < index.blocks.length) {
      try {
        return await readTextBlock(widget.options.path, index, value);
      } on FileSystemException {
        _fail('unreadable');
        return null;
      }
    }
    if (method != 'flDocPassword' ||
        _isReader ||
        _rendered ||
        _password != null ||
        value is! bool) {
      return null;
    }
    _timer?.cancel();
    final pending = Completer<String?>();
    setState(() {
      _retry = value;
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

  Future<String> _script(String name) async {
    final asset = await rootBundle.load('$_assets$name.js.gz');
    return compute(_inflate, Uint8List.sublistView(asset));
  }

  Map<String, Object?> _readerStyle({bool plain = true}) {
    final options = widget.options;
    final style = options.textStyle;
    final color = style?.color;
    return {
      'fontSize': (style?.fontSize ?? (plain ? 16.0 : 14.0)).clamp(8, 72),
      'family': style?.fontFamily ?? (plain ? null : 'monospace'),
      'height': style?.height,
      if (color != null) 'color': _cssColor(color),
      if (options.readerColors != null) 'colors': options.readerColors!._css(),
    };
  }

  Future<void> _loadReader(
    DocJavaScriptEvaluator evaluate,
    String script,
  ) async {
    final options = widget.options;
    _event(const DocEvent('ready'));
    final index = await compute(indexText, (
      options.path,
      _length,
      widget.format == DocType.markdown,
    ));
    if (!_active) return;
    _event(DocEvent('progress', {'loaded': _length, 'total': _length}));
    _textIndex = index;
    final ext = (options.fileName ?? options.path)
        .split('.')
        .last
        .toLowerCase();
    final plain =
        widget.format == DocType.markdown ||
        const {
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
    final config = jsonEncode({
      'count': index.blocks.length,
      'encoding': index.encoding,
      ..._readerStyle(plain: plain),
    });
    final accepted = await evaluate('$script\nwindow.flDoc.begin($config)');
    if (accepted != true) _fail('engine');
  }

  Future<void> _load(DocJavaScriptEvaluator evaluate, String setup) async {
    try {
      final format = widget.format!;
      final material = Localizations.of<MaterialLocalizations>(
        context,
        MaterialLocalizations,
      );
      final locale = Localizations.maybeLocaleOf(context);
      final delegate = GlobalMaterialLocalizations.delegate;
      final copyLabel =
          material?.copyButtonLabel ??
          (locale != null && delegate.isSupported(locale)
              ? (await delegate.load(locale)).copyButtonLabel
              : 'Copy');
      final script =
          '$setup\nwindow.flDocCopyLabel = ${jsonEncode(copyLabel)};\n'
          '${await _script(format.name)}';
      if (!_active) return;
      if (_isReader) {
        await _loadReader(evaluate, script);
        return;
      }
      final config = format == DocType.rtf
          ? ',${jsonEncode(_readerStyle())}'
          : '';
      final ready = await evaluate(
        '$script\nwindow.flDoc.begin($_length$config)',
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
          await evaluate('$office\ntrue');
          if (!_active) return;
        }
        final ack = await evaluate('window.flDoc.append("${chunk.data}")');
        if (!_active) return;
        sent += chunk.length;
        if (ack != sent) return _fail('transfer');
        _event(DocEvent('progress', {'loaded': sent, 'total': _length}));
      }
      if (!_active) return;
      if (sent != _length) return _fail('transfer');
      final accepted = await evaluate('window.flDoc.finish()');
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
          Center(
            child: Text(
              (widget.options.labels ?? DocViewerLabels.of(context))
                  .previewFailed,
              textAlign: TextAlign.center,
            ),
          );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ?_surface,
        if (_password != null)
          PasswordPrompt(
            key: ObjectKey(_password),
            retry: _retry,
            labels: widget.options.labels ?? DocViewerLabels.of(context),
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
