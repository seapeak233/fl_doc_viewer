# fl_doc_viewer

在 Flutter 的 Android 和 iOS 应用中只读预览**已经保存到本地**的文档。宿主负责文件选择、权限、下载和缓存，组件只接收可读的绝对路径。渲染时无需联网、启动 HTTP 服务或配置 CDN。

<p>
  <img src="doc/images/home.png" width="30%" alt="示例应用的本地文档列表">
  <img src="doc/images/android-pdf.png" width="30%" alt="PDF 连续滚动阅读">
  <img src="doc/images/android-pptx.png" width="30%" alt="幻灯片宽度自适应">
</p>
<p>
  <img src="doc/images/android-sheets.png" width="30%" alt="示例应用自定义工作表弹窗">
  <img src="doc/images/android-text.png" width="30%" alt="Flutter 原生 TXT 阅读">
  <img src="doc/images/android-link.png" width="30%" alt="Markdown 链接回传到 Flutter">
</p>

| 格式 | 扩展名 | 阅读方式 |
| --- | --- | --- |
| PDF | `.pdf` | 按需绘制可见页和相邻页，内置 CMap 和符号字体，支持双指缩放 |
| Word | `.doc`、`.docx` | 旧版 Word 97–2003 正文、表格与图片，DOCX 页面适配和公式预览 |
| Excel | `.xlsx`、`.xls` | 可见工作表切换、分页、冻结行列编号，显示已有单元格值 |
| PowerPoint | `.ppt`、`.pptx` | 支持 PowerPoint 97–2003，逐张纵向滚动 |
| 纯文本 | `.txt`、`.log`、`.csv`、`.json`、`.yaml`、`.dart`、`.srt` 等 | Flutter 原生列表，支持正文、日志、配置、源码和字幕 |
| Markdown | `.md`、`.markdown`、`.mdown`、`.mkd`、`.mkdn`、`.mdx` | UTF-8 文本、表格、代码块和链接点击事件 |

PDF、Word 和 PowerPoint 按页纵向连续滚动，每页自动适配可用宽度，带窄边距和轻阴影。Word 优先使用文档中的分页信息，长篇单栏正文会按段落或表格边界估算分页。复杂分节、脚注、跨栏或超长表格可能保留为一张长页，页码与桌面 Word 可能不同。

只读预览，不提供编辑或保存。旧版 Office 需要真实的二进制文件，改扩展名的 HTML 或 RTF 不在支持范围内。Office 排版受系统字体和解析库限制，复杂图表、动画、嵌入媒体、旧版 XLS 编码和特殊 PDF 色彩空间可能与桌面应用有差异。Excel 只显示文件中已有的值，不重算公式。

## 快速开始

若应用和本仓库在同一父目录，在应用的 `pubspec.yaml` 中添加本地依赖。

```yaml
dependencies:
  fl_doc_viewer:
    path: ../fl_doc_viewer
```

执行 `flutter pub get` 后，在有明确尺寸的布局中使用 `DocViewer`。前端产物已随包提供，接入应用无需安装 Node.js。

```dart
import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:flutter/material.dart';

Widget preview(String localPath, String originalName) {
  return Scaffold(
    appBar: AppBar(title: Text(originalName)),
    body: SafeArea(
      child: DocViewer(
        path: localPath,
        fileName: originalName,
        onEvent: (event) {
          if (event.type == 'pageChanged') {
            debugPrint("${event.data['page']} / ${event.data['pageCount']}");
          }
        },
        errorBuilder: (context, event) => const Center(child: Text('无法预览')),
      ),
    ),
  );
}
```

- `path` 只接受本地绝对路径，例如应用沙箱中的文件。由宿主先把 `content://` 或其他来源转换为本地文件。`file://` URI 可在宿主侧用 `File.fromUri(uri).path` 转换。
- 显式传入的 `type` 优先级最高，其次是 `fileName`，最后是 `path`。无后缀缓存可传 `fileName: '汇报.pptx'` 或 `type: DocType.pptx`。用 `DocType.detect('XLSX')` 检查扩展名，未知类型返回 `null`。
- `loadingBuilder` 和 `errorBuilder` 可替换默认提示。文件内容在同一路径下被覆盖时，更新组件的 `key` 可重新加载。
- 默认 `maxBytes` 为 32 MiB，`timeout` 为 60 秒，覆盖首次读取到首屏渲染。分块传输后 JS 仍需整份文件，压缩文档解包也会占用额外内存。建议宿主按设备资源限制大小，并为失败场景提供系统打开入口。

