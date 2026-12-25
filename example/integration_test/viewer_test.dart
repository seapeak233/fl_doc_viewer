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
    for (final name in [
      'demo.md',
      'broken.pdf',
      'sample.docx',
      'sample.xlsx',
      'sample.pptx',
      'sample.pdf',
    ]) {
      if (name.startsWith('sample.')) {
        final bytes = await rootBundle.load('samples/$name');
        await cache.writeAsBytes(Uint8List.sublistView(bytes));
      }
      final events = <DocEvent>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DocViewer(
              path: cache.path,
              fileName: name,
              onEvent: (event) {
                events.add(event);
                debugPrint('${event.type} ${event.data}');
              },
            ),
          ),
        ),
      );
      for (var i = 0; i < 200; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (events.any((e) => e.type == 'rendered' || e.type == 'error')) break;
      }
      expect(events.first.type, 'ready');
      final progress = events.where((e) => e.type == 'progress');
      expect(progress.last.data['loaded'], cache.lengthSync());
      if (name == 'broken.pdf') {
        expect(events.last.data['code'], 'render');
      } else {
        expect(events.last.type, 'rendered');
      }
    }
  });
}
