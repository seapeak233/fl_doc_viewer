import 'dart:io';

import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:fl_doc_viewer/src/document.dart' show checkFile;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher errorCode(String code) =>
    throwsA(isA<DocEvent>().having((e) => e.data['code'], 'code', code));

void main() {
  test('识别展示名和扩展名，区分新旧 Office 格式', () {
    expect(DocType.detect('报告.PdF'), DocType.pdf);
    expect(DocType.detect('/tmp/a.b.docx'), DocType.docx);
    expect(DocType.detect('PPTX'), DocType.pptx);
    expect(DocType.detect('xls'), DocType.excel);
    expect(DocType.detect('.XLSX'), DocType.excel);
    expect(DocType.detect('README.MARKDOWN'), DocType.markdown);
    expect(DocType.detect('a.DOC'), DocType.doc);
    expect(DocType.detect('slides.ppt'), DocType.ppt);
    for (final name in ['a.docm', 'slides.pptm', 'cache', 'a.pdf.exe']) {
      expect(DocType.detect(name), isNull);
    }
  });

  test('仅接受绝对文件路径', () async {
    for (final path in [
      'https://example.org/f.pdf',
      'file:///a.docx',
      'content://x',
      '//example.org/f',
      'test.md',
      '',
    ]) {
      await expectLater(checkFile(path, 100), errorCode('invalidPath'));
    }
  });

  test('检查文件存在性、长度及上限', () async {
    final dir = await Directory.systemTemp.createTemp('fl-doc-test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/cache');
    await expectLater(checkFile(dir.path, 1), errorCode('unreadable'));
    await expectLater(checkFile(file.path, 1), errorCode('unreadable'));
    await file.create();
    await expectLater(checkFile(file.path, 1), errorCode('empty'));
    await file.writeAsString('abc');
    await expectLater(checkFile(file.path, 2), errorCode('tooLarge'));
    expect(await checkFile(file.path, 3), 3);
  });

  test('JS 事件保留扩展字段，忽略格式错误的消息', () {
    expect(DocEvent.fromMessage({'type': 2, 'data': {}}), isNull);
    expect(DocEvent.fromMessage({'type': 'ok', 'data': []}), isNull);
    final event = DocEvent.fromMessage({
      'type': 'custom',
      'data': {'page': 2},
    });
    expect(event?.type, 'custom');
    expect(event?.data['page'], 2);
  });

  testWidgets('远程 URL 在创建 WebView 前返回错误', (tester) async {
    final events = <DocEvent>[];
    await tester.pumpWidget(
      MaterialApp(
        home: DocViewer(
          path: 'https://example.org/a.pdf',
          onEvent: events.add,
          errorBuilder: (_, e) => Text(e.data['code']),
        ),
      ),
    );
    await tester.pump();
    expect(events.single.type, 'error');
    expect(find.text('invalidPath'), findsOneWidget);
  });
}