## 自定义翻页和工作表选择

从 0.3.0 起，预览区不带翻页按钮或工作表菜单。PDF、Word 和幻灯片可直接滚动。Excel 默认显示首个可见工作表的第一页，每页最多 100 行，列多时会减少行数。需要切表或翻页时，由宿主把 `DocViewerController` 传给预览组件，在外部放置自己的控件。

下面的示例在 Flutter 的 `State` 中使用下拉菜单。完整的底部弹窗和翻页工具栏见 [PreviewPage](example/lib/preview_page.dart)。

```dart
final controller = DocViewerController();

@override
void dispose() {
  controller.dispose();
  super.dispose();
}

Widget buildPreview(String path) => Column(
  children: [
    Expanded(child: DocViewer(path: path, controller: controller)),
    ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.isReady || controller.sheets.isEmpty) {
          return const SizedBox.shrink();
        }
        return DropdownButton<int>(
          value: controller.sheetIndex,
          items: [
            for (final (index, name) in controller.sheets.indexed)
              DropdownMenuItem(value: index, child: Text(name)),
          ],
          onChanged: (index) async {
            if (index != null) await controller.selectSheet(index);
          },
        );
      },
    ),
  ],
);
```

- 每个控制器同时绑定一个预览组件。监听 `isReady`、`page`、`pageCount`、`sheets` 和 `sheetIndex` 更新界面。切换文件时自动重置状态。
- `goToPage(3)`、`nextPage()` 和 `previousPage()` 可定位页面或切换表格分页。页码从 1 开始，无分页时为 0。滚动阅读同样会通知监听器。
- `selectSheet(0)` 切换到首个可见工作表的第一页。下标从 0 开始，无工作表时为 -1。
- 这些方法返回 `Future<bool>`，表示指令是否被接受。未就绪、越界或表格正忙时可能返回 `false`。以监听器或事件通知的页面和工作表为准。

## 原生文本预览

[支持的扩展名](lib/src/document.dart) 会自动识别。无后缀或其他已知纯文本文件可传 `type: DocType.text`，可用 `textStyle` 自定义字体、字号和行高。源码和配置默认使用等宽字体，CSV、TSV 显示原文。文本模式不创建 WebView，也不执行文件中的代码。

后台 isolate 读取并解码整份文件，识别带 BOM 的 UTF-16 LE/BE，其余优先 UTF-8，无法解码的无 BOM 文本尝试 GBK。编码识别可能有误。Flutter 用 `ListView.builder` 按需布局文本块，超长单行会分段显示。解码后的内容保留在内存中，仍受 `maxBytes` 的输入大小限制。

## 密码与公式

<p>
  <img src="doc/images/password.png" width="30%" alt="居中输入文档密码">
  <img src="doc/images/math.png" width="30%" alt="Android 数学符号与公式预览">
</p>

当解析器要求打开密码时，组件会居中显示密码框和确认按钮。输入错误后可重新输入，错误提示出现在按钮下方。等待输入期间暂停超时计时，按确认后重新计时。密码只通过当前 WebView 的专用回调交给本地解析器，不写入文件，也不包含在 `onEvent` 中。

- 已用[示例文件](example/samples)验证 PDF、DOCX、XLSX、PPTX 的错误密码提示与重试。示例中所有 `protected.*` 文件的测试密码均为 `demo123`。
- DOC、XLS 和 PPT 的打开密码取决于底层库支持的旧版加密方式，尚未用加密的旧版文件验证。文件损坏、权限管理或不兼容的加密方式仍可能返回 `render`。
- [Word 符号样本](example/samples/symbols.docx) 和 [PDF 符号样本](example/samples/symbols.pdf) 包含上下标、根号、分数、几何符号、希腊字母和公式。Word 公式的排版依赖系统 WebView 对 MathML 的支持。PDF 生成时建议嵌入所需字体。
- DOCX 排版失败时尝试读取主文档正文。PDF 页面绘制失败时尝试提取该页文字。文本模式可能丢失布局、图片和公式结构，不能恢复源文件中已经丢失的字形或扫描件文字。

