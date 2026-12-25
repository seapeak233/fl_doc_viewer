import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'adapters/inappwebview.dart';
import 'adapters/webview_flutter.dart';
import 'preview_page.dart';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: const Color(0xff2255ac),
      scaffoldBackgroundColor: const Color(0xfff5f7fb),
    ),
    home: const HomePage(),
  ),
);

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const adapters = <String, DocWebViewAdapter>{
    'webview_flutter': FlutterDocWebView.new,
    'flutter_inappwebview': InAppDocWebView.new,
  };
  String selected = adapters.keys.first;
  late DocViewerPreloader preloader = DocViewerPreloader(
    webViewAdapter: adapters[selected],
  );

  void _changeAdapter(String? name) {
    if (name == null || name == selected) return;
    unawaited(preloader.dispose());
    setState(() {
      selected = name;
      preloader = DocViewerPreloader(webViewAdapter: adapters[name]);
    });
    unawaited(preloader.warmUp());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(preloader.warmUp());
    });
  }

  @override
  void dispose() {
    unawaited(preloader.dispose());
    super.dispose();
  }

  static const samples = [
    ('sample.pdf', '本地阅读指南', Color(0xffc33c37)),
    ('sample.docx', '徒步装备清单', Color(0xff2861b2)),
    ('sample.xlsx', '出行预算', Color(0xff167552)),
    ('sample.pptx', '周末徒步计划', Color(0xffc05923)),
    ('sample.txt', '行前备忘', Color(0xff466178)),
    ('sample.md', '格式与链接示例', Color(0xff4c5870)),
    ('sample.doc', '旧版 Word', Color(0xff2861b2)),
    ('sample.ppt', '旧版 PowerPoint', Color(0xffc05923)),
    ('symbols.pdf', '数学符号与公式', Color(0xffc33c37)),
    ('symbols.docx', '数学符号与公式', Color(0xff2861b2)),
    ('protected.pdf', '密码示例 · demo123', Color(0xffc33c37)),
    ('protected.docx', '密码示例 · demo123', Color(0xff2861b2)),
    ('protected.xlsx', '密码示例 · demo123', Color(0xff167552)),
    ('protected.pptx', '密码示例 · demo123', Color(0xffc05923)),
  ];

  Future<void> _open(BuildContext context, {String? sample}) async {
    final String name;
    final String? path;
    try {
      if (sample != null) {
        name = sample;
        final bytes = await rootBundle.load('samples/$name');
        final file = File('${Directory.systemTemp.path}/fl_doc_viewer_$name');
        await file.writeAsBytes(Uint8List.sublistView(bytes));
        path = file.path;
      } else {
        final files = await FilePicker.pickFiles();
        if (files.isEmpty) return;
        name = files.first.name;
        path = files.first.path;
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('读取文件失败')));
      }
      return;
    }
    if (!context.mounted) return;
    if (path == null || DocType.detect(name) == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请选择支持的本地文档')));
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            PreviewPage(path: path!, name: name, preloader: preloader),
      ),
    );
    if (mounted) unawaited(preloader.warmUp());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 42, 22, 24),
            children: [
              const Text(
                '本地文档预览',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 28),
              ),
              const SizedBox(height: 8),
              const Text(
                '离线阅读 PDF、Office、文本和 Markdown。',
                style: TextStyle(color: Color(0xff536278)),
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                initialValue: selected,
                decoration: const InputDecoration(
                  labelText: 'WebView',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.web_asset),
                ),
                items: [
                  for (final name in adapters.keys)
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: _changeAdapter,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _open(context),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.folder_open),
                label: const Text('选择本地文档'),
              ),
              const SizedBox(height: 36),
              const Text(
                '离线示例',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
              ),
              const SizedBox(height: 12),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final (ext, title, color) in samples)
                      ListTile(
                        minTileHeight: 72,
                        leading: Container(
                          width: 52,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: .09),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            ext.split('.').last.toUpperCase(),
                            style: TextStyle(
                              fontSize: 12,
                              color: color,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Text(title),
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: Color(0xff97a2b3),
                        ),
                        onTap: () => _open(context, sample: ext),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
