import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/local_account_repository.dart';
import 'package:mobileapp/data/weighted_questionnaire.dart';
import 'package:mobileapp/l10n/language.dart';
import 'package:mobileapp/main.dart';
import 'package:mobileapp/ui/breath_care_quiz_screen.dart';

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
          supportedLocales: const [Locale('vi'), Locale('en')],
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
