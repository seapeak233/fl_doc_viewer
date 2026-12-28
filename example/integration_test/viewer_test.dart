import 'dart:io';

import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:fl_doc_viewer_example/adapters.dart';
import 'package:fl_doc_viewer_example/preview_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final entry in adapters.entries) {
    group(entry.key, () => testAdapter(entry.value));
  }
}

void testAdapter(DocWebViewAdapter adapter) {
  testWidgets('预热只创建一次，底部工具栏可调整和重置字号', (tester) async {
    final dir = await Directory.systemTemp.createTemp('viewer-toolbar');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File('${dir.path}/test.log')
        .writeAsString('日志\n' * 5000);
    final preloader = DocViewerPreloader(webViewAdapter: adapter);
    addTearDown(preloader.dispose);
    final first = preloader.warmUp();
    expect(preloader.warmUp(), same(first));
    expect(await first, isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: PreviewPage(
          path: file.path,
          name: 'test.log',
          preloader: preloader,
        ),
      ),
    );
    Future<void> waitForSize(int size) async {
      final label = find.text('$size px · 重置');
      for (var i = 0; i < 100 && label.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(label, findsOneWidget);
    }

    await waitForSize(14);
    await tester.tap(find.byTooltip('放大字号'));
    await waitForSize(17);
    await tester.tap(find.text('17 px · 重置'));
    await waitForSize(14);
    expect(find.byTooltip('下一页'), findsOneWidget);
  });

  testWidgets('本地缓存文件通过 WebView 传输，切换文件后重新渲染', (tester) async {
    final dir = await Directory.systemTemp.createTemp('viewer-test');
    addTearDown(() => dir.delete(recursive: true));
    final cache = File('${dir.path}/hash');
    await cache.writeAsString('# 本地文档\n\n${'测试内容\n' * 10000}');
    final controller = DocViewerController();
    addTearDown(controller.dispose);
    final preloader = DocViewerPreloader(webViewAdapter: adapter);
    addTearDown(preloader.dispose);
    expect(await preloader.warmUp(), isTrue);
    for (final name in [
      'demo.md',
      'broken.pdf',
      'large.txt',
      'sample.txt',
      'sample.rtf',
      'sample.doc',
      'sample.ppt',
      'symbols.docx',
      'symbols.pdf',
      'protected.pdf',
      'protected.docx',
      'protected.pptx',
      'protected.xlsx',
      'sample.docx',
      'sample.xlsx',
      'sample.pptx',
      'sample.pdf',
    ]) {
      if (name == 'large.txt') {
        final output = cache.openWrite();
        final chunk = 'a' * 16384;
        for (var i = 0; i < 640; i++) {
          output.write(chunk);
        }
        await output.close();
      } else if (name != 'demo.md' && name != 'broken.pdf') {
        final bytes = await rootBundle.load('samples/$name');
        await cache.writeAsBytes(Uint8List.sublistView(bytes));
      }
      final events = <DocEvent>[];
      debugPrint(name);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DocViewer(
              path: cache.path,
              controller: controller,
              webViewAdapter: adapter,
              preloader: preloader,
              fileName: name,
              readerColors: const DocReaderColors(
                background: Color(0xff202124),
                inlineCode: Color(0xffe29501),
              ),
              textStyle: const TextStyle(
                color: Color(0xfff5f5f5),
                height: 1.65,
              ),
              onEvent: (event) {
                events.add(event);
                debugPrint('${event.type} ${event.data}');
              },
            ),
          ),
        ),
      );
      var prompts = 0;
      for (var i = 0; i < 300; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.byType(TextField).evaluate().isNotEmpty) {
          expect(name.startsWith('protected.'), isTrue);
          expect(
            tester.widget<TextField>(find.byType(TextField)).obscureText,
            isTrue,
          );
          expect(
            find.text('Incorrect password. Try again.'),
            prompts == 0 ? findsNothing : findsOneWidget,
          );
          expect(prompts, lessThan(2));
          await tester.enterText(
            find.byType(TextField),
            prompts++ == 0 ? 'wrong' : 'demo123',
          );
          await tester.pump();
          await tester.tap(find.text('Confirm'));
          await tester.pump();
        }
        if (events.any((e) => e.type == 'rendered' || e.type == 'error')) break;
      }
      expect(events, isNotEmpty);
      expect(events.first.type, 'ready');
      expect(events.any((event) => event.type == 'fallback'), isFalse);
      if (name.startsWith('protected.')) {
        expect(prompts, 2);
        expect(
          events
              .where((e) => e.type == 'passwordRequired')
              .map((e) => e.data['retry']),
          [false, true],
        );
        expect(
          events.map((e) => e.data).toString(),
          isNot(contains('demo123')),
        );
      }
      final progress = events.where((e) => e.type == 'progress');
      expect(progress.last.data['loaded'], cache.lengthSync());
      if (name == 'broken.pdf') {
        expect(events.last.data['code'], 'render');
      } else {
        expect(events.last.type, 'rendered');
        expect(controller.isReady, isTrue);
        if (name.endsWith('.txt') ||
            name.endsWith('.md') ||
            name.endsWith('.rtf')) {
          expect(controller.fontSize, 16);
          expect(await controller.setFontSize(22), isTrue);
          for (var i = 0; i < 50 && controller.fontSize != 22; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(controller.fontSize, 22);
          expect(
            controller.pageCount,
            name.endsWith('.rtf') ? equals(0) : greaterThanOrEqualTo(1),
          );
          expect(controller.sheets, isEmpty);
          if (name == 'large.txt') {
            expect(controller.pageCount, 640);
            expect(await controller.goToPage(640), isTrue);
            for (var i = 0; i < 50 && controller.page != 640; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            expect(controller.page, 640);
          }
        } else if (name.endsWith('.xlsx')) {
          expect(controller.sheets, ['交通', '补给']);
          expect(await controller.selectSheet(2), isFalse);
          expect(await controller.selectSheet(1), isTrue);
          for (var i = 0; i < 50 && controller.sheetIndex != 1; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(controller.sheetIndex, 1);
        } else if (controller.pageCount > 1) {
          expect(await controller.goToPage(0), isFalse);
          expect(await controller.nextPage(), isTrue);
          for (var i = 0; i < 50 && controller.page != 2; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(controller.page, 2);
          expect(await controller.previousPage(), isTrue);
        }
      }
    }
  });
}
