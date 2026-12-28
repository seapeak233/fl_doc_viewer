# fl_doc_viewer

[![pub package](https://img.shields.io/pub/v/fl_doc_viewer.svg)](https://pub.dev/packages/fl_doc_viewer)

[English](README.md) · 中文

在 Flutter 的 Android 和 iOS 应用中离线预览本地 PDF、Office、RTF、Markdown 和文本文件。应用负责选择文件、下载、权限和缓存。所有格式共用同一个 `DocViewer` 入口，每份文档独占一个 WebView。渲染脚本、PDF 字符映射、符号字体和解码器随包提供，无需 CDN、本地 HTTP 服务或 Node.js。

<p>
  <img src="https://raw.githubusercontent.com/seapeak233/fl_doc_viewer/main/doc/images/home.png" width="29%" alt="Example">
  <img src="https://raw.githubusercontent.com/seapeak233/fl_doc_viewer/main/doc/images/android-pdf.png" width="29%" alt="PDF">
  <img src="https://raw.githubusercontent.com/seapeak233/fl_doc_viewer/main/doc/images/password.png" width="29%" alt="密码提示">
</p>

## 安装

核心库需要 Flutter 3.32+ 和 Dart 3.8+，不依赖任何 WebView 插件。**接入时选择一个适配器即可**。插件对 Flutter 版本可能有更高要求。

将下表中的一个适配器文件复制到应用的 `lib/adapters/` 目录，添加对应依赖。示例应用同时引入三套插件，方便在首页切换验证。

| 插件 | 适配器文件 | 示例使用的依赖 |
| --- | --- | --- |
| Flutter 官方 WebView | [webview_flutter.dart](example/lib/adapters/webview_flutter.dart) | `webview_flutter: ^4.14.1`、`webview_flutter_android: ^4.13.0`、`webview_flutter_wkwebview: ^3.26.0` |
| InAppWebView | [inappwebview.dart](example/lib/adapters/inappwebview.dart) | `flutter_inappwebview: ^6.2.0-beta.3` |
| [webview_all](https://pub.dev/packages/webview_all) | [webview_all.dart](example/lib/adapters/webview_all.dart) | `webview_all: ^1.5.6`、`webview_all_android: ^1.5.6`、`webview_all_wkwebview: ^1.5.6` |

官方插件和 `webview_all` 的适配器都直接使用 Android 和 iOS 的平台 API，因此需要添加表中对应的三个依赖。Android 关闭文件和内容 URI 访问。iOS 使用 `WKWebView`，关闭脚本自动开窗、链接预览和前进后退手势。以官方插件为例。

```yaml
dependencies:
  fl_doc_viewer: ^0.1.0
  webview_flutter: ^4.14.1
  webview_flutter_android: ^4.13.0
  webview_flutter_wkwebview: ^3.26.0
```

## 选择适配器

在 `main.dart` 中创建预览组件或预热器之前，注册全局默认适配器。

```dart
import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:flutter/material.dart';
import 'adapters/webview_flutter.dart';

void main() {
  DocViewer.configure(webViewAdapter: FlutterDocWebView.new);
  runApp(const MyApp());
}
```

使用 `webview_all` 时改为导入 `adapters/webview_all.dart` 并传入 `AllDocWebView.new`。使用 InAppWebView 时导入 `adapters/inappwebview.dart` 并传入 `InAppDocWebView.new`。该适配器使用 beta 版插件提供的主页面通信限制。

也可以跳过全局注册，直接传入 `DocViewer(path: path, webViewAdapter: FlutterDocWebView.new)`。组件显式指定的适配器优先，其次是预热器绑定的适配器，最后使用全局默认值。均未配置时返回 `missingAdapter`。建议传构造函数或保存好的工厂函数，避免每次重建时更换适配器导致重新加载。

## 快速开始

将组件放进尺寸有限的布局中，例如 `Scaffold.body` 或 `Expanded`。

```dart
import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:flutter/material.dart';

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
          Center(child: Text("Preview failed (${event.data['code']})")),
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
| Excel | `xls`、`xlsx` | 连续滚动，后台分批读取已保存的值，回收离屏行。轻触单元格标出行列，再次轻触取消。切表时记住各表的阅读位置 |
| PowerPoint | `ppt`、`pptx` | 连续纵向滚动，仅挂载视口附近的幻灯片 |
| 富文本 | `rtf` | rtf.js 离线渲染文字样式、对齐方式、内嵌图片和 HTTP(S) 链接，WebView 解码 GBK 等常用代码页。整篇滚动，不加载外部资源。复杂排版和少见编码可能存在差异 |
| 文本 | `txt`、`log`、`csv`、`json`、`yaml`、`dart`、`srt` 等 | 原文显示，源码及配置默认等宽字体，可指定 `DocType.text` |
| Markdown | `md`、`markdown`、`mdown`、`mkd`、`mkdn`、`mdx` | 表格、围栏代码块、链接和内嵌位图。关闭原始 HTML，不执行 MDX，外链图片显示替代文字 |

**文本与 Markdown** 在后台 isolate 中按最多 16 KiB 一块扫描文件并建立字节索引，优先空行和换行，超长单行按字符边界拆分。首次显示前需扫描完整文件。WebView 只读取当前块及相邻块，滚远后清空正文，仅保留占位。支持 UTF-8、带 BOM 的 UTF-16 LE/BE 和 GBK 回退，自动识别可能有误。Markdown 优先在本地 Worker 中逐块解析，跨块延续代码围栏。超长表格、列表、图片或跨块引用可能断开。

**PDF、Office 和 RTF** 通过后台 isolate 分块传输，每块等 WebView 确认后继续。解析器仍需完整文件或文档模型。DOC 和 DOCX 主体超过 256 个顶层元素时按每组 32 个元素渲染，长文档页码代表阅读分组。短文档按分页符和段落估算分页。旧版 DOC、超大表格、复杂分节和图片密集文档仍可能占用较多内存，`maxBytes` 只限制输入大小。排版、页码、图表和字体可能与桌面软件不同。只读预览不支持编辑、公式重算和幻灯片动画。

部分导出工具把 MHTML 网页归档保存为 `.doc`。阅读器从 `multipart/related` 中提取 HTML 正文和内嵌位图，只保留基本排版，不执行原始脚本、不加载外部资源。

Excel、文本、Markdown 和 RTF 支持双指分档缩放，范围为 8–36 CSS 像素，每档 3 像素，到边界时取上下限。表格随字号调整列宽和行高，行号和列标固定。单工作表可直接显示名称，多工作表再提供切换入口。

长按正文可选字复制。适配器应保留系统选字菜单。若长按没有生成选区，阅读器会尝试选中触点处的文字或单元格并显示复制按钮。PDF 按页叠加可选文字层。扫描图片、转为轮廓的字形和缺少文字映射的页面无法保证复制结果，阅读器不执行 OCR。

## 操作栏与控制器

[示例页面](example/lib/preview_page.dart) 在 WebView 下方放置可横向滚动的 Flutter 按钮栏，按格式显示字号、翻页及工作表菜单。接入时可自行选择要显示的操作。以下代码置于 `State` 内。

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
| `sheets`、`sheetIndex` | `selectSheet(0)` 切换到第一个可见工作表。无工作表时下标为 -1。表格的 `page` 和 `pageCount` 均为 0，不发送 `pageChanged` |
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

错误码包括 `missingAdapter`、`invalidPath`、`unreadable`、`empty`、`tooLarge`、`unsupported`、`assets`、`engine`、`transfer`、`timeout`、`render`。[加密样本](example/samples) 中 PDF、DOCX、XLSX、PPTX 密码均为 `demo123`。旧版 Office 的加密支持取决于底层解析器。

## 开发与测试

从仓库根目录执行。修改前端时另用 Node.js 24 重建资源并运行浏览器测试。首次安装需访问 npm 和 SheetJS 分发站。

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
