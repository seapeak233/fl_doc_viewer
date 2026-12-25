import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:flutter/material.dart';

/// 工具栏和弹窗完全属于示例应用，宿主可以自由替换或省略。
class PreviewPage extends StatefulWidget {
  const PreviewPage({super.key, required this.path, required this.name});

  final String path;
  final String name;

  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> {
  final controller = DocViewerController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _chooseSheet() async {
    final sheets = controller.sheets;
    final result = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Text(
                '切换工作表',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                itemCount: sheets.length,
                separatorBuilder: (_, _) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final selected = index == controller.sheetIndex;
                  return ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    selected: selected,
                    selectedColor: const Color(0xff15674c),
                    selectedTileColor: const Color(0xffe7f5ef),
                    leading: const Icon(Icons.table_chart_outlined),
                    title: Text(sheets[index]),
                    trailing: selected ? const Icon(Icons.check_rounded) : null,
                    onTap: () => Navigator.pop(context, index),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (mounted && result != null && result != controller.sheetIndex) {
      await controller.selectSheet(result);
    }
  }

  Widget _toolbar(BuildContext context) {
    if (!controller.isReady) return const SizedBox.shrink();
    final sheets = controller.sheets;
    final count = controller.pageCount;
    if (sheets.isEmpty && count <= 1) return const SizedBox.shrink();
    return Material(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (sheets.isNotEmpty && controller.sheetIndex >= 0)
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _chooseSheet,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xff15674c),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.table_chart_outlined, size: 19),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            sheets[controller.sheetIndex],
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.expand_more, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            if (count > 1) ...[
              IconButton(
                onPressed: controller.page > 1 ? controller.previousPage : null,
                tooltip: '上一页',
                icon: const Icon(Icons.chevron_left),
              ),
              Text('${controller.page} / $count'),
              IconButton(
                onPressed: controller.page < count ? controller.nextPage : null,
                tooltip: '下一页',
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.name)),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: DocViewer(
              path: widget.path,
              fileName: widget.name,
              controller: controller,
              onEvent: (event) {
                if (event.type == 'linkTap') {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('已拦截链接 ${event.data['href']}')),
                  );
                }
              },
              errorBuilder: (_, event) =>
                  Center(child: Text('预览失败（${event.data['code']}）')),
            ),
          ),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => _toolbar(context),
          ),
        ],
      ),
    ),
  );
}
