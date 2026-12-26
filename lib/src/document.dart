import 'dart:io';

/// 支持的本地文档类型。
enum DocType {
  pdf(['pdf']),
  rtf(['rtf']),
  doc(['doc']),
  docx(['docx']),
  ppt(['ppt']),
  pptx(['pptx']),
  excel(['xlsx', 'xls']),
  markdown(['md', 'markdown', 'mdown', 'mkd', 'mkdn', 'mdx']),
  // 配置、日志、字幕及源码只按文本展示，不执行其中的指令。
  text([
    'txt',
    'text',
    'log',
    'csv',
    'tsv',
    'json',
    'jsonc',
    'json5',
    'xml',
    'yml',
    'yaml',
    'toml',
    'ini',
    'conf',
    'cfg',
    'properties',
    'env',
    'sql',
    'sh',
    'bash',
    'zsh',
    'fish',
    'bat',
    'cmd',
    'ps1',
    'js',
    'mjs',
    'cjs',
    'jsx',
    'ts',
    'tsx',
    'css',
    'scss',
    'sass',
    'less',
    'vue',
    'svelte',
    'dart',
    'java',
    'kt',
    'kts',
    'gradle',
    'groovy',
    'py',
    'rb',
    'php',
    'go',
    'rs',
    'c',
    'h',
    'cc',
    'cpp',
    'cxx',
    'hpp',
    'cs',
    'swift',
    'm',
    'mm',
    'scala',
    'lua',
    'pl',
    'r',
    'srt',
    'vtt',
    'ass',
    'diff',
    'patch',
    'proto',
    'graphql',
    'gql',
    'tex',
    'rst',
    'adoc',
    'org',
  ]);

  const DocType(this.extensions);
  final List<String> extensions;

  /// 接受文件名、路径或单独的扩展名，忽略大小写。
  static DocType? detect(String name) {
    final ext = name.split('/').last.split('.').last.toLowerCase();
    for (final type in values) {
      if (type.extensions.contains(ext)) return type;
    }
    return null;
  }
}

/// 来自本地读取流程或 JS 的事件。文档内容及链接均视为不可信输入。
class DocEvent {
  const DocEvent(this.type, [this.data = const {}]);
  final String type;
  final Map<String, dynamic> data;

  static DocEvent? fromMessage(Object? value) {
    if (value case {'type': String type, 'data': Map data}) {
      if (data.keys.every((key) => key is String)) {
        return DocEvent(type, Map<String, dynamic>.unmodifiable(data));
      }
    }
    return null;
  }
}

Future<int> checkFile(String path, int limit) async {
  final absolute =
      path.startsWith('/') ||
      (Platform.isWindows && RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(path));
  if (!absolute || path.startsWith('//') || path.contains('\x00')) {
    throw const DocEvent('error', {'code': 'invalidPath'});
  }
  final stat = await File(path).stat();
  if (stat.type != FileSystemEntityType.file) {
    throw const DocEvent('error', {'code': 'unreadable'});
  }
  if (stat.size == 0) throw const DocEvent('error', {'code': 'empty'});
  if (stat.size > limit) throw const DocEvent('error', {'code': 'tooLarge'});
  return stat.size;
}
