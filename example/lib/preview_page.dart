import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:material_ui/material_ui.dart';

/// 工具栏和弹窗完全属于示例应用，宿主可以自由替换或省略。
class PreviewPage extends StatefulWidget {
  const PreviewPage({
    super.key,
    required this.path,
    required this.name,
    this.preloader,
  });

  final DocViewerPreloader? preloader;

  final String path;
  final String name;

  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> {
  final controller = DocViewerController();
  double initialFontSize = 16;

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
    final size = controller.fontSize;
    if (sheets.isEmpty && count == 0 && size == null) {
      return const SizedBox.shrink();
    }
    final page = controller.page;
    return Material(
      color: Colors.white,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            if (size != null) ...[
              IconButton(
                onPressed: size <= 8
                    ? null
                    : () => controller.setFontSize((size - 3).clamp(8.0, 36.0)),
                tooltip: '缩小字号',
                icon: const Icon(Icons.text_decrease),
              ),
              TextButton(
                onPressed: () => controller.setFontSize(initialFontSize),
                child: Text('${size.toStringAsFixed(0)} px · 重置'),
              ),
              IconButton(
                onPressed: size >= 36
                    ? null
                    : () => controller.setFontSize((size + 3).clamp(8.0, 36.0)),
                tooltip: '放大字号',
                icon: const Icon(Icons.text_increase),
              ),
            ],
            if (sheets.length == 1)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 12,
                ),
                child: Text(sheets.single),
              )
            else if (sheets.isNotEmpty && controller.sheetIndex >= 0)
              TextButton.icon(
                onPressed: _chooseSheet,
                icon: const Icon(Icons.table_chart_outlined),
                label: Text('${sheets[controller.sheetIndex]} ▾'),
              ),
            if (count > 1 || (count == 1 && size == null)) ...[
              IconButton(
                onPressed: page > 1 ? () => controller.goToPage(1) : null,
                tooltip: '首页',
                icon: const Icon(Icons.first_page),
              ),
              IconButton(
                onPressed: page > 1 ? controller.previousPage : null,
                tooltip: '上一页',
                icon: const Icon(Icons.chevron_left),
              ),
              Text('$page / $count'),
              IconButton(
                onPressed: page < count ? controller.nextPage : null,
                tooltip: '下一页',
                icon: const Icon(Icons.chevron_right),
              ),
              IconButton(
                onPressed: page < count
                    ? () => controller.goToPage(count)
                    : null,
                tooltip: '末页',
                icon: const Icon(Icons.last_page),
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
              preloader: widget.preloader,
              onEvent: (event) {
                if (event.type == 'rendered') {
                  initialFontSize = controller.fontSize ?? 16;
                }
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
