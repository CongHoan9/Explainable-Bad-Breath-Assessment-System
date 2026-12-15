import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/history/assessment_history_repository.dart';
import 'package:mobileapp/data/local_account_repository.dart';
import 'package:mobileapp/data/questionnaire_repository.dart';
import 'package:mobileapp/ui/breath_care_app_navigation.dart';
import 'package:mobileapp/ui/components/guided_tour_overlay.dart';
import 'package:mobileapp/ui/theme/breath_care_theme.dart';

void main() {
  final bar = find.byKey(const ValueKey('floating-bottom-nav'));
  final home = find.byTooltip('Trang chủ').hitTestable();

  Future<void> launch(WidgetTester tester, {double scale = 1.2}) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: BreathCareTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: BreathCareAppNavigation(
          account: const LocalAccount(name: 'An', email: 'an@example.com'),
          onSignIn: (_) async => false,
          onSignOut: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> swipe(WidgetTester tester, double dy) async {
    await tester.dragFrom(const Offset(180, 310), Offset(0, dy));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Floating bar follows vertical drags and stays clear of system insets',
    (tester) async {
      await launch(tester, scale: 2);
      final initial = tester.getRect(bar);
      expect(initial.left, greaterThan(0));
      expect(initial.right, lessThan(360));
      expect(initial.bottom, lessThan(640 - 24));
      expect(home, findsOneWidget);
      final gesture = await tester.startGesture(const Offset(180, 370));
      await gesture.moveBy(const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(bar).dy, greaterThanOrEqualTo(640));
      expect(home, findsNothing);
      await gesture.moveBy(const Offset(0, 3));
      await tester.pumpAndSettle();
      expect(home, findsNothing);
      await gesture.moveBy(const Offset(0, 45));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.getRect(bar), initial);
      expect(home, findsOneWidget);
    },
  );

  testWidgets('The tour restores hidden tabs before measuring spotlights', (
    tester,
  ) async {
    await launch(tester);
    await swipe(tester, -155);
    expect(home, findsNothing);
    await tester.tap(find.byTooltip('Hướng dẫn sử dụng'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('guide-next')));
    await tester.pumpAndSettle();
    final guide = tester.widget<GuidedTourOverlay>(
      find.byType(GuidedTourOverlay),
    );
    expect(guide.targetRect, tester.getRect(find.byKey(guide.step.target)));
    expect(tester.getRect(bar).contains(guide.targetRect!.center), isTrue);
    expect(guide.targetRect!.bottom, lessThan(640));
  });

  testWidgets(
    'History and account keep the bar off screen until returning home',
    (tester) async {
      addTearDown(AssessmentHistoryRepository.clearAll);
      for (var i = 0; i < 6; i++) {
        AssessmentHistoryRepository.save(
          QuestionnaireRepository.createSampleResult(level: 2)
              .copyWith(id: 'nav-$i'),
        );
      }
      await launch(tester, scale: 1.5);
      for (final label in ['Lịch sử', 'Cá nhân']) {
        await tester.tap(find.byTooltip(label));
        await tester.pumpAndSettle();
        expect(bar, findsNothing);
        await swipe(tester, -135);
        expect(bar, findsNothing, reason: label);
        await swipe(tester, 80);
        expect(bar, findsNothing, reason: label);
        await tester.tap(find.byTooltip('Quay lại'));
        await tester.pumpAndSettle();
        expect(home, findsOneWidget);
      }
    },
  );

  testWidgets(
    'Consultation keeps its composer accessible without a bottom bar',
    (tester) async {
      await launch(tester);
      await tester.tap(find.byTooltip('Tư vấn'));
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      final input = find.byType(TextField);
      for (var i = 0; i < 6; i++) {
        await tester.enterText(input, 'Xin chào $i');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
      }
      await swipe(tester, 185);
      await swipe(tester, -105);
      expect(bar, findsNothing);
      expect(input.hitTestable(), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 180);
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      expect(tester.getBottomLeft(input).dy, lessThanOrEqualTo(640 - 180));
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(home, findsOneWidget);
    },
  );

  testWidgets(
    'Camera and its guide stay free of the bar until exiting to home',
    (tester) async {
      await launch(tester);
      await tester.tap(find.byTooltip('Chẩn đoán'));
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      await tester.tap(find.text('?'));
      await tester.pumpAndSettle();
      await swipe(tester, -170);
      expect(home, findsNothing);
      final flow = find.text('Từ ảnh chụp đến kết quả');
      await tester.ensureVisible(flow);
      await tester.pumpAndSettle();
      await tester.tap(flow);
      await tester.pumpAndSettle();
      expect(find.text('1. Chụp hoặc tải ảnh lên'), findsOneWidget);
      expect(find.text('2. Kiểm tra sáu vùng'), findsOneWidget);
      expect(find.text('3. Xác nhận đúng người'), findsOneWidget);
      expect(find.text('4. Xem kết quả'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('capture-camera-preview')),
        findsOneWidget,
      );
      expect(bar, findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(home, findsOneWidget);
    },
  );
}
