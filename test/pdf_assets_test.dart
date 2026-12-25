import 'dart:convert';
import 'dart:io';

import 'package:fl_doc_viewer/src/pdf_assets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PDF 资源按原始文件名读取，支持多个并发请求', () async {
    final assets = PdfAssets('assets/pdf/');
    final expected = {
      'UniGB-UCS2-H.bcmap': 43366,
      'UniCNS-UTF8-H.bcmap': 53629,
      'UniJIS-UTF16-H.bcmap': 39443,
      'UniKS-UTF32-V.bcmap': 168,
      'Adobe-GB1-UCS2.bcmap': 33974,
      'FoxitDingbats.pfb': 29513,
      'FoxitSymbol.pfb': 16729,
      'jbig2.wasm': 104852,
      'openjpeg.wasm': 252032,
    };
    await Future.wait(
      [...expected.keys, 'UniGB-UCS2-H.bcmap'].map((name) async {
        final data = base64Decode((await assets.fetch(name))!);
        expect(data.length, expected[name], reason: name);
      }),
    );
    expect(await assets.fetch('missing.bcmap'), isNull);
    expect(await assets.fetch('../pdf.js.gz'), isNull);
    expect(await assets.fetch('LiberationSans-Regular.ttf'), isNull);
  });

  final source = Directory('frontend/node_modules/pdfjs-dist/cmaps');
  test('逐字节比对全部 CMap 和 PDF.js 原始文件', () async {
    final assets = PdfAssets('assets/pdf/');
    for (final file in source.listSync().whereType<File>()) {
      if (!file.path.endsWith('.bcmap')) continue;
      final name = file.uri.pathSegments.last;
      final data = base64Decode((await assets.fetch(name))!);
      expect(data, file.readAsBytesSync(), reason: name);
    }
  }, skip: !source.existsSync() ? '需要先在 frontend 执行 npm ci' : false);
}
