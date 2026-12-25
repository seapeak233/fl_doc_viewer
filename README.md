# fl_doc_viewer

在 Flutter 的 Android 和 iOS 应用中只读预览**已经保存到本地**的文档。宿主负责文件选择、权限、下载和缓存，组件只接收可读的绝对路径。渲染时无需联网、启动 HTTP 服务或配置 CDN。

<p>
  <img src="doc/images/home.png" width="30%" alt="示例应用的本地文档列表">
  <img src="doc/images/android-pdf.png" width="30%" alt="中文 PDF 翻页阅读">
  <img src="doc/images/android-link.png" width="30%" alt="Markdown 链接回传到 Flutter">
</p>

| 格式 | 扩展名 | 阅读方式 |
| --- | --- | --- |
| PDF | `.pdf` | 按页绘制，内置 CMap 和标准字体，支持双指缩放 |
| Word | `.docx` | 按页面宽度适配，纵向滚动 |
| Excel | `.xlsx`、`.xls` | 可见工作表切换、分页、冻结行列编号，显示已有单元格值 |
| PowerPoint | `.pptx` | 单张幻灯片预览和翻页 |
| Markdown | `.md`、`.markdown` | UTF-8 文本、表格、代码块和链接点击事件 |

不支持旧版 `.doc`、`.ppt`、密码输入、编辑或保存。Office 排版受系统字体和解析库限制，复杂图表、动画、嵌入媒体、旧版 XLS 编码和特殊 PDF 色彩空间可能与桌面应用有差异。Excel 不重算公式，DOCX 页数是渲染后的分节页数。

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

## 事件

`onEvent` 接收 `DocEvent(type, data)`。JS 通过 `flDocEvent` 通道传递对象，新增的字符串事件名和数据字段会保留。组件不会为链接自动跳转。宿主应将链接和错误详情当作不可信数据，避免原样写入日志或转交系统执行。

| type | data | 含义 |
| --- | --- | --- |
| `ready` | 空 | 本地引擎初始化完成，开始传文件 |
| `progress` | `loaded`、`total` | 已传输和总字节数，不代表解析进度 |
| `pageChanged` | `page`、`pageCount` | PDF、PPTX 或当前工作表页码，从 1 开始 |
| `sheetChanged` | `name`、`index`、`pageCount` | 工作表名称、可见工作表下标（从 0 开始）和分页数 |
| `rendered` | 按格式包含 `pageCount` 或 `sheets` | 首屏完成。首个翻页或工作表事件可能先到达 |
| `linkTap` | `href` | 点击 HTML 链接，仅通知宿主 |
| `error` | `code`，可选 `message` | 文件、引擎或渲染失败 |

错误码包括 `invalidPath`、`unreadable`、`empty`、`tooLarge`、`unsupported`、`assets`、`engine`、`transfer`、`timeout` 和 `render`。

## 离线加载和体积

Dart 校验路径后从 Flutter 资产读取 [HTML 外壳](frontend/src/shell.html)，只解压当前格式的脚本。通过 WebView 分块发送 Base64 数据并等待逐块确认，不把路径拼进脚本。文件切换时销毁原会话。PDF 所需字体、字符映射和图像解码资源按文件名从包内读取。

WebView 禁用文件和内容访问，拦截页面导航，Android 额外禁止网络加载。页面的 CSP 禁止外部脚本、外部图片、子框架、表单和网络连接。Markdown 关闭原始 HTML，外链图片只显示替代文字。宿主仍需校验文件来源和访问权限，文件大小上限无法限制压缩包解压后的大小。

[前端源码](frontend/src) 按格式用 esbuild 打包、压缩，再用 gzip 存放。只引入 PDF.js 渲染接口，不带完整工具栏、语言包、编辑器和脚本沙箱。PPTX 直接使用 npm 发行包，省去框架运行时。五份脚本合计约 1.13 MiB，含 PDF 资源、HTML 和第三方声明的资产总计约 3.43 MiB。以上为文件大小，实际安装包增量取决于宿主和平台。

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

浏览器测试覆盖五种引擎、链接拦截、翻页、工作表切换和错误事件。也可以通过 `npm test -- /path/to/example.pdf /path/to/example.docx` 指定额外验证文件。

## 许可证与来源

本项目自有代码采用 [Apache License 2.0](LICENSE)。离线预览思路参考 [AndroidDocViewer](https://github.com/seapeak233/AndroidDocViewer)，Flutter 组件、桥接和前端入口独立实现。第三方组件保留各自的版权与许可。

| 组件 | 版本 | 用途 | 许可 |
| --- | --- | --- | --- |
| [flutter_inappwebview](https://pub.dev/packages/flutter_inappwebview) | 6.2.0-beta.3 | WebView 和 JS 通信 | Apache-2.0 |
| [SheetJS CE](https://github.com/SheetJS/sheetjs) · [分发站](https://cdn.sheetjs.com/) | 0.20.3 | Excel 解析 | Apache-2.0 |
| [PDF.js](https://github.com/mozilla/pdf.js) | 5.7.284 | PDF 渲染 | Apache-2.0，附带资源另有许可 |
| [pptx-preview](https://github.com/501351981/pptx-preview) | 1.0.7 | PowerPoint 预览 | 见下方上游特别说明 |
| [docxjs](https://github.com/VolodymyrBaydalka/docxjs) · [docx-preview](https://www.npmjs.com/package/docx-preview) | 0.4.1 | Word 预览 | Apache-2.0 |
| [markdown-it](https://github.com/markdown-it/markdown-it) | 15.2.1 | Markdown 排版 | MIT |

**pptx-preview 特别说明**　[npm 发行包](https://www.npmjs.com/package/pptx-preview/v/1.0.7) 的元数据标注 ISC。[上游授权说明](https://github.com/501351981/pptx-preview/blob/main/LICENSE) 明确允许免费自用和商用 npm 包，另对仓库源码的学习、发布及修改后开源作出限制。本项目通过 npm 引入发行包并打包，不复制其仓库源码。公开再分发时请保留上游声明，若对打包产物的再分发范围有疑问，请向上游确认。

[第三方声明](assets/THIRD_PARTY_NOTICES.txt) 随资产一起分发，包含前端依赖、JSZip 所选 MIT 条款、ECharts NOTICE、PDF 字体、CMap 和解码器等信息。宿主可用 `rootBundle.loadString('packages/fl_doc_viewer/assets/THIRD_PARTY_NOTICES.txt')` 在开源许可页面展示这些声明。构建工具与 Flutter 依赖另按各自许可使用。