## 事件

`onEvent` 接收 `DocEvent(type, data)`。纯文本直接从 Dart 发出事件。其他格式的 JS 通过 `flDocEvent` 通道传递对象，新增的字符串事件名和数据字段会保留。组件不会为链接自动跳转。宿主应将链接和错误详情当作不可信数据，避免原样写入日志或转交系统执行。

| type | data | 含义 |
| --- | --- | --- |
| `ready` | 空 | 准备读取文本或传输文件 |
| `progress` | `loaded`、`total` | 已传输和总字节数，原生文本读取完成时发一次 |
| `passwordRequired` | `retry` | 首次请求为 false，密码错误后为 true，输入界面由组件处理 |
| `fallback` | `mode`、可选 `page` | 当前文档或 PDF 页已退回纯文本，mode 为 text |
| `pageChanged` | `page`、`pageCount` | PDF、Word、幻灯片或当前工作表的页码，从 1 开始 |
| `sheetChanged` | `name`、`index`、`pageCount` | 工作表名称、可见工作表下标（从 0 开始）和分页数 |
| `rendered` | 按格式包含 `pageCount`、`sheets` 或 `encoding` | 首屏完成。首个翻页或工作表事件可能先到达 |
| `linkTap` | `href` | 点击 HTML 链接，仅通知宿主 |
| `error` | `code`，可选 `message` | 文件、引擎或渲染失败 |

错误码包括 `invalidPath`、`unreadable`、`empty`、`tooLarge`、`unsupported`、`assets`、`engine`、`transfer`、`timeout` 和 `render`。

## 离线加载和体积

对于 WebView 格式，Dart 校验路径后从 Flutter 资产读取 [HTML 外壳](frontend/src/shell.html)，按当前格式解压脚本，遇到需要检测密码的 OLE 容器时再加载 Office 密码模块。在后台 isolate 解压脚本、分块读取文件和编码 Base64，每块等待 WebView 确认后再继续，不把路径拼进脚本。文件切换时销毁原会话。PDF 所需字体、字符映射和图像解码资源按文件名从包内读取。

PDF.js、SheetJS、旧版 DOC 和 Markdown 解析，以及 Office 密码模块优先使用随包分发的本地 Worker。Worker 无法启动时回退到 WebView 页面线程。PDF 和幻灯片只挂载视口附近的页面内容，滚远后释放画布或页面元素。Excel 分批创建单元格。DOCX、幻灯片解析和页面布局仍有同步工作，复杂或超大文件可能出现短暂停顿。

WebView 禁用文件和内容访问，拦截页面导航，Android 额外禁止网络加载。页面的 CSP 禁止外部脚本、外部图片、子框架、表单和网络连接。Markdown 关闭原始 HTML，外链图片只显示替代文字。宿主仍需校验文件来源和访问权限，文件大小上限无法限制压缩包解压后的大小。

[前端源码](frontend/src) 按格式用 esbuild 打包、压缩，再用 gzip 存放。PPTX 直接使用 npm 发行包，省去框架运行时。八份脚本合计约 1.41 MiB，含 PDF 资源、HTML 和第三方声明的资产总计约 **2.27 MiB**。实际安装包增量取决于宿主和平台。

其中 PDF 相关文件合计约 **1.14 MiB**，包括以下内容。

| 文件 | 体积 | 用途 |
| --- | ---: | --- |
| PDF.js 与 Worker | 512 KiB | 解析及绘制，不含完整工具栏、语言包和脚本沙箱 |
| CMap | 490 KiB | 保留 PDF.js 发行包中全部 168 份字符映射，按组压缩，在后台按需解压 |
| Symbol 和 ZapfDingbats | 45 KiB | 保留两份符号字体。未嵌入的普通标准字体由系统替代，字形可能因设备而异 |
| OpenJPEG 和 JBIG2 | 121 KiB | 支持使用 JPEG 2000 或 JBIG2 编码的图片和扫描件 |

字符映射和解码器的[打包脚本](frontend/build.mjs)与 [Dart 读取逻辑](lib/src/pdf_assets.dart) 配套使用。升级 PDF.js 后，执行 `npm run build` 和 `npm test`，并在项目根目录运行 `flutter test` 比对解压后的字符映射与上游文件。

