import 'package:flutter/widgets.dart';

/// 文档密码输入和预览失败提示。默认跟随 Flutter 应用的当前语言。
@immutable
class DocViewerLabels {
  const DocViewerLabels({
    required this.passwordHint,
    required this.confirm,
    required this.wrongPassword,
    required this.previewFailed,
  });

  final String passwordHint;
  final String confirm;
  final String wrongPassword;
  final String previewFailed;

  /// 优先使用宿主应用的语言，无 Localizations 时读取设备语言。
  static DocViewerLabels of(BuildContext context) => forLocale(
    Localizations.maybeLocaleOf(context) ??
        WidgetsBinding.instance.platformDispatcher.locale,
  );

  /// 中文优先匹配文字体系，再按地区区分简繁。未覆盖的语言回退到英文。
  static DocViewerLabels forLocale(Locale locale) {
    final code = locale.languageCode;
    if (code == 'zh') {
      final traditional =
          locale.scriptCode == 'Hant' ||
          (locale.scriptCode == null &&
              const {'TW', 'HK', 'MO'}.contains(locale.countryCode));
      if (traditional) return _labels['zh-Hant']!;
    }
    return _labels[code] ?? _labels['en']!;
  }

  static const _labels = {
    'en': DocViewerLabels(
      passwordHint: 'Enter document password',
      confirm: 'Confirm',
      wrongPassword: 'Incorrect password. Try again.',
      previewFailed: 'Unable to preview this document.',
    ),
    'zh': DocViewerLabels(
      passwordHint: '请输入文档密码',
      confirm: '确认',
      wrongPassword: '密码错误，请重新输入',
      previewFailed: '无法预览此文档',
    ),
    'zh-Hant': DocViewerLabels(
      passwordHint: '請輸入文件密碼',
      confirm: '確認',
      wrongPassword: '密碼錯誤，請重新輸入',
      previewFailed: '無法預覽此文件',
    ),
    'ja': DocViewerLabels(
      passwordHint: '文書のパスワードを入力',
      confirm: '確認',
      wrongPassword: 'パスワードが違います。もう一度入力してください。',
      previewFailed: 'この文書をプレビューできません。',
    ),
    'ko': DocViewerLabels(
      passwordHint: '문서 비밀번호 입력',
      confirm: '확인',
      wrongPassword: '비밀번호가 틀렸습니다. 다시 입력하세요.',
      previewFailed: '이 문서를 미리 볼 수 없습니다.',
    ),
    'fr': DocViewerLabels(
      passwordHint: 'Mot de passe du document',
      confirm: 'Confirmer',
      wrongPassword: 'Mot de passe incorrect. Réessayez.',
      previewFailed: 'Aperçu du document indisponible.',
    ),
    'de': DocViewerLabels(
      passwordHint: 'Dokumentpasswort eingeben',
      confirm: 'Bestätigen',
      wrongPassword: 'Falsches Passwort. Bitte erneut versuchen.',
      previewFailed:
          'Dieses Dokument kann nicht in der Vorschau angezeigt werden.',
    ),
    'es': DocViewerLabels(
      passwordHint: 'Contraseña del documento',
      confirm: 'Confirmar',
      wrongPassword: 'Contraseña incorrecta. Inténtalo de nuevo.',
      previewFailed: 'No se puede obtener una vista previa del documento.',
    ),
    'pt': DocViewerLabels(
      passwordHint: 'Senha do documento',
      confirm: 'Confirmar',
      wrongPassword: 'Senha incorreta. Tente novamente.',
      previewFailed: 'Não foi possível visualizar este documento.',
    ),
    'ru': DocViewerLabels(
      passwordHint: 'Введите пароль документа',
      confirm: 'Подтвердить',
      wrongPassword: 'Неверный пароль. Попробуйте ещё раз.',
      previewFailed: 'Предпросмотр документа недоступен.',
    ),
  };
}
