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
      final text = indexText((file.path, bytes.length, false));
      expect(text.encoding, encoding);
      expect(await readTextBlock(file.path, text, 0), '中文');
    }
  });

  test('10 MiB 超长单行不会常驻内存，支持首尾随机读和跨块字符', () async {
    final out = file.openWrite();
    out.write('${'x' * (textBlockBytes - 1)}🥭');
    for (var i = 0; i < 639; i++) {
      out.write('a' * textBlockBytes);
    }
    out.write('结束');
    await out.close();
    final index = indexText((file.path, await file.length(), false));
    expect(index.blocks.length, 641);
    expect(
      index.blocks.every((b) => b.end - b.start <= textBlockBytes),
      isTrue,
    );
    expect(await readTextBlock(file.path, index, 1), startsWith('🥭'));
    expect(await readTextBlock(file.path, index, 640), endsWith('结束'));
    expect(
      await readTextBlock(file.path, index, 0),
      'x' * (textBlockBytes - 1),
    );
    await file.writeAsString('short');
    await expectLater(
      readTextBlock(file.path, index, 1),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('UTF-16 代理对、GBK 双字节和 Markdown 代码围栏跨块', () async {
    for (final (bytes, expected) in [
      (
        [
          0xff,
          0xfe,
          ...List.filled(textBlockBytes - 2, 0),
          0x3e,
          0xd8,
          0x6d,
          0xdd,
        ],
        '🥭',
      ),
      ([...List.filled(textBlockBytes - 1, 65), 0xd6, 0xd0, 0xce, 0xc4], '中文'),
    ]) {
      await file.writeAsBytes(bytes);
      final index = indexText((file.path, bytes.length, false));
      expect(await readTextBlock(file.path, index, 1), expected);
    }
    await file.writeAsString('~~~dart\r\n${'code\r\n' * 3000}~~~\n');
    final index = indexText((file.path, await file.length(), true));
    expect(await readTextBlock(file.path, index, 1), startsWith('~~~\ncode'));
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
    expect(controller.fontSize, isNull);
    expect(await controller.setFontSize(18), isFalse);
    expect(await controller.selectSheet(0), isFalse);
    expect(await controller.nextPage(), isFalse);
  });
}
