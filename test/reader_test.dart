import 'dart:convert';
import 'dart:io';

import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:fl_doc_viewer/src/reader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late File file;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('fl-reader');
    file = File('${dir.path}/file');
  });
  tearDown(() => dir.delete(recursive: true));

  test('日志、配置、源码和字幕识别为文本', () {
    for (final ext in [
      'txt',
      'LOG',
      'json',
      'yaml',
      'XML',
      'sql',
      'csv',
      'dart',
      'py',
      'srt',
    ]) {
      expect(DocType.detect('cache.$ext'), DocType.text);
    }
    expect(DocType.detect('.mdx'), DocType.markdown);
    expect(DocType.detect('document.exe'), isNull);
  });

  test('UTF-8、UTF-16 和 GBK 保留中文内容', () async {
    for (final (encoding, bytes) in [
      ('utf-8', utf8.encode('中文')),
      ('utf-8', [0xef, 0xbb, 0xbf, ...utf8.encode('中文')]),
      ('utf-16le', [0xff, 0xfe, 0x2d, 0x4e, 0x87, 0x65]),
      ('utf-16be', [0xfe, 0xff, 0x4e, 0x2d, 0x65, 0x87]),
      ('gbk', [0xd6, 0xd0, 0xce, 0xc4]),
    ]) {
      await file.writeAsBytes(bytes);
      final text = await readTextFile((file.path, bytes.length));
      expect(text.encoding, encoding);
      expect(text.blocks.single, '中文');
    }
  });

  test('空行与跨分块字符完整，长行限制布局长度', () {
    expect(splitText('a\r\n\r\nb\rc'), ['a\n\nb\nc']);
    final long = '${'中' * 2047}🥭${'A' * 10000}';
    final parts = splitText(long);
    expect(parts.join(), long);
    for (final part in parts) {
      expect(part.length, lessThanOrEqualTo(2048));
      expect(utf8.decode(utf8.encode(part)), part);
    }
  });

  test('异步传输按字节上限读取，块可单独还原', () async {
    final data = utf8.encode('分块验证𝄞' * 20000);
    await file.writeAsBytes([...data, 0, 1]);
    final chunks = await encodedFile(file.path, data.length).toList();
    expect(chunks.length, greaterThan(1));
    expect(chunks.expand((chunk) => base64Decode(chunk.data)), data);
    expect(
      await encodedFile(file.path, data.length).first.then((c) => c.ole),
      isFalse,
    );
  });

  test('未绑定的控制器不执行指令', () async {
    final controller = DocViewerController();
    addTearDown(controller.dispose);
    expect(controller.isReady, isFalse);
    expect(controller.sheetIndex, -1);
    expect(await controller.selectSheet(0), isFalse);
    expect(await controller.nextPage(), isFalse);
  });
}
