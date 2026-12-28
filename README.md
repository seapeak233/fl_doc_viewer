# fl_doc_viewer

[![pub package](https://img.shields.io/pub/v/fl_doc_viewer.svg)](https://pub.dev/packages/fl_doc_viewer) · English · [简体中文](https://github.com/seapeak233/fl_doc_viewer/blob/main/README_zh.md)

**Preview local documents offline in Flutter on Android and iOS.** Use one `DocViewer` widget for PDF, Word, Excel, PowerPoint, RTF, Markdown and plain text. Bring your own WebView plugin and build native Flutter controls for pages, worksheets and text size.

<p align="center">
  <img src="https://raw.githubusercontent.com/seapeak233/fl_doc_viewer/main/doc/images/pdf.png" width="32%" alt="PDF page navigation">
  <img src="https://raw.githubusercontent.com/seapeak233/fl_doc_viewer/main/doc/images/excel.png" width="32%" alt="Excel worksheet picker">
  <img src="https://raw.githubusercontent.com/seapeak233/fl_doc_viewer/main/doc/images/markdown.png" width="32%" alt="Markdown images, tables and text size controls">
</p>

Try the [files shown above](https://github.com/seapeak233/fl_doc_viewer/tree/main/doc/samples) in the [example app](https://github.com/seapeak233/fl_doc_viewer/tree/main/example). Save a file to your device and tap **选择本地文档** (Choose local document). These screenshots use `webview_flutter` on the iOS simulator. The example app provides the Flutter toolbar and worksheet picker.

Your app handles file selection, permissions, downloads and caching. The package bundles the renderers, PDF character maps, symbol fonts and image decoders. Each preview runs in its own WebView without a CDN, local HTTP server or Node.js.

[Installation](#installation) · [Quick start](#quick-start) · [Formats](#formats-and-large-files) · [Controls](#controls) · [Troubleshooting](#troubleshooting)

## Installation

The core requires Flutter 3.44 or later and Dart 3.12 or later. **Choose one WebView adapter** for Android and iOS. The core has no WebView plugin dependency. The selected plugin can require a newer Flutter SDK.

To upgrade from `0.1.0`, change the constraint to `fl_doc_viewer: ^0.2.0`. The built-in password prompt now uses Flutter’s official [material_ui](https://pub.dev/packages/material_ui) package. Add it as a direct dependency if your app imports it as shown below.

Copy one file from the table into your app's `lib/adapters/` directory and add the corresponding dependencies. The example imports all three adapters so you can switch between them on its home page.

| Plugin | Adapter file | Dependencies used by the example |
| --- | --- | --- |
| Flutter's official plugin | [webview_flutter.dart](https://github.com/seapeak233/fl_doc_viewer/blob/main/example/lib/adapters/webview_flutter.dart) | `webview_flutter: ^4.14.1`, `webview_flutter_android: ^4.13.0`, `webview_flutter_wkwebview: ^3.26.0` |
| InAppWebView | [inappwebview.dart](https://github.com/seapeak233/fl_doc_viewer/blob/main/example/lib/adapters/inappwebview.dart) | `flutter_inappwebview: ^6.2.0-beta.3` |
| [webview_all](https://pub.dev/packages/webview_all) | [webview_all.dart](https://github.com/seapeak233/fl_doc_viewer/blob/main/example/lib/adapters/webview_all.dart) | `webview_all: ^1.5.6`, `webview_all_android: ^1.5.6`, `webview_all_wkwebview: ^1.5.6` |

The official and `webview_all` adapters each import three packages to configure both platforms. On Android they disable file and content URI access. On iOS they use `WKWebView` with automatic JavaScript popups, link previews and back/forward gestures disabled. The following example uses the official plugin.

```yaml
dependencies:
  fl_doc_viewer: ^0.2.0
  material_ui: ^1.1.0
  webview_flutter: ^4.14.1
  webview_flutter_android: ^4.13.0
  webview_flutter_wkwebview: ^3.26.0
```

## Choose an adapter

Register a default in `main.dart` before creating viewers or preloaders.

```dart
import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:material_ui/material_ui.dart';
import 'adapters/webview_flutter.dart';

void main() {
  DocViewer.configure(webViewAdapter: FlutterDocWebView.new);
  runApp(const MyApp());
}
```

For `webview_all`, import `adapters/webview_all.dart` and use `AllDocWebView.new`. For InAppWebView, import `adapters/inappwebview.dart` and use `InAppDocWebView.new`. That adapter uses the beta plugin's main-frame-only handler settings.

You can skip global configuration by passing `DocViewer(path: path, webViewAdapter: FlutterDocWebView.new)`. A viewer's explicit adapter takes priority over its preloader's adapter and then the app default. Without any of these the viewer reports `missingAdapter`. Use a constructor tear-off or a stable factory to avoid resetting the session on rebuild.

## Quick start

After registering the adapter, open a local file in a bounded area such as `Scaffold.body` or `Expanded`. For example, if a download is cached under a hash, pass its original name so the viewer can detect the format.

```dart
Widget cachedReport(String localPath) => Scaffold(
  body: SafeArea(
    child: DocViewer(path: localPath, fileName: 'report.pdf'),
  ),
);
```

To track page changes or handle failures, use `onEvent` and `errorBuilder`. Wait for `rendered` before sending commands. A completed transfer can still be followed by a password prompt or a rendering error.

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
          Center(child: Text("Preview failed (${event.data['code']})")),
    ),
  ),
);
```

- Pass a readable absolute file path. Copy `content://` or remote resources to a local file first. Keep the file unchanged during preview. Change the widget key to reload a file replaced at the same path.
- The explicit `type` takes priority, followed by the extensions of `fileName` and `path`. For extensionless caches, supply `fileName: 'report.pdf'` or `type: DocType.pdf`. `DocType.detect('XLSX')` returns `DocType.excel`. Unknown formats return `null`.
- Customize loading and error states with `loadingBuilder` and `errorBuilder`. The default `maxBytes` is 32 MiB. The default `timeout` is 60 seconds until the first render.

## Formats and large files

| Format | Extensions | How it works |
| --- | --- | --- |
| PDF | `pdf` | PDF.js renders nearby pages, recycles canvases and loads character maps, symbol fonts and image decoders on demand |
| Word | `doc`, `docx` | Fit to width with tables, images and DOCX math. Long documents render in sections and release offscreen content |
| Excel | `xls`, `xlsx` | Scroll through stored values and merged cells with pinned row and column headers. Rows load in batches and are recycled offscreen. Each sheet remembers its scroll position |
| PowerPoint | `ppt`, `pptx` | Scroll vertically through slides. Only nearby slides are mounted |
| Rich Text Format | `rtf` | Local rtf.js renderer for styled text, alignment, embedded images and HTTP(S) links. Common Windows code pages including GBK are decoded by the WebView. No remote imports or page navigation. Complex layouts and uncommon encodings may differ from the original. |
| Text | `txt`, `log`, `csv`, `json`, `yaml`, `dart`, `srt` and more | Monospace defaults for source and configuration files. Use `DocType.text` to force plain text |
| Markdown | `md`, `markdown`, `mdown`, `mkd`, `mkdn`, `mdx` | Tables, fenced code, links and inline bitmap images. Raw HTML and MDX execution are disabled. Remote images show their alt text |

**Text and Markdown** are scanned in a background isolate before the first render. The index stores offsets for blocks up to 16 KiB. The reader prefers blank lines, then line breaks, and splits long lines at character boundaries. The WebView requests the current block and its neighbors and replaces distant content with placeholders. Encoding detection supports UTF-8, BOM-marked UTF-16 LE/BE and a GBK fallback. Detection can be ambiguous. Markdown is parsed per block in a local worker when available. Code fences carry over. Long tables, lists, images or reference links can break across blocks.

**PDF, Office and RTF** files are transferred in acknowledged chunks from a background isolate. Parsers still need the complete file or document model. DOC and DOCX bodies with more than 256 top-level elements render in groups of 32. Page numbers refer to reading groups for these documents. Shorter Word files use page breaks and estimated pagination. Legacy DOC files, large tables, complex sections and image-heavy documents can still require substantial memory. `maxBytes` limits input bytes only. Layout, page numbers, charts and fonts can differ from desktop apps. Editing, formula recalculation and slide animations are outside the scope of this reader.

Some exporters save MHTML archives with a `.doc` extension. The Word reader extracts basic HTML and embedded bitmaps from `multipart/related` archives. It skips scripts and external resources. Standalone `.mht` and `.mhtml` extensions are not detected automatically.

## Gestures and text size

| Input | Formats | Behavior |
| --- | --- | --- |
| Pinch | Excel, text, Markdown, RTF | Change size in 3 CSS pixel steps, normally from 8 to 36. Excel resizes the grid and keeps row and column headers visible |
| Tap a cell | Excel | Highlight the cell and its headers. Tap again to clear |
| `controller.setFontSize` | Text, Markdown, RTF | Set 8–72 CSS pixels. Excel supports pinch only and reports `fontSize == null` |

Long-press text to select and copy it. Keep the native selection menu enabled in your adapter. If a long press creates no selection, the viewer tries to select the text or cell under your finger and show a copy button. PDFs use a selectable text layer. Scans, outlined glyphs and PDFs with missing text mappings may lack copyable text. The viewer does not run OCR.

## Controls

The [example preview](example/lib/preview_page.dart) places a horizontally scrollable Flutter toolbar below the WebView. It shows font controls, navigation and a sheet picker according to the current format. The example uses 3 px steps from 8 to 36 px and resets to the initial size. The following `State` snippet uses 1 px steps across the full controller range.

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

Bind one controller per viewer. Listen to `isReady` and the properties below. Each command returns a `Future<bool>` indicating acceptance. Use listeners or events to observe the result. Commands may return `false` before the viewer is ready or outside the supported range.

| State | Commands |
| --- | --- |
| `page`, `pageCount` | `goToPage(3)`, `previousPage()`, `nextPage()`. Pages start at 1, or 0 when unavailable. Text and Markdown use block numbers |
| `sheets`, `sheetIndex` | `selectSheet(0)` opens the first visible sheet. The index is -1 without a sheet. The example shows the name of a single sheet or a picker for multiple sheets. Spreadsheets report 0 for both `page` and `pageCount` and do not emit `pageChanged` |
| `fontSize` | `setFontSize(20)` calls `window.flDoc.setFontSize(20)`. Accepts 8–72 CSS pixels for text, Markdown and RTF. Other formats report a null size |

Use `textStyle` to set the initial font size, WebView font family, line height and color. For example, use `textStyle: const TextStyle(fontSize: 18, height: 1.6)`.

Match the app theme with `readerColors`. Markdown headings scale with body text. Inline and fenced code have separate styles, and wide tables scroll horizontally. The reader applies colors and `textStyle` at load time. Change the key to reload on a theme change.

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

## Optional WebView warm-up

All three sample adapters support warm-up. A preloader captures the current default when created. To select a specific adapter, use `DocViewerPreloader(webViewAdapter: FlutterDocWebView.new)`. A different adapter never consumes this preloaded view.

By default a viewer starts on demand. Call `warmUp()` after the first frame of your file list to prepare one empty local HTML shell. The next viewer consumes it. If warm-up is incomplete or fails, the viewer starts normally. Call `warmUp()` again after leaving the preview to prepare another shell. This reserves WebView memory early. It never reuses documents or passwords. See the [example home page](example/lib/main.dart) for the lifecycle.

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

## Bring your own WebView

Extend [DocWebView](lib/src/web_view.dart) and pass its constructor as `webViewAdapter`. The core handles document bytes, password prompts, PDF assets and asynchronous replies.

1. Create an isolated view per instance. Load only the supplied `html`, preserve its CSP, enable JavaScript, block navigation and disable file access. Restrict the bridge to the main frame where supported.
2. In `build(DocWebViewBridge bridge)`, forward strings from a channel named `FlDocChannel` to `bridge.onMessage`. Once the shell and channel are ready, call `bridge.ready(evaluate)`. The evaluator must return native booleans and numbers. For a different channel API, pass a trusted JavaScript function expression as `postMessage` to `ready`.
3. Call `bridge.fail()` on main-frame errors. Release resources in `dispose()`. Override `warmUp()` only if the same empty view can be attached later. The default returns `false`.

## Events and passwords

`onEvent` receives a `DocEvent(type, data)`. The viewer disables file access and intercepts navigation. The content security policy blocks external scripts, remote images and network connections. Validate link origins and schemes before opening them in your app.

| Event | Payload and meaning |
| --- | --- |
| `ready`, `progress` | Reading starts, followed by `loaded` and `total` bytes. Text reports progress once after indexing |
| `rendered` | First view ready. May include `pageCount`, `sheets`, `encoding` and `fontSize`. Initial page or sheet events may arrive earlier |
| `pageChanged`, `sheetChanged` | `page` / `pageCount` or `name` / `index` / `pageCount` |
| `fontSizeChanged`, `linkTap` | New `fontSize` or tapped `href` |
| `passwordRequired` | Built-in prompt with `retry` flag. The timeout pauses during input. Passwords are excluded from events |
| `fallback` | DOCX or a PDF page switched to text. Includes `mode` and optional `page`. Images, equations and layout may be lost |
| `error` | `code` and optional `message` |

The password field, confirmation button, retry message and preview error follow the Flutter app locale without an extra delegate. Built-in translations cover Simplified and Traditional Chinese, English, Japanese, Korean, French, German, Spanish, Portuguese and Russian. Other locales fall back to English. Set `labels: DocViewerLabels.forLocale(const Locale("ja"))` to choose a language, or pass custom `DocViewerLabels`. An `errorBuilder` overrides the default error message.

The protected PDF, DOCX, XLSX and PPTX [samples](example/samples) use `demo123`. Open `protected.pdf` and enter an incorrect password first to test `passwordRequired` with `retry: true`. Legacy Office password support depends on the parser.

## Troubleshooting

Check `event.data['code']` on an `error` event.

| Symptom or code | What to check |
| --- | --- |
| `missingAdapter` | Register a default before building the viewer, or pass `webViewAdapter` directly |
| `invalidPath`, `unreadable`, `empty` | Finish writing the file, then supply its absolute filesystem path. Copy URI content or Flutter assets to a local file first |
| `unsupported` | Pass the original `fileName` or set `type` for a cache entry without a recognized extension |
| `tooLarge`, `timeout` | Check the file size against `DocViewer.defaultMaxBytes` and measure time to first render on the target device before raising limits |
| `assets`, `engine`, `transfer` | Rebuild the app after dependency changes. For custom adapters, check that the bridge returns native booleans and byte counts |
| `render` | Check that the file matches its extension. Try a bundled sample of the same format with the same adapter |
| Old content after overwriting a file | Use a key that changes with the revision, such as `ValueKey((path, revision))` |

## Development and tests

Clone the repository to run the example. It requires Dart 3.13.3 or later. Start each command block in the repository root. Frontend changes require Node.js 24, access to npm and the SheetJS distribution server, and a rebuild of the bundled assets.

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

On a Mac, run `open -a Simulator` to start an iOS 15 or newer simulator, then replace `<device-id>` with its ID from `flutter devices`. The home page defaults to `webview_flutter`. Use the dropdown to switch plugins. The integration suite runs all three adapters. Append `--plain-name webview_flutter` to the test command to run only the official plugin.

```sh
cd frontend
npm ci
npm run build
CHROME_EXECUTABLE="/path/to/chrome-or-edge" npm test
```

## License and credits

Project code is licensed under [Apache-2.0](LICENSE). The offline viewer was inspired by [AndroidDocViewer](https://github.com/seapeak233/AndroidDocViewer). The bundled [third-party notices](assets/THIRD_PARTY_NOTICES.txt) cover PDF.js, SheetJS, docx-preview, rtf.js, markdown-it and other components and resources. Read them with `rootBundle.loadString('packages/fl_doc_viewer/assets/THIRD_PARTY_NOTICES.txt')`.

This package uses the [pptx-preview npm distribution](https://www.npmjs.com/package/pptx-preview/v/1.0.7). Its npm metadata lists ISC. The [upstream license](https://github.com/501351981/pptx-preview/blob/main/LICENSE) distinguishes npm package use from source redistribution. Retain upstream notices and confirm redistribution terms with the author if needed.
