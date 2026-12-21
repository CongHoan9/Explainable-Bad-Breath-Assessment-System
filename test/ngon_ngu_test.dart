import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/kho_tai_khoan.dart';
import 'package:mobileapp/data/bang_hoi_va_trong_so.dart';
import 'package:mobileapp/l10n/ngon_ngu.dart';
import 'package:mobileapp/main.dart';
import 'package:mobileapp/ui/man_hinh_bang_hoi.dart';

class _Guest extends LocalAccountRepository {
  @override
  Future<LocalAccount?> restoreSession() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Unsupported languages use Vietnamese, regional English is supported',
    () {
      const supported = [Locale('vi'), Locale('en')];
      expect(
        resolveLanguage([const Locale('en', 'GB')], supported),
        supported.last,
      );
      expect(resolveLanguage([const Locale('fr')], supported), supported.first);
    },
  );

  test(
    'Both offline catalogs match, including all questionnaire options',
    () async {
      Future<Map<String, dynamic>> catalog(String lang) async =>
          jsonDecode(await rootBundle.loadString('lib/l10n/app_$lang.arb'))
              as Map<String, dynamic>;
      final vi = await catalog('vi');
      final en = await catalog('en');
      expect(vi.keys.toSet(), en.keys.toSet());
      final slots = RegExp(r'\{arg\d+\}');
      for (final key in vi.keys) {
        expect(
          slots.allMatches(en[key]).map((m) => m[0]),
          slots.allMatches(vi[key]).map((m) => m[0]),
          reason: key,
        );
      }
      final strings = await AppStrings.delegate.load(const Locale('en'));
      for (final q in [
        ...WeightedQuestionnaire.questions,
        ...WeightedQuestionnaire.followUpQuestions,
      ]) {
        for (final s in [
          q.cauhoi,
          q.selectionNoticeText,
          ...q.luachon.map((o) => o.noidung),
        ]) {
          expect(strings.translate(s), isNot(s), reason: s);
        }
      }
      expect(
        strings.translate('Đặt lưỡi vào giữa khung màu trắng.'),
        startsWith('Please '),
      );
      expect(
        strings.translate('Đã thấy rõ lưỡi. Giữ yên để tự chụp.'),
        contains('Please hold still'),
      );
      expect(strings.translate('Chào Nam'), 'Hello, Nam');
      expect(
        strings.translate(
          'Mức mùi bạn tự đánh giá hiện tại là nhẹ. Bạn ghi nhận nướu sưng hoặc chảy máu, răng sâu.',
        ),
        'You currently rate the odor as mild. You reported swollen or bleeding gums, tooth decay.',
      );
    },
  );

  for (final (code, label, heading, skip, explore, start, language) in [
    ('zh', '简体中文', '请选择语言', '跳过', '先体验', '开始评估', '语言'),
    ('ja', '日本語', '言語を選択してください', 'スキップ', 'まず試す', '評価を開始', '言語'),
    ('ko', '한국어', '언어를 선택해 주세요', '건너뛰기', '먼저 둘러보기', '평가 시작', '언어'),
  ]) {
    test('Catalog and regional locale: $code', () async {
      final locale = Locale(code, {'zh': 'CN', 'ja': 'JP', 'ko': 'KR'}[code]);
      expect(
        resolveLanguage([locale], AppLanguage.supportedLocales),
        Locale(code),
      );
      Future<Map<String, dynamic>> read(String id) async =>
          jsonDecode(await rootBundle.loadString('lib/l10n/app_$id.arb'))
              as Map<String, dynamic>;
      final vi = await read('vi');
      final target = await read(code);
      expect(target.keys.toSet(), vi.keys.toSet());
      expect(target['@@locale'], code);
      List<String> slots(String s) =>
          RegExp(r'\{arg\d+\}').allMatches(s).map((m) => m[0]!).toList()
            ..sort();
      for (final key in vi.keys) {
        expect(slots(target[key]), slots(vi[key]), reason: key);
        expect((target[key] as String).trim(), isNotEmpty, reason: key);
        expect(target[key], isNot(contains('<unk>')), reason: key);
      }
      final strings = await AppStrings.forLocale(locale);
      expect(strings.translate('Ngôn ngữ'), language);
      expect(strings.translate('Chào Nam'), contains('Nam'));
      for (final q in [
        ...WeightedQuestionnaire.questions,
        ...WeightedQuestionnaire.followUpQuestions,
      ]) {
        for (final value in [
          q.cauhoi,
          q.selectionNoticeText,
          ...q.luachon.map((o) => o.noidung),
        ]) {
          expect(strings.translate(value), isNot(value), reason: value);
        }
      }
    });
    testWidgets('First run and restart in $code', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      FlutterSecureStorage.setMockInitialValues({});
      tester.platformDispatcher.localesTestValue = const [Locale('vi')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      Future<void> open() async {
        await tester.pumpWidget(
          BreathCareApp(
            accountRepository: _Guest(),
            openWorkspace: (_) async {},
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await open();
      await tap(find.text(label));
      expect(find.text(heading), findsOneWidget);
      await tap(find.byKey(const ValueKey('language-continue')));
      await tap(find.text(skip));
      await tap(find.text(explore));
      await tester.pumpWidget(const SizedBox());
      await open();
      expect(find.text(start), findsOneWidget);
      expect(
        await const FlutterSecureStorage().read(key: 'breathcare.language'),
        code,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('System preference tracks language changes on the device', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'breathcare.onboarding_completed.v1': '1',
      'breathcare.language': 'system',
    });
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      BreathCareApp(accountRepository: _Guest(), openWorkspace: (_) async {}),
    );
    await tester.pumpAndSettle();
    expect(find.text('Start assessment'), findsOneWidget);
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    await tester.pumpAndSettle();
    expect(find.text('Bắt đầu đánh giá'), findsOneWidget);
  });

  testWidgets(
    'Language selection persists and changes in settings without leaving the screen',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.platformDispatcher.localesTestValue = const [Locale('vi')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      Future<void> open() async {
        await tester.pumpWidget(
          BreathCareApp(
            accountRepository: _Guest(),
            openWorkspace: (_) async {},
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await open();
      await tap(find.text('English'));
      await tap(find.byKey(const ValueKey('language-continue')));
      expect(find.text('Start with a tongue photo'), findsOneWidget);
      await tap(find.text('Skip'));
      await tap(find.text('Explore first'));
      await tester.pumpWidget(const SizedBox());
      await open();
      expect(find.text('Start assessment'), findsOneWidget);
      await tap(find.byTooltip('Open menu'));
      await tap(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Settings'),
        ),
      );
      await tap(find.text('App settings'));
      await tap(find.byKey(const ValueKey('language-setting')));
      await tap(find.text('Tiếng Việt'));
      expect(find.text('Cỡ chữ'), findsOneWidget);
      expect(
        await const FlutterSecureStorage().read(key: 'breathcare.language'),
        'vi',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Switching locale preserves the selected response and input', (
    tester,
  ) async {
    final quiz = BreathCareQuizScreen(
      questions: WeightedQuestionnaire.questions,
      onBack: () {},
      onCompleteQuiz: (_) {},
    );
    Future<void> show(String language) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(language),
          supportedLocales: AppLanguage.supportedLocales,
          localizationsDelegates: const [
            AppStrings.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(body: quiz),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show('vi');
    await tester.ensureVisible(find.text('Khác, ghi rõ'));
    await tester.tap(find.text('Khác, ghi rõ'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Ghi chú cá nhân');
    await show('en');
    expect(find.text('Other, please specify'), findsOneWidget);
    expect(find.text('Ghi chú cá nhân'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
