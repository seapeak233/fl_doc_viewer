import 'dart:io';

import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('本地缓存文件通过 WebView 传输，切换文件后重新渲染', (tester) async {
    final dir = await Directory.systemTemp.createTemp('viewer-test');
    addTearDown(() => dir.delete(recursive: true));
    final cache = File('${dir.path}/hash');
    await cache.writeAsString('# 本地文档\n\n${'测试内容\n' * 10000}');
    final controller = DocViewerController();
    addTearDown(controller.dispose);
    for (final name in [
      'demo.md',
      'broken.pdf',
      'sample.txt',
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
      if (name != 'demo.md' && name != 'broken.pdf') {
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
              fileName: name,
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
            find.text('密码错误，请重新输入'),
            prompts == 0 ? findsNothing : findsOneWidget,
          );
          expect(prompts, lessThan(2));
          await tester.enterText(
            find.byType(TextField),
            prompts++ == 0 ? 'wrong' : 'demo123',
          );
          await tester.pump();
          await tester.tap(find.text('确认'));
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
        if (name.endsWith('.txt')) {
          expect(find.textContaining('周末徒步'), findsOneWidget);
          expect(controller.pageCount, 0);
          expect(controller.sheets, isEmpty);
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
