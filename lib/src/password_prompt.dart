import 'package:material_ui/material_ui.dart';

import 'labels.dart';

/// 仅在当前文档的解析器请求密码时显示，退出后丢弃输入。
class PasswordPrompt extends StatefulWidget {
  const PasswordPrompt({
    super.key,
    required this.retry,
    required this.labels,
    required this.onSubmit,
  });

  final bool retry;
  final DocViewerLabels labels;
  final ValueChanged<String> onSubmit;

  @override
  State<PasswordPrompt> createState() => _PasswordPromptState();
}

class _PasswordPromptState extends State<PasswordPrompt> {
  final _input = TextEditingController();
  bool _submitted = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _submit() {
    final password = _input.text;
    if (_submitted || password.isEmpty) return;
    _submitted = true;
    _input.clear();
    FocusScope.of(context).unfocus();
    widget.onSubmit(password);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final prompt = Material(
      color: colors.surface,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _input,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  enableIMEPersonalizedLearning: false,
                  autofillHints: null,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    hintText: widget.labels.passwordHint,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                  ),
                  child: Text(widget.labels.confirm),
                ),
                if (widget.retry) ...[
                  const SizedBox(height: 10),
                  Text(
                    widget.labels.wrongPassword,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    // 旧版 MaterialApp 和 WidgetsApp 不提供 material_ui 的本地化资源。
    final material = Localizations.of<MaterialLocalizations>(
      context,
      MaterialLocalizations,
    );
    if (material != null) return prompt;
    final locale = Localizations.localeOf(context);
    return Localizations.override(
      context: context,
      locale: GlobalMaterialLocalizations.delegate.isSupported(locale)
          ? locale
          : const Locale('en'),
      delegates: GlobalMaterialLocalizations.delegates,
      child: prompt,
    );
  }
}
