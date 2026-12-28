## 0.2.0

- Migrate the viewer, password prompt and example to Flutter's official `material_ui` package to resolve deprecated Material imports.
- Require Flutter 3.44 or later and Dart 3.12 or later. The public viewer API is unchanged.

## 0.1.0

Initial release for Android and iOS.

- Preview local PDF, DOC, DOCX, XLS, XLSX, PPT, PPTX, RTF, plain text and Markdown files offline.
- Inject a WebView per viewer or set an app-wide default. The core has no WebView plugin dependency. The example includes adapters for `webview_flutter`, `webview_all` and `flutter_inappwebview` on Android and iOS.
- Control pages, visible worksheets and text size with `DocViewerController`. The example includes a horizontally scrollable Flutter toolbar.
- Pinch to resize Excel cells or adjust the reading size in text, Markdown and RTF. Long-press to select and copy text, including selectable PDF text.
- Keep spreadsheet headers visible, highlight a cell and its headers, and restore scroll position when switching sheets. Render merged cells across row batches.
- Read basic HTML content and embedded bitmaps from MHTML archives saved as `.doc`.
- Optionally warm up an empty WebView with `DocViewerPreloader`.
- Customize text, Markdown and RTF using `DocReaderColors` and `textStyle`. Scroll wide tables independently and scale headings with the body text.
- Expose the default 32 MiB file limit as `DocViewer.defaultMaxBytes`.
- Render RTF with offline rtf.js, embedded images, common Windows encodings and scalable font sizes.
- Index text and Markdown in a background isolate and load nearby blocks on demand. Support UTF-8, BOM-marked UTF-16 and GBK.
- Render PDF pages, slides and long Word sections near the viewport. Scroll continuously through worksheets and load PDF fonts and character maps locally.
- Report progress, errors, link taps and layout fallbacks. Localize password prompts, retries and preview errors automatically with ten built-in translations and optional `DocViewerLabels` overrides.
