import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

enum AppLanguage {
  system(null),
  vi(Locale('vi')),
  en(Locale('en')),
  zh(Locale('zh')),
  ja(Locale('ja')),
  ko(Locale('ko'));

  static final supportedLocales = List<Locale>.unmodifiable(
    values.map((language) => language.locale).whereType<Locale>(),
  );

  const AppLanguage(this.locale);
  final Locale? locale;

  String label(BuildContext context) => switch (this) {
    system => context.tr('Theo ngôn ngữ thiết bị'),
    vi => 'Tiếng Việt',
    en => 'English',
    zh => '简体中文',
    ja => '日本語',
    ko => '한국어',
  };
}

Locale resolveLanguage(List<Locale>? preferred, Iterable<Locale> supported) {
  final code = preferred?.firstOrNull?.languageCode;
  return supported.firstWhere(
    (l) => l.languageCode == code,
    orElse: () => const Locale('vi'),
  );
}

class LanguageScope extends InheritedWidget {
  const LanguageScope({
    super.key,
    required super.child,
    required this.value,
    required this.onChanged,
  });

  final AppLanguage value;
  final ValueChanged<AppLanguage> onChanged;

  static LanguageScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LanguageScope>();

  @override
  bool updateShouldNotify(LanguageScope oldWidget) => oldWidget.value != value;
}

class _StringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _StringsDelegate();
  @override
  bool isSupported(Locale locale) => AppLanguage.supportedLocales.any(
    (l) => l.languageCode == locale.languageCode,
  );
  @override
  Future<AppStrings> load(Locale locale) => AppStrings.forLocale(locale);

  @override
  bool shouldReload(_StringsDelegate old) => false;
}

/// Chỉ diễn giải nội dung hệ thống ở lớp hiển thị. Giữ nguyên mã trả lời và dữ liệu lưu.
class AppStrings {
  static const LocalizationsDelegate<AppStrings> delegate = _StringsDelegate();
  AppStrings(this.messages);
  final Map<String, String> messages;
  static final _cache = <String, AppStrings>{};

  static Future<AppStrings> forLocale(Locale locale) async {
    final code = locale.languageCode;
    final cached = _cache[code];
    if (cached != null) return cached;
    if (code == 'vi' || !delegate.isSupported(locale)) {
      return _cache[code] = AppStrings(const {});
    }
    Future<Map<String, dynamic>> read(String lang) async {
      final bytes = await rootBundle.load('lib/l10n/app_$lang.arb');
      return jsonDecode(utf8.decode(Uint8List.sublistView(bytes)))
          as Map<String, dynamic>;
    }

    final catalogs = await Future.wait([read('vi'), read(code)]);
    return _cache[code] = AppStrings({
      for (final entry in catalogs.first.entries)
        if (!entry.key.startsWith('@') && catalogs.last[entry.key] is String)
          entry.value as String: catalogs.last[entry.key] as String,
    });
  }

  static final _slot = RegExp(r'\{arg(\d+)\}');
  static final _sentenceEnd = RegExp(r'(?<=[.!?]) ');
  static final _decimal = RegExp(r'^(\d+),(\d+)(%?)$');

  // Ghép các câu đã lưu ở bản tiếng Việt với mẫu có cùng tham số.
  late final _templates = [
    for (final entry in messages.entries)
      if (_slot.hasMatch(entry.key))
        (
          RegExp(
            '^${entry.key.split(_slot).map(RegExp.escape).join(r"(.+?)")}'
            r'$',
            dotAll: entry.key.contains('\n'),
          ),
          entry.value,
          entry.key.startsWith('Chào {') || entry.key.startsWith('Xóa '),
        ),
  ]..sort((a, b) => b.$1.pattern.length.compareTo(a.$1.pattern.length));

  String _argument(String value) {
    final number = _decimal.firstMatch(value);
    if (number != null) return '${number[1]}.${number[2]}${number[3]}';
    if (value.contains(', ')) {
      final items = value.split(', ');
      if (items.every(messages.containsKey)) {
        return items.map((s) => messages[s]).join(', ');
      }
    }
    return translate(value);
  }

