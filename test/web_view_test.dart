import 'dart:async';
import 'dart:convert';

import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _View extends DocWebView {
  _View(super.html, [this.prepared]);

  final Completer<bool>? prepared;
  int releases = 0;

  @override
  Future<bool> warmUp() => prepared?.future ?? super.warmUp();

  @override
  Widget build(DocWebViewBridge bridge) => const SizedBox();

  @override
  Future<void> dispose() async {
    releases++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    messenger.setMockMessageHandler('flutter/assets', (data) async {
      final key = utf8.decode(Uint8List.sublistView(data!));
      if (key != 'packages/fl_doc_viewer/assets/shell.html') return null;
      return ByteData.sublistView(utf8.encode('<main></main>'));
    });
  });
  tearDown(() => messenger.setMockMessageHandler('flutter/assets', null));

  test('没有 WebView 插件时可以加载核心库，未配置适配器则不预热', () async {
    final preloader = DocViewerPreloader();
    expect(await preloader.warmUp(), isFalse);
    await preloader.dispose();
  });

  test('不支持预热的适配器释放空实例，失败后可以再次尝试', () async {
    final views = <_View>[];
    final preloader = DocViewerPreloader(
      webViewAdapter: (html) {
        final view = _View(html);
        views.add(view);
        return view;
      },
    );
    expect(await preloader.warmUp(), isFalse);
    expect(await preloader.warmUp(), isFalse);
    expect(views.map((v) => v.releases), [1, 1]);
    expect(views.first.html, '<main></main>');
    await preloader.dispose();
  });

  test('预热完成前释放，不会泄漏或重复创建', () async {
    final created = Completer<_View>();
    final prepared = Completer<bool>();
    final preloader = DocViewerPreloader(
      webViewAdapter: (html) {
        final view = _View(html, prepared);
        created.complete(view);
        return view;
      },
    );
    final task = preloader.warmUp();
    expect(preloader.warmUp(), same(task));
    final view = await created.future;
    final cleanup = preloader.dispose();
    prepared.complete(true);
    await cleanup;
    expect(await task, isFalse);
    expect(view.releases, 1);
    expect(await preloader.warmUp(), isFalse);
  });

  test('预热器保存创建时的默认适配器，显式适配器优先', () async {
    final views = <_View>[];
    DocWebView create(String html) {
      final view = _View(html, Completer<bool>()..complete(true));
      views.add(view);
      return view;
    }

    DocViewer.configure(webViewAdapter: create);
    final preloader = DocViewerPreloader();
    DocViewer.configure(webViewAdapter: _View.new);
    expect(preloader.webViewAdapter, create);
    expect(await preloader.warmUp(), isTrue);
    expect(await preloader.warmUp(), isTrue);
    final other = DocViewerPreloader(webViewAdapter: create);
    expect(await other.warmUp(), isTrue);
    expect(views.length, 2);
    await preloader.dispose();
    await preloader.dispose();
    await other.dispose();
    expect(views.map((v) => v.releases), [1, 1]);
  });
}
