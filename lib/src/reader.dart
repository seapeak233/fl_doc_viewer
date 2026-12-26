import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:fast_gbk/fast_gbk.dart';

// 只保存字节偏移和跨块的代码围栏。文件内容留在磁盘上。
const textBlockBytes = 16 * 1024;
typedef TextBlock = ({int start, int end, String fence});
typedef TextIndex = ({String encoding, List<TextBlock> blocks});

String _decode(Uint8List bytes, String encoding, {bool strict = false}) {
  if (encoding == 'utf-8') return utf8.decode(bytes, allowMalformed: !strict);
  if (encoding == 'gbk') return gbk.decode(bytes, allowMalformed: true);
  final endian = encoding == 'utf-16le' ? Endian.little : Endian.big;
  final data = ByteData.sublistView(bytes);
  final units = Uint16List(bytes.length ~/ 2);
  for (var i = 0; i < units.length; i++) {
    units[i] = data.getUint16(2 * i, endian);
  }
  return String.fromCharCodes(units);
}

/// 在后台 isolate 中扫描。无 BOM 的文件即使后半段才出现 GBK，也会重新索引。
TextIndex indexText((String, int, bool) input) {
  final (path, length, markdown) = input;
  final file = File(path).openSync();
  try {
    final prefix = file.readSync(min(length, 3));
    TextIndex scan(String encoding, int skip) {
      final blocks = <TextBlock>[];
      var start = skip;
      var fence = '';
      final markers = RegExp(
        r'^ {0,3}(\x60{3,}|~{3,})([^\r\n]*)',
        multiLine: true,
      );
      while (start < length) {
        file.setPositionSync(start);
        final size = min(textBlockBytes + 2, length - start);
        final bytes = file.readSync(size);
        if (bytes.length != size) {
          throw const FileSystemException('File length changed');
        }
        final cut = size <= textBlockBytes ? size : _boundary(bytes, encoding);
        blocks.add((start: start, end: start + cut, fence: fence));
        if (markdown || (encoding == 'utf-8' && skip == 0)) {
          final text = _decode(
            Uint8List.sublistView(bytes, 0, cut),
            encoding,
            strict: skip == 0,
          );
          if (markdown) {
            for (final match in markers.allMatches(text)) {
              final mark = match[1]!;
              if (fence.isEmpty) {
                fence = mark;
              } else if (mark.startsWith(fence) && match[2]!.trim().isEmpty) {
                fence = '';
              }
            }
          }
        }
        start += cut;
      }
      if (blocks.isEmpty) blocks.add((start: start, end: start, fence: ''));
      return (encoding: encoding, blocks: blocks);
    }

    if (prefix case [0xff, 0xfe, ...]) return scan('utf-16le', 2);
    if (prefix case [0xfe, 0xff, ...]) return scan('utf-16be', 2);
    if (prefix case [0xef, 0xbb, 0xbf]) return scan('utf-8', 3);
    try {
      return scan('utf-8', 0);
    } on FormatException {
      return scan('gbk', 0);
    }
  } finally {
    file.closeSync();
  }
}

// 优先空行、其次换行。没有换行的长段落按字符边界硬切。
int _boundary(Uint8List bytes, String encoding) {
  final wide = encoding.startsWith('utf-16');
  final step = wide ? 2 : 1;
  final endian = encoding == 'utf-16le' ? Endian.little : Endian.big;
  final data = ByteData.sublistView(bytes);
  int unit(int i) => wide ? data.getUint16(i, endian) : bytes[i];
  var line = 0;
  for (var i = textBlockBytes - step; i >= textBlockBytes ~/ 2; i -= step) {
    if (unit(i) != 10) continue;
    if (line == 0) line = i + step;
    if (unit(i - step) == 10 ||
        (unit(i - step) == 13 && unit(i - 2 * step) == 10)) {
      return i + step;
    }
  }
  if (line != 0) return line;
  var end = textBlockBytes;
  if (wide) {
    if (unit(end - 2) & 0xfc00 == 0xd800) end -= 2;
  } else if (encoding == 'gbk') {
    var i = 0;
    while (i < end) {
      i += bytes[i] >= 0x81 && bytes[i] <= 0xfe ? 2 : 1;
    }
    if (i > end) end--;
  } else {
    while (end > 0 && bytes[end] & 0xc0 == 0x80) {
      end--;
    }
    if (end == 0) throw const FormatException('invalid UTF-8');
  }
  return end;
}

Future<String> readTextBlock(String path, TextIndex index, int number) async {
  final block = index.blocks[number];
  final file = await File(path).open();
  try {
    await file.setPosition(block.start);
    final size = block.end - block.start;
    final bytes = await file.read(size);
    if (bytes.length != size) {
      throw const FileSystemException('File length changed');
    }
    final text = _decode(bytes, index.encoding);
    final fence = block.fence;
    return fence.isEmpty ? text : '$fence\n$text';
  } finally {
    await file.close();
  }
}

typedef FileChunk = ({String data, int length, bool ole});

/// 每次只编码一块，等 WebView 确认后再继续读取。提前离开页面时终止工作 isolate。
Stream<FileChunk> encodedFile(String path, int length) async* {
  final port = ReceivePort();
  final worker = await Isolate.spawn(
    _encode,
    (port.sendPort, path, length),
    onExit: port.sendPort,
    onError: port.sendPort,
  );
  try {
    final events = StreamIterator(port);
    while (await events.moveNext()) {
      final message = events.current;
      if (message == null) break;
      if (message case (SendPort reply, FileChunk chunk)) {
        var resume = false;
        try {
          yield chunk;
          resume = true;
        } finally {
          reply.send(resume);
          // 页面提前退出时也要等 openRead 关闭文件句柄。
          if (!resume) await events.moveNext();
        }
      } else {
        throw const FileSystemException('File read failed');
      }
    }
  } finally {
    port.close();
    worker.kill(priority: Isolate.immediate);
  }
}

Future<void> _encode((SendPort, String, int) input) async {
  final (send, path, length) = input;
  await for (final bytes in File(path).openRead(0, length)) {
    final reply = ReceivePort();
    final FileChunk chunk = (
      data: base64Encode(bytes),
      length: bytes.length,
      ole:
          bytes.length >= 4 &&
          bytes[0] == 0xd0 &&
          bytes[1] == 0xcf &&
          bytes[2] == 0x11 &&
          bytes[3] == 0xe0,
    );
    send.send((reply.sendPort, chunk));
    if (await reply.first != true) break;
  }
}
