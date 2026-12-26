import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 每个预览会话只解压用到的映射表分组。只允许读取随包分发的资源。
class PdfAssets {
  PdfAssets(this.prefix);

  final String prefix;
  final _groups = <String, Future<Map<String, Uint8List>>>{};
  static final _unicode = RegExp(r'^Uni(GB|CNS|JIS|KS)');

  Future<Uint8List> _load(String asset) async =>
      Uint8List.sublistView(await rootBundle.load('$prefix$asset'));

  Future<Map<String, Uint8List>> _loadGroup(String group) async =>
      compute(_unpack, await _load('$group.bcmap.gz'));

  Future<String?> fetch(String name) async {
    if (name.endsWith('.bcmap')) {
      final group = _unicode.firstMatch(name)?.group(1) ?? 'other';
      final files = await (_groups[group] ??= _loadGroup(group));
      final bytes = files[name];
      return bytes == null ? null : base64Encode(bytes);
    }
    if (name == 'FoxitSymbol.pfb' || name == 'FoxitDingbats.pfb') {
      return base64Encode(await _load(name));
    }
    if (name == 'jbig2.wasm' || name == 'openjpeg.wasm') {
      return compute(_decodeWasm, await _load('$name.gz'));
    }
    return null;
  }
}

String _decodeWasm(Uint8List data) => base64Encode(gzip.decode(data));

// frontend/build.mjs 写入一行 JSON 索引，随后按索引顺序交错存放各文件的块。
Map<String, Uint8List> _unpack(Uint8List data) {
  final bytes = gzip.decode(data);
  final end = bytes.indexOf(10);
  final header = jsonDecode(utf8.decode(bytes.sublist(0, end))) as Map;
  final block = header['block'] as int;
  final sizes = (header['sizes'] as Map).cast<String, int>();
  if (block <= 0 ||
      sizes.values.fold(end + 1, (n, size) => n + size) != bytes.length) {
    throw const FormatException('Invalid CMap index');
  }
  final files = sizes.map((name, size) => MapEntry(name, Uint8List(size)));
  var cursor = end + 1;
  for (var offset = 0; cursor < bytes.length; offset += block) {
    for (final file in files.values) {
      if (offset >= file.length) continue;
      final limit = min(offset + block, file.length);
      file.setRange(offset, limit, bytes, cursor);
      cursor += limit - offset;
    }
  }
  return files;
}