  String? _match(String source) {
    final direct = messages[source];
    if (direct != null) return direct;
    for (final (re, pattern, preserve) in _templates) {
      final match = re.firstMatch(source);
      if (match == null) continue;
      return pattern.replaceAllMapped(_slot, (m) {
        final value = match.group(int.parse(m[1]!) + 1)!;
        return preserve ? value : _argument(value);
      });
    }
    return null;
  }

  String translate(String source) {
    if (messages.isEmpty || source.isEmpty) return source;
    final direct = messages[source];
    if (direct != null) return direct;
    if (source.startsWith('• ')) return '• ${translate(source.substring(2))}';
    if (source.contains('\n')) {
      return _match(source) ?? source.split('\n').map(translate).join('\n');
    }
    // Ưu tiên câu trọn vẹn trước khi tách đoạn giải thích thành từng ý.
    final parts = source.split(_sentenceEnd);
    if (parts.length == 1) return _match(source) ?? source;
    final translated = <String>[];
    for (var i = 0; i < parts.length;) {
      var count = 1;
      String? result;
      for (var j = i + 1; j <= parts.length; j++) {
        final candidate = parts.sublist(i, j).join(' ');
        result = _match(candidate);
        if (result != null) {
          count = j - i;
          break;
        }
      }
      translated.add(result ?? parts[i]);
      i += count;
    }
    return translated.join(' ');
  }
}

extension TranslatedCopy on BuildContext {
  String tr(String source) =>
      Localizations.of<AppStrings>(this, AppStrings)?.translate(source) ??
      source;
  String? trOptional(String? source) => source == null ? null : tr(source);
}

class LanguageWelcome extends StatefulWidget {
  const LanguageWelcome({super.key});
  @override
  State<LanguageWelcome> createState() => _LanguageWelcomeState();
}

class _LanguageWelcomeState extends State<LanguageWelcome> {
  AppLanguage choice = AppLanguage.system;

  @override
  Widget build(BuildContext context) {
    // Xem trước lựa chọn ngay cả khi chưa tải danh mục dịch.
    final (heading, device, next) = switch ((choice.locale ??
            Localizations.localeOf(context))
        .languageCode) {
      'en' => ('Please choose your language', 'Device language', 'Continue'),
      'zh' => ('请选择语言', '跟随设备语言', '继续'),
      'ja' => ('言語を選択してください', '端末の言語に合わせる', '続ける'),
      'ko' => ('언어를 선택해 주세요', '기기 언어 사용', '계속'),
      _ => ('Vui lòng chọn ngôn ngữ', 'Theo ngôn ngữ thiết bị', 'Tiếp tục'),
    };
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.language,
                    size: 52,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    heading,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 18),
                  for (final option in AppLanguage.values)
                    ListTile(
                      title: Text(
                        option == AppLanguage.system
                            ? device
                            : option.label(context),
                      ),
                      selected: option == choice,
                      leading: Icon(
                        option == choice
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                      ),
                      onTap: () => setState(() => choice = option),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    key: const ValueKey('language-continue'),
                    onPressed: () =>
                        LanguageScope.of(context)!.onChanged(choice),
                    child: Text(next),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LanguageSetting extends StatelessWidget {
  const LanguageSetting({super.key});
  @override
  Widget build(BuildContext context) {
    final scope = LanguageScope.of(context);
    if (scope == null) return const SizedBox.shrink();
    return ListTile(
      key: const ValueKey('language-setting'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.language),
      title: Text(context.tr('Ngôn ngữ')),
      subtitle: Text(scope.value.label(context)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final choice = await showDialog<AppLanguage>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: Text(ctx.tr('Ngôn ngữ')),
            children: [
              for (final option in AppLanguage.values)
                ListTile(
                  title: Text(option.label(ctx)),
                  selected: option == scope.value,
                  trailing: option == scope.value
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(ctx, option),
                ),
            ],
          ),
        );
        if (choice != null && context.mounted) scope.onChanged(choice);
      },
    );
  }
}
