import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/kho_tai_khoan.dart';
import 'package:mobileapp/ui/dieu_huong_ung_dung.dart';
import 'package:mobileapp/ui/trang_chu.dart';
import 'package:mobileapp/ui/components/lop_huong_dan.dart';
import 'package:mobileapp/ui/theme/giao_dien_chung.dart';

void main() {
  final bar = find.byKey(const ValueKey('fixed-bottom-nav'));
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

  testWidgets('Home bar stays docked above system controls during scrolling', (
    tester,
  ) async {
    await launch(tester, scale: 2);
    final initial = tester.getRect(bar);
    expect(initial.left, 0);
    expect(initial.right, 360);
    expect(initial.bottom, 640);
    expect(tester.getBottomLeft(home).dy, lessThanOrEqualTo(640 - 24));
    expect(
      tester.getBottomLeft(find.byType(BreathCareHomeScreen)).dy,
      lessThanOrEqualTo(initial.top),
    );
    for (final distance in [-180.0, 95.0]) {
      await swipe(tester, distance);
      expect(tester.getRect(bar), initial);
      expect(home, findsOneWidget);
    }
  });

  testWidgets('The tour highlights fixed tabs after scrolling', (tester) async {
    await launch(tester);
    await swipe(tester, -155);
    expect(home, findsOneWidget);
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

  testWidgets('Account keeps its selected tab fixed and history has no bar', (
    tester,
  ) async {
    await launch(tester, scale: 1.5);
    final initial = tester.getRect(bar);
    String selected() => tester
        .widget<BreathCareBottomNav>(find.byType(BreathCareBottomNav))
        .selectedTab;
    expect(selected(), 'home');
    await tester.tap(find.byTooltip('Cá nhân'));
    await tester.pumpAndSettle();
    expect(selected(), 'account');
    expect(tester.getRect(bar), initial);
    for (final distance in [-180.0, 80.0]) {
      await swipe(tester, distance);
      expect(tester.getRect(bar), initial);
      expect(home, findsOneWidget);
    }
    await tester.tap(home);
    await tester.pumpAndSettle();
    expect(selected(), 'home');
    await tester.tap(find.byTooltip('Lịch sử'));
    await tester.pumpAndSettle();
    expect(bar, findsNothing);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(selected(), 'home');
  });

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
