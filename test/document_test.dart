import 'dart:io';

import 'package:fl_doc_viewer/fl_doc_viewer.dart';
import 'package:fl_doc_viewer/src/document.dart' show checkFile;
import 'package:fl_doc_viewer/src/password_prompt.dart' show PasswordPrompt;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Matcher errorCode(String code) =>
    throwsA(isA<DocEvent>().having((e) => e.data['code'], 'code', code));

void main() {
  test('识别展示名和扩展名，区分新旧 Office 格式', () {
    expect(DocType.detect('报告.PdF'), DocType.pdf);
    expect(DocType.detect('/tmp/a.b.docx'), DocType.docx);
    expect(DocType.detect('报告.RTF'), DocType.rtf);
    expect(DocType.detect('PPTX'), DocType.pptx);
    expect(DocType.detect('xls'), DocType.excel);
    expect(DocType.detect('.XLSX'), DocType.excel);
    expect(DocType.detect('README.MARKDOWN'), DocType.markdown);
    expect(DocType.detect('a.DOC'), DocType.doc);
    expect(DocType.detect('slides.ppt'), DocType.ppt);
    for (final name in ['a.docm', 'slides.pptm', 'cache', 'a.pdf.exe']) {
      expect(DocType.detect(name), isNull);
    }
  });

  test('仅接受绝对文件路径', () async {
    for (final path in [
      'https://example.org/f.pdf',
      'file:///a.docx',
      'content://x',
      '//example.org/f',
      'test.md',
      '',
    ]) {
      await expectLater(checkFile(path, 100), errorCode('invalidPath'));
    }
  });

  test('检查文件存在性、长度及上限', () async {
    final dir = await Directory.systemTemp.createTemp('fl-doc-test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/cache');
    await expectLater(checkFile(dir.path, 1), errorCode('unreadable'));
    await expectLater(checkFile(file.path, 1), errorCode('unreadable'));
    await file.create();
    await expectLater(checkFile(file.path, 1), errorCode('empty'));
    await file.writeAsString('abc');
    await expectLater(checkFile(file.path, 2), errorCode('tooLarge'));
    expect(await checkFile(file.path, 3), 3);
  });

  test('JS 事件保留扩展字段，忽略格式错误的消息', () {
    expect(DocEvent.fromMessage({'type': 2, 'data': {}}), isNull);
    expect(DocEvent.fromMessage({'type': 'ok', 'data': []}), isNull);
    final event = DocEvent.fromMessage({
      'type': 'custom',
      'data': {'page': 2},
    });
    expect(event?.type, 'custom');
    expect(event?.data['page'], 2);
  });

  test('内置文案匹配地区、文字体系和英语回退', () {
    final labels = DocViewerLabels.forLocale;
    expect(labels(const Locale('zh', 'CN')).confirm, '确认');
    expect(labels(const Locale('zh', 'TW')).previewFailed, '無法預覽此文件');
    expect(
      labels(
        const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ).passwordHint,
      '請輸入文件密碼',
    );
    expect(
      labels(
        const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hans',
          countryCode: 'HK',
        ),
      ).confirm,
      '确认',
    );
    expect(labels(const Locale('es', 'MX')).confirm, 'Confirmar');
    final english = labels(const Locale('en'));
    expect(labels(const Locale('xx')), same(english));
    for (final code in ['ja', 'ko', 'fr', 'de', 'es', 'pt', 'ru', 'zh']) {
      final translated = labels(Locale(code));
      expect(translated.passwordHint, isNot(english.passwordHint));
      expect(translated.wrongPassword, isNot(english.wrongPassword));
      expect(translated.previewFailed, isNot(english.previewFailed));
    }
  });

  testWidgets('默认错误提示跟随语言切换，宿主可覆盖', (tester) async {
    Future<void> show(Locale locale, {DocViewerLabels? labels}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Localizations.override(
              context: context,
              locale: locale,
              child: DocViewer(path: 'relative.pdf', labels: labels),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(const Locale('zh'));
    expect(find.text('无法预览此文档'), findsOneWidget);
    await show(const Locale('fr'));
    expect(find.text('Aperçu du document indisponible.'), findsOneWidget);
    await show(
      const Locale('fr'),
      labels: DocViewerLabels.forLocale(const Locale('ja')),
    );
    expect(find.text('この文書をプレビューできません。'), findsOneWidget);
  });

  testWidgets('应用可以本地化密码提示、确认和重试文案', (tester) async {
    String? submitted;
    const labels = DocViewerLabels(
      previewFailed: 'Cannot preview',
      passwordHint: 'Enter password',
      confirm: 'Unlock',
      wrongPassword: 'Try again',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PasswordPrompt(
            labels: labels,
            retry: true,
            onSubmit: (value) => submitted = value,
          ),
        ),
      ),
    );
    expect(find.text(labels.passwordHint), findsOneWidget);
    expect(find.text(labels.wrongPassword), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'test');
    await tester.tap(find.text(labels.confirm));
    expect(submitted, 'test');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('宿主未注册 material_ui 本地化资源时仍能提交密码', (tester) async {
    String? submitted;
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xff2255ac),
        supportedLocales: const [Locale('zh')],
        onGenerateRoute: (settings) => PageRouteBuilder<void>(
          settings: settings,
          pageBuilder: (context, _, _) => PasswordPrompt(
            labels: DocViewerLabels.of(context),
            retry: false,
            onSubmit: (value) => submitted = value,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('请输入文档密码'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'test');
    await tester.tap(find.text('确认'));
    expect(submitted, 'test');
  });

  testWidgets('远程 URL 在创建 WebView 前返回错误', (tester) async {
    final events = <DocEvent>[];
    await tester.pumpWidget(
      MaterialApp(
        home: DocViewer(
          path: 'https://example.org/a.pdf',
          onEvent: events.add,
          errorBuilder: (_, e) => Text(e.data['code']),
        ),
      ),
    );
    await tester.pump();
    expect(events.single.type, 'error');
    expect(find.text('invalidPath'), findsOneWidget);
  });
}
