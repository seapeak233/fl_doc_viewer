import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:fast_gbk/fast_gbk.dart';

typedef TextDocument = ({String encoding, List<String> blocks});

/// 由 compute 调用。按文件长度限制读取，避免检查文件后追加的数据突破上限。
Future<TextDocument> readTextFile((String, int) input) async {
  final file = await File(input.$1).open();
  final Uint8List bytes;
  try {
    bytes = await file.read(input.$2);
  } finally {
    await file.close();
  }
  if (bytes.length != input.$2) throw const FileSystemException('文件长度已变化');
  final String text;
  String encoding = 'utf-8';
  if (bytes.length >= 2 &&
      ((bytes[0] == 0xff && bytes[1] == 0xfe) ||
          (bytes[0] == 0xfe && bytes[1] == 0xff))) {
    final little = bytes.first == 0xff;
    encoding = little ? 'utf-16le' : 'utf-16be';
    final data = ByteData.sublistView(bytes);
    final units = Uint16List((bytes.length - 2) ~/ 2);
    for (var i = 0; i < units.length; i++) {
      units[i] = data.getUint16(2 * i + 2, little ? Endian.little : Endian.big);
    }
    text = String.fromCharCodes(units);
  } else {
    final bom =
        bytes.length >= 3 &&
        bytes[0] == 0xef &&
        bytes[1] == 0xbb &&
        bytes[2] == 0xbf;
    try {
      text = utf8.decode(bytes, allowMalformed: bom);
    } on FormatException {
      encoding = 'gbk';
      return (
        encoding: encoding,
        blocks: splitText(gbk.decode(bytes, allowMalformed: true)),
      );
    }
  }
  return (encoding: encoding, blocks: splitText(text));
}

/// 按行聚合为短段。超长行也限制单次排版量，切分时避开 UTF-16 代理对。
List<String> splitText(String text) {
  final blocks = <String>[];
  final normalized = text.replaceAll(RegExp(r'\r\n?'), '\n');
  var start = 0;
  while (start < normalized.length) {
    var end = min(start + 2048, normalized.length);
    if (end < normalized.length) {
      final cut = normalized.substring(start, end).lastIndexOf('\n');
      if (cut != -1) {
        end = start + cut;
      } else if (normalized.codeUnitAt(end) & 0xfc00 == 0xdc00) {
        end--;
      }
    }
    blocks.add(normalized.substring(start, end));
    start = end < normalized.length && normalized[end] == '\n' ? end + 1 : end;
  }
  return blocks;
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
    await for (final message in port) {
      if (message == null) break;
      if (message case (SendPort reply, FileChunk chunk)) {
        yield chunk;
        reply.send(null);
      } else {
        throw const FileSystemException('文件读取失败');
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
    await reply.first;
  }
}
