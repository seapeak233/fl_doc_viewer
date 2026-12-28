# fl_doc_viewer

[![pub package](https://img.shields.io/pub/v/fl_doc_viewer.svg)](https://pub.dev/packages/fl_doc_viewer) · [English](https://github.com/seapeak233/fl_doc_viewer/blob/main/README.md) · 简体中文

**在 Flutter 的 Android 和 iOS 应用中离线预览本地文档。** 一个 `DocViewer` 组件就能读取 PDF、Word、Excel、PowerPoint、RTF、Markdown 和纯文本。你可以沿用项目里的 WebView 插件，用 Flutter 自定义翻页、切换工作表和调节字号的工具栏。

<p align="center">
  <img src="https://raw.githubusercontent.com/seapeak233/fl_doc_viewer/main/doc/images/pdf.png" width="32%" alt="PDF 翻页">
  <img src="https://raw.githubusercontent.com/seapeak233/fl_doc_viewer/main/doc/images/excel.png" width="32%" alt="Excel 工作表切换">
  <img src="https://raw.githubusercontent.com/seapeak233/fl_doc_viewer/main/doc/images/markdown.png" width="32%" alt="Markdown 图文、表格和字号调节">
</p>

把[截图中的文件](https://github.com/seapeak233/fl_doc_viewer/tree/main/doc/samples)保存到设备，在[示例应用](https://github.com/seapeak233/fl_doc_viewer/tree/main/example)中点击「选择本地文档」即可体验。截图来自 iOS 模拟器，使用 `webview_flutter`。示例应用通过 Flutter 组件实现底部工具栏和工作表菜单。

应用负责选取文件、申请权限、下载和缓存。渲染脚本、PDF 字符映射、符号字体和解码器随包提供。每份文档独占一个 WebView，无需 CDN、本地 HTTP 服务或 Node.js。

[安装](#安装) · [快速开始](#快速开始) · [格式支持](#支持的格式与大文件处理) · [控制器](#操作栏与控制器) · [常见问题](#常见问题)

## 安装

核心库需要 Flutter 3.44+ 和 Dart 3.12+，不依赖任何 WebView 插件。**接入时选择一个适配器即可**。插件对 Flutter 版本可能有更高要求。

从 `0.1.0` 升级时，请将依赖改为 `fl_doc_viewer: ^0.2.0`。内置密码框已迁移到 Flutter 官方的 [material_ui](https://pub.dev/packages/material_ui)。如果应用要像下方示例一样直接导入该包，请将它添加为直接依赖。

将下表中的一个适配器文件复制到应用的 `lib/adapters/` 目录，添加对应依赖。示例应用同时引入三套插件，方便在首页切换验证。

| 插件 | 适配器文件 | 示例使用的依赖 |
| --- | --- | --- |
| Flutter 官方 WebView | [webview_flutter.dart](https://github.com/seapeak233/fl_doc_viewer/blob/main/example/lib/adapters/webview_flutter.dart) | `webview_flutter: ^4.14.1`、`webview_flutter_android: ^4.13.0`、`webview_flutter_wkwebview: ^3.26.0` |
| InAppWebView | [inappwebview.dart](https://github.com/seapeak233/fl_doc_viewer/blob/main/example/lib/adapters/inappwebview.dart) | `flutter_inappwebview: ^6.2.0-beta.3` |
| [webview_all](https://pub.dev/packages/webview_all) | [webview_all.dart](https://github.com/seapeak233/fl_doc_viewer/blob/main/example/lib/adapters/webview_all.dart) | `webview_all: ^1.5.6`、`webview_all_android: ^1.5.6`、`webview_all_wkwebview: ^1.5.6` |

官方插件和 `webview_all` 的适配器都直接使用 Android 和 iOS 的平台 API，因此需要添加表中对应的三个依赖。Android 关闭文件和内容 URI 访问。iOS 使用 `WKWebView`，关闭脚本自动开窗、链接预览和前进后退手势。以官方插件为例。

```yaml
dependencies:
  fl_doc_viewer: ^0.2.0
  material_ui: ^1.1.0
  webview_flutter: ^4.14.1
  webview_flutter_android: ^4.13.0
  webview_flutter_wkwebview: ^3.26.0
```

## 选择适配器

在 `main.dart` 中创建预览组件或预热器之前，注册全局默认适配器。

```dart
import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:material_ui/material_ui.dart';
import 'adapters/webview_flutter.dart';

void main() {
  DocViewer.configure(webViewAdapter: FlutterDocWebView.new);
  runApp(const MyApp());
}
```

使用 `webview_all` 时改为导入 `adapters/webview_all.dart` 并传入 `AllDocWebView.new`。使用 InAppWebView 时导入 `adapters/inappwebview.dart` 并传入 `InAppDocWebView.new`。该适配器使用 beta 版插件提供的主页面通信限制。

也可以跳过全局注册，直接传入 `DocViewer(path: path, webViewAdapter: FlutterDocWebView.new)`。组件显式指定的适配器优先，其次是预热器绑定的适配器，最后使用全局默认值。均未配置时返回 `missingAdapter`。建议传构造函数或保存好的工厂函数，避免每次重建时更换适配器导致重新加载。

## 快速开始

注册适配器后，把组件放进 `Scaffold.body` 或 `Expanded` 等宽高有限的布局。如果下载缓存以哈希值命名，传入原始文件名就能识别格式。

```dart
Widget cachedReport(String localPath) => Scaffold(
  body: SafeArea(
    child: DocViewer(path: localPath, fileName: 'report.pdf'),
  ),
);
```

通过 `onEvent` 监听阅读状态，用 `errorBuilder` 自定义失败界面。文件传输完成后仍可能弹出密码框或遇到渲染错误，请等到 `rendered` 再发送控制指令。

```dart
import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:material_ui/material_ui.dart';

Widget preview(String path, String name) => Scaffold(
  appBar: AppBar(title: Text(name)),
  body: SafeArea(
    child: DocViewer(
      path: path,
      fileName: name,
      onEvent: (event) {
        if (event.type == 'pageChanged') {
          debugPrint("${event.data['page']} / ${event.data['pageCount']}");
        }
      },
      errorBuilder: (_, event) =>
          Center(child: Text("预览失败 (${event.data['code']})")),
    ),
  ),
);
```

- `path` 是可读的本地绝对路径。请先把 `content://` 或远程资源保存为本地文件，预览期间保持文件不变。同一路径内容被覆盖时，更新组件的 `key` 以重新加载。
- 指定的 `type` 优先，其次按 `fileName` 和 `path` 的扩展名识别。无后缀缓存可传 `fileName: '报告.pdf'` 或 `type: DocType.pdf`。`DocType.detect('XLSX')` 返回 `DocType.excel`，未知格式返回 `null`。
- 使用 `loadingBuilder` 和 `errorBuilder` 自定义提示。默认 `maxBytes` 为 32 MiB，`timeout` 为 60 秒，计时到首屏渲染完成。

## 支持的格式与大文件处理

| 格式 | 扩展名 | 读取和显示 |
| --- | --- | --- |
| PDF | `pdf` | PDF.js 按视口绘制和回收画布，按需加载字符映射、符号字体和图片解码器 |
| Word | `doc`、`docx` | 按宽度适配，支持表格、图片和 DOCX 公式。长文档分段渲染并回收离屏内容 |
| Excel | `xls`、`xlsx` | 固定行号与列标，支持合并单元格。分批读取已保存的值，回收离屏行。切表时记住各表的阅读位置 |
| PowerPoint | `ppt`、`pptx` | 连续纵向滚动，仅挂载视口附近的幻灯片 |
| 富文本 | `rtf` | rtf.js 离线渲染文字样式、对齐方式、内嵌图片和 HTTP(S) 链接，WebView 解码 GBK 等常用代码页。整篇滚动，不加载外部资源。复杂排版和少见编码可能存在差异 |
| 文本 | `txt`、`log`、`csv`、`json`、`yaml`、`dart`、`srt` 等 | 原文显示，源码及配置默认等宽字体，可指定 `DocType.text` |
| Markdown | `md`、`markdown`、`mdown`、`mkd`、`mkdn`、`mdx` | 表格、围栏代码块、链接和内嵌位图。关闭原始 HTML，不执行 MDX，外链图片显示替代文字 |

**文本与 Markdown** 在后台 isolate 中按最多 16 KiB 一块扫描文件并建立字节索引，优先空行和换行，超长单行按字符边界拆分。首次显示前需扫描完整文件。WebView 只读取当前块及相邻块，滚远后清空正文，仅保留占位。支持 UTF-8、带 BOM 的 UTF-16 LE/BE 和 GBK 回退，自动识别可能有误。Markdown 优先在本地 Worker 中逐块解析，跨块延续代码围栏。超长表格、列表、图片或跨块引用可能断开。

**PDF、Office 和 RTF** 通过后台 isolate 分块传输，每块等 WebView 确认后继续。解析器仍需完整文件或文档模型。DOC 和 DOCX 主体超过 256 个顶层元素时按每组 32 个元素渲染，长文档页码代表阅读分组。短文档按分页符和段落估算分页。旧版 DOC、超大表格、复杂分节和图片密集文档仍可能占用较多内存，`maxBytes` 只限制输入大小。排版、页码、图表和字体可能与桌面软件不同。只读预览不支持编辑、公式重算和幻灯片动画。

部分工具把 MHTML 网页归档保存为 `.doc`。Word 阅读器会从 `multipart/related` 中提取 HTML 正文和内嵌位图，保留基本排版，跳过脚本和外部资源。`.mht` 和 `.mhtml` 后缀不会自动识别。

## 阅读手势与字号

| 操作 | 适用格式 | 效果 |
| --- | --- | --- |
| 双指缩放 | Excel、文本、Markdown、RTF | 每档 3 个 CSS 像素，通常在 8–36 之间。Excel 同步调整列宽与行高，行号和列标保持固定 |
| 轻触单元格 | Excel | 高亮单元格和对应行列标，再次轻触取消 |
| `controller.setFontSize` | 文本、Markdown、RTF | 可设置 8–72 个 CSS 像素。Excel 仅支持手势调节，`fontSize` 为 `null` |

长按正文可选字复制。适配器应保留系统选字菜单。若长按没有生成选区，阅读器会尝试选中触点处的文字或单元格并显示复制按钮。PDF 按页叠加可选文字层。扫描图片、转为轮廓的字形和缺少文字映射的页面无法保证复制结果，阅读器不执行 OCR。

## 操作栏与控制器

[示例页面](example/lib/preview_page.dart) 在 WebView 下方放置可横向滚动的 Flutter 按钮栏，按格式显示字号、翻页及工作表菜单。示例每次调整 3 像素，范围为 8–36 像素，点击中间的字号可重置。以下代码放在 `State` 内，演示如何按 1 像素步长使用控制器的完整范围。

```dart
final controller = DocViewerController();

Widget reader(String path) => Column(
  children: [
    Expanded(child: DocViewer(path: path, controller: controller)),
    ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final size = controller.fontSize;
        if (!controller.isReady || size == null) return const SizedBox.shrink();
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              onPressed: size > 8 ? () => controller.setFontSize(size - 1) : null,
              icon: const Icon(Icons.text_decrease),
            ),
            Text('$size px'),
            IconButton(
              onPressed: size < 72 ? () => controller.setFontSize(size + 1) : null,
              icon: const Icon(Icons.text_increase),
            ),
          ],
        );
      },
    ),
  ],
);

@override
void dispose() {
  controller.dispose();
  super.dispose();
}
```

一个控制器同时绑定一个预览。监听 `isReady` 和以下状态。指令返回 `Future<bool>`，代表是否接受，实际变化以监听器或事件为准。未就绪或越界时可能返回 `false`。

| 状态 | 操作 |
| --- | --- |
| `page`、`pageCount` | `goToPage(3)`、`previousPage()`、`nextPage()`。从 1 开始，无分页时为 0。文本和 Markdown 页码代表分块 |
| `sheets`、`sheetIndex` | `selectSheet(0)` 切换到第一个可见工作表。无工作表时下标为 -1。示例对单表显示名称，多表提供切换菜单。表格的 `page` 和 `pageCount` 均为 0，不发送 `pageChanged` |
| `fontSize` | `setFontSize(20)` 调用 `window.flDoc.setFontSize(20)`，范围 8–72 CSS 像素，仅文本、Markdown 和 RTF 有效，其他格式返回空字号 |

`textStyle` 可配置初始字号、WebView 可用的字体族、行高和颜色。例如 `textStyle: const TextStyle(fontSize: 18, height: 1.6)`。

用 `readerColors` 匹配应用的阅读配色。Markdown 的标题随正文字号缩放，行内代码和代码块分开着色，宽表格可单独横滑。配色和 `textStyle` 在加载时读取，切换主题时更新 `key`。

```dart
Widget themedReader(BuildContext context, String path) {
  final colors = Theme.of(context).colorScheme;
  return DocViewer(
    key: ValueKey(colors),
    path: path,
    textStyle: TextStyle(color: colors.onSurface, fontSize: 15, height: 1.65),
    readerColors: DocReaderColors(
      background: colors.surface,
      blockBackground: colors.surfaceContainer,
      border: colors.outlineVariant,
      secondaryText: colors.onSurfaceVariant,
      link: colors.primary,
      inlineCode: colors.tertiary,
    ),
  );
}
```

## 可选预热

三套示例适配器均支持预热。`DocViewerPreloader()` 使用创建时的全局配置，也可以用 `DocViewerPreloader(webViewAdapter: FlutterDocWebView.new)` 单独指定。不同适配器之间不会共用预热实例。

默认按需创建。列表页首帧后调用 `warmUp()`，只加载一个空的本地 HTML 外壳。下个预览消费该容器，尚未就绪或预热失败时直接冷启动。返回列表后可以再次预热。预热会提前占用 WebView 内存，不会缓存上一次的文档或密码。完整生命周期见 [示例首页](example/lib/main.dart)。

```dart
final preloader = DocViewerPreloader();

@override
void initState() {
  super.initState();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) preloader.warmUp();
  });
}

Widget openFile(String path) => DocViewer(path: path, preloader: preloader);

@override
void dispose() {
  preloader.dispose();
  super.dispose();
}
```

## 接入其他 WebView

继承 [DocWebView](lib/src/web_view.dart)，将构造函数传给 `webViewAdapter`。核心负责文档传输、密码框、PDF 资源和异步回复。

1. 每个实例创建独立的 WebView。仅加载传入的 `html`，保留 CSP，启用 JavaScript，拦截导航并关闭文件访问。插件支持时将通信限制在主页面。
2. 在 `build(DocWebViewBridge bridge)` 中把 `FlDocChannel` 通道收到的字符串转交 `bridge.onMessage`。外壳和通道就绪后调用 `bridge.ready(evaluate)`。脚本执行器须返回原生布尔值或数字。通道 API 不同时，可通过 `ready` 的 `postMessage` 参数指定可信的 JS 函数表达式。
3. 主页面加载失败时调用 `bridge.fail()`，在 `dispose()` 中释放资源。如果插件支持预先加载并挂载同一个空容器，可覆盖 `warmUp()`，默认返回 `false`。

## 事件与密码

`onEvent` 接收 `DocEvent(type, data)`。页面禁用文件访问并拦截导航，CSP 禁止外部脚本、外部图片和网络连接。链接仅通知宿主，请在打开前校验来源和协议。

| 事件 | 数据及含义 |
| --- | --- |
| `ready`、`progress` | 开始读取，`loaded` / `total` 为字节数。文本在索引完成后报告一次进度 |
| `rendered` | 首屏就绪，按格式包含 `pageCount`、`sheets`、`encoding`、`fontSize`。页码或工作表事件可能先到达 |
| `pageChanged`、`sheetChanged` | `page` / `pageCount` 或 `name` / `index` / `pageCount` |
| `fontSizeChanged`、`linkTap` | 新字号 `fontSize` 或点击的 `href` |
| `passwordRequired` | 内置密码框处理输入，`retry` 表示重试。等待时暂停超时，密码不进入事件 |
| `fallback` | DOCX 或 PDF 页面退回文本，含 `mode` 和可选 `page`。图片、公式和布局可能丢失 |
| `error` | `code` 和可选 `message` |

内置密码输入、确认、密码错误和预览失败提示会跟随 Flutter 应用的语言，无需注册额外的 delegate。支持简体中文、繁体中文、英语、日语、韩语、法语、德语、西班牙语、葡萄牙语和俄语，其他语言回退到英语。可通过 `labels: DocViewerLabels.forLocale(const Locale("ja"))` 指定语言，或传入自定义 `DocViewerLabels`。使用 `errorBuilder` 时由宿主显示错误提示。

[加密示例文件](example/samples)中的 PDF、DOCX、XLSX、PPTX 密码均为 `demo123`。打开 `protected.pdf` 后先输错一次，即可验证 `passwordRequired` 事件中的 `retry: true`。旧版 Office 的加密支持取决于底层解析器。

## 常见问题

收到 `error` 事件后，先查看 `event.data['code']`。

| 现象或错误码 | 排查方式 |
| --- | --- |
| `missingAdapter` | 在创建组件前注册默认适配器，或直接传入 `webViewAdapter` |
| `invalidPath`、`unreadable`、`empty` | 等文件写入完成后传入本地绝对路径。URI 内容或 Flutter 资源要先保存到本地文件 |
| `unsupported` | 缓存文件缺少可识别的后缀时，传入原始 `fileName` 或指定 `type` |
| `tooLarge`、`timeout` | 对照 `DocViewer.defaultMaxBytes` 检查文件大小，在目标设备测量首屏耗时后再决定是否调高限制 |
| `assets`、`engine`、`transfer` | 修改依赖后重新构建应用。自定义适配器需检查桥接层能否返回原生布尔值和字节数 |
| `render` | 确认文件内容与扩展名一致，再用同一适配器打开相同格式的内置样本进行对照 |
| 覆盖文件后仍显示旧内容 | 让组件的 `key` 随版本变化，例如 `ValueKey((path, revision))` |

## 开发与测试

请先克隆仓库。示例应用需要 Dart 3.13.3 或更高版本。每组命令均从仓库根目录执行。修改前端时另用 Node.js 24 重建资源并运行浏览器测试。首次安装需访问 npm 和 SheetJS 分发站。

```sh
flutter pub get
flutter analyze
flutter test
cd example
flutter pub get
flutter devices
flutter run -d <device-id>
flutter test integration_test/viewer_test.dart -d <device-id>
```

在 Mac 上运行 iOS 示例时，先用 `open -a Simulator` 启动 iOS 15 或更高版本的模拟器，再把 `<device-id>` 替换为 `flutter devices` 列出的设备 ID。首页默认使用 `webview_flutter`，可在下拉菜单中切换。集成测试会依次运行三个适配器，可在测试命令末尾添加 `--plain-name webview_flutter` 只测官方插件。

```sh
cd frontend
npm ci
npm run build
CHROME_EXECUTABLE="/path/to/chrome-or-edge" npm test
```

## 许可与来源

项目代码采用 [Apache-2.0](LICENSE)，离线预览思路参考 [AndroidDocViewer](https://github.com/seapeak233/AndroidDocViewer)。[第三方声明](assets/THIRD_PARTY_NOTICES.txt) 随包提供，包含 PDF.js、SheetJS、docx-preview、rtf.js、markdown-it 等组件和资源的许可，可通过 `rootBundle.loadString('packages/fl_doc_viewer/assets/THIRD_PARTY_NOTICES.txt')` 读取。

本项目使用 [pptx-preview 的 npm 发行包](https://www.npmjs.com/package/pptx-preview/v/1.0.7)。npm 标注 ISC，[上游授权说明](https://github.com/501351981/pptx-preview/blob/main/LICENSE) 对 npm 包使用及仓库源码再分发作了区分。再分发时请保留原声明，授权范围有疑问时请向上游确认。