## 开发与测试

Flutter 组件使用 `flutter_inappwebview ^6.2.0-beta.3`。示例在 Flutter 3.47.9、Android 14（WebView 113）和 iOS 27.1 模拟器验证。建议使用更新的系统 WebView。示例中的文件选择器是应用侧依赖。

```sh
flutter pub get
flutter analyze
flutter test
cd example
flutter run
# 指定模拟器或设备
flutter test integration_test/viewer_test.dart -d <device-id>
```

修改前端时使用 Node.js 24 和 npm，从仓库根目录执行以下命令。首次安装依赖需要访问 npm 和 SheetJS 官方分发站。提交时同步更新 `assets/`、锁文件和第三方声明。

```sh
cd frontend
npm ci
npm run build
CHROME_EXECUTABLE="/path/to/chrome-or-edge" npm test
```

浏览器测试覆盖新旧 Office、数学符号和原生公式、密码重试、纯文本回退、链接拦截、连续滚动、长正文分页、工作表切换、Worker 降级和错误事件。也可以通过 `npm test -- /path/to/example.pdf /path/to/example.docx` 指定额外验证文件。

## 许可证与来源

本项目自有代码采用 [Apache License 2.0](LICENSE)。离线预览思路参考 [AndroidDocViewer](https://github.com/seapeak233/AndroidDocViewer)，Flutter 组件、桥接和前端入口独立实现。第三方组件保留各自的版权与许可。

| 组件 | 版本 | 用途 | 许可 |
| --- | --- | --- | --- |
| [flutter_inappwebview](https://pub.dev/packages/flutter_inappwebview) | 6.2.0-beta.3 | WebView 和 JS 通信 | Apache-2.0 |
| [fast_gbk](https://pub.dev/packages/fast_gbk) | 1.0.0 | GBK 文本解码 | BSD-3-Clause |
| [SheetJS CE](https://github.com/SheetJS/sheetjs) · [分发站](https://cdn.sheetjs.com/) | 0.20.3 | Excel 解析 | Apache-2.0 |
| [PDF.js](https://github.com/mozilla/pdf.js) | 5.7.284 | PDF 渲染 | Apache-2.0，附带资源另有许可 |
| [pptx-preview](https://github.com/501351981/pptx-preview) | 1.0.7 | PowerPoint 预览 | 见下方上游特别说明 |
| [docxjs](https://github.com/VolodymyrBaydalka/docxjs) · [docx-preview](https://www.npmjs.com/package/docx-preview) | 0.4.1 | Word 预览 | Apache-2.0 |
| [@file-viewer/doc](https://www.npmjs.com/package/@file-viewer/doc) | 3.4.3 | Word 97–2003 | MIT |
| [@file-viewer/ppt](https://github.com/flyfish-dev/pptjs) | 1.0.2 | PowerPoint 97–2003 | Apache-2.0 |
| [officecrypto-tool](https://www.npmjs.com/package/officecrypto-tool) | 0.0.19 | Office 文件密码检测与读取 | MIT，含 xlsx-populate 来源声明 |
| [JSZip](https://github.com/Stuk/jszip) | 3.10.2 | Office 压缩包读取 | 选用 MIT |
| [markdown-it](https://github.com/markdown-it/markdown-it) | 15.2.1 | Markdown 排版 | MIT |

**pptx-preview 特别说明**　[npm 发行包](https://www.npmjs.com/package/pptx-preview/v/1.0.7) 的元数据标注 ISC。[上游授权说明](https://github.com/501351981/pptx-preview/blob/main/LICENSE) 明确允许免费自用和商用 npm 包，另对仓库源码的学习、发布及修改后开源作出限制。本项目通过 npm 引入发行包并打包，不复制其仓库源码。公开再分发时请保留上游声明，若对打包产物的再分发范围有疑问，请向上游确认。

[第三方声明](assets/THIRD_PARTY_NOTICES.txt) 随资产一起分发，包含前端依赖、JSZip 所选 MIT 条款、ECharts NOTICE、PDF 字体、CMap 和解码器等信息。宿主可用 `rootBundle.loadString('packages/fl_doc_viewer/assets/THIRD_PARTY_NOTICES.txt')` 在开源许可页面展示这些声明。构建工具与 Flutter 依赖另按各自许可使用。
