## 未发布

- PDF 离线资源从约 2.70 MiB 降至 1.14 MiB。移除 12 份未用字体，按组压缩全部 CMap，保留符号字体和扫描件解码器。更新时请同步替换 Dart 代码和资源。
- 修复 DOCX 正文和列表的自动行距过小导致文字重叠的问题。分页前将不足一倍的自动行距调整为 1.5 倍，保留固定磅值。

## 0.3.0

- PDF、Word 和 PowerPoint 改为宽度自适应的连续滚动卡片。PDF 和幻灯片按可见范围绘制，长篇 Word 正文支持估算分页。
- **接入变更** 移除内置翻页和工作表控件。宿主通过 `DocViewerController` 实现翻页、观察页码或选择工作表，示例提供底部弹窗和工具栏。
- 新增 `DocType.text` 和 `textStyle`，用 Flutter 原生列表预览 TXT、源码、日志、配置、CSV 和字幕等文件。支持 UTF-8、带 BOM 的 UTF-16 和 GBK。
- 文件读取和编码移到后台 isolate。PDF、Excel、DOC、Markdown 和 Office 密码模块优先使用本地 Worker。

## 0.2.0

- 新增 DOC 和 PPT 二进制文档本地预览。
- 增加居中密码输入、错误重试及 `passwordRequired` 事件。
- 增加 DOCX 与 PDF 文本回退、`fallback` 事件、数学公式和加密示例。

## 0.1.0

- 支持 Android 和 iOS 本地 PDF、DOCX、PPTX、XLS、XLSX、Markdown 只读预览。
- 提供加载、传输进度、渲染、翻页、工作表切换、链接点击和错误事件。
- 内置按格式打包的前端产物、PDF 字体和字符映射、第三方声明及示例应用。
