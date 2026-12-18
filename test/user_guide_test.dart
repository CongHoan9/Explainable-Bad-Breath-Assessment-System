import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/local_account_repository.dart';
import 'package:mobileapp/data/user_guide_preferences.dart';
import 'package:mobileapp/main.dart';
import 'package:mobileapp/ui/breath_care_app_navigation.dart';
import 'package:mobileapp/ui/breath_care_registration_screen.dart';
import 'package:mobileapp/ui/breath_care_welcome_screens.dart';
import 'package:mobileapp/ui/components/guided_tour_overlay.dart';
import 'package:mobileapp/ui/theme/breath_care_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    final platform = TestWidgetsFlutterBinding.instance.platformDispatcher;
    platform.localesTestValue = const [Locale('vi')];
    addTearDown(platform.clearLocalesTestValue);
  });
  setUpAll(() async {
    if (Platform.environment['SAVE_GUIDE_PREVIEWS'] == '1') {
      final font = File('C:/Windows/Fonts/arial.ttf');
      if (font.existsSync()) {
        final loader = FontLoader('Roboto')
          ..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
        await loader.load();
      }
      final icons = File(
        '../.build-tools/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      );
      if (icons.existsSync()) {
        final loader = FontLoader(
          'MaterialIcons',
        )..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
        await loader.load();
      }
    }
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'Guide completion and dismissal persist separately for each user',
    () async {
      const preferences = UserGuidePreferences();
      expect(await preferences.shouldOffer('guest'), isTrue);
      await preferences.markSeen('guest', completed: false);
      expect(await preferences.shouldOffer('guest'), isFalse);
      expect(await preferences.shouldOffer('account:a'), isTrue);
      await preferences.markSeen('account:a', completed: true);
      expect(await preferences.shouldOffer('account:a'), isFalse);
      expect(await preferences.shouldOffer('account:b'), isTrue);
    },
  );

  testWidgets(
    'Four swipes reach authentication and pending welcome survives restart',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previewKey = GlobalKey();
      Future<void> showApp() => tester.pumpWidget(
        RepaintBoundary(
          key: previewKey,
          child: BreathCareApp(
            accountRepository: _GuestRepository(),
            openWorkspace: (_) async {},
          ),
        ),
      );
      await showApp();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('language-continue')));
      await tester.pumpAndSettle();
      if (Platform.environment['SAVE_GUIDE_PREVIEWS'] == '1') {
        await _savePreview(tester, previewKey, 'introduction.png');
      }
      for (var i = 0; i < 4; i++) {
        await tester.drag(
          find.byKey(const ValueKey('onboarding-pages')),
          const Offset(-310, 0),
        );
        await tester.pumpAndSettle();
      }
      expect(find.byType(BreathCareAuthWelcomeScreen), findsOneWidget);
      if (Platform.environment['SAVE_GUIDE_PREVIEWS'] == '1') {
        await _savePreview(tester, previewKey, 'welcome-auth.png');
      }
      expect(
        await const FlutterSecureStorage().read(
          key: 'breathcare.onboarding_completed.v1',
        ),
        'auth',
      );
      await tester.pumpWidget(const SizedBox());
      await showApp();
      await tester.pumpAndSettle();
      expect(find.byType(BreathCareOnboardingScreen), findsNothing);
      expect(find.byType(BreathCareAuthWelcomeScreen), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('welcome-register')),
      );
      await tester.tap(find.byKey(const ValueKey('welcome-register')));
      await tester.pumpAndSettle();
      expect(find.byType(BreathCareRegistrationScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BreathCareAuthWelcomeScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Established users skip introductions after an update', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'breathcare.onboarding_completed.v1': '1',
    });
    await tester.pumpWidget(
      BreathCareApp(
        accountRepository: _GuestRepository(),
        openWorkspace: (_) async {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BreathCareAppNavigation), findsOneWidget);
    expect(find.byType(BreathCareOnboardingScreen), findsNothing);
    expect(find.byType(BreathCareAuthWelcomeScreen), findsNothing);
  });

  for (final size in [const Size(360, 800), const Size(320, 568)]) {
    testWidgets(
      'Spotlights follow their controls, block navigation and persist at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var signInRequests = 0;
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: BreathCareTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: BreathCareAppNavigation(
                account: null,
                onSignIn: (_) async {
                  signInRequests++;
                  return false;
                },
                onSignOut: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Hướng dẫn sử dụng'));
        await tester.pumpAndSettle();
        for (var i = 0; i < 5; i++) {
          final overlay = tester.widget<GuidedTourOverlay>(
            find.byType(GuidedTourOverlay),
          );
          expect(overlay.index, i);
          final actualTarget = tester.getRect(find.byKey(overlay.step.target));
          expect(overlay.targetRect, actualTarget);
          expect(overlay.targetRect!.overlaps(Offset.zero & size), isTrue);
          expect(find.text('Bước ${i + 1}/5'), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (Platform.environment['SAVE_GUIDE_PREVIEWS'] == '1' &&
              size.width == 360) {
            await _savePreview(tester, boundaryKey, 'guide-step-${i + 1}.png');
          }
          if (i == 0) {
            await tester.tapAt(tester.getCenter(find.byTooltip('Thông báo')));
            await tester.pumpAndSettle();
            expect(
              tester
                  .widget<GuidedTourOverlay>(find.byType(GuidedTourOverlay))
                  .index,
              0,
            );
            expect(signInRequests, 0);
            if (Platform.environment['SAVE_GUIDE_PREVIEWS'] == '1') {
              await _savePreview(
                tester,
                boundaryKey,
                'guide-${size.width.toInt()}.png',
              );
            }
            // The highlighted assessment button advances the tour, not the camera.
            await tester.tap(find.byKey(const ValueKey('guide-highlight')));
            await tester.pumpAndSettle();
            expect(signInRequests, 0);
            expect(
              tester
                  .widget<GuidedTourOverlay>(find.byType(GuidedTourOverlay))
                  .index,
              1,
            );
            await tester.tap(find.byTooltip('Bước trước'));
            await tester.pumpAndSettle();
            expect(
              tester
                  .widget<GuidedTourOverlay>(find.byType(GuidedTourOverlay))
                  .index,
              0,
            );
          }
          await tester.tap(find.byKey(const ValueKey('guide-next')));
          await tester.pumpAndSettle();
        }
        expect(find.byType(GuidedTourOverlay), findsNothing);
        expect(signInRequests, 0);
        expect(
          await const UserGuidePreferences().shouldOffer('guest'),
          isFalse,
        );
        expect(find.text('Bạn mới dùng BreathCare?'), findsNothing);
        // Replay is always available in the menu after completion.
        await tester.tap(find.byTooltip('Mở menu'));
        await tester.pumpAndSettle();
        final guideItem = find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Hướng dẫn sử dụng'),
        );
        await tester.scrollUntilVisible(
          guideItem,
          160,
          scrollable: find
              .descendant(
                of: find.byType(Drawer),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        await tester.tap(guideItem);
        await tester.pumpAndSettle();
        expect(find.byType(GuidedTourOverlay), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(GuidedTourOverlay), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Tutorial repositions on rotation and closes safely on account change',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Future<void> show(LocalAccount? account) => tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: BreathCareTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: BreathCareAppNavigation(
            account: account,
            onSignIn: (_) async => false,
            onSignOut: () async {},
          ),
        ),
      );
      await show(null);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Hướng dẫn sử dụng'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      final overlay = tester.widget<GuidedTourOverlay>(
        find.byType(GuidedTourOverlay),
      );
      expect(
        overlay.targetRect,
        tester.getRect(find.byKey(overlay.step.target)),
      );
      expect(tester.takeException(), isNull);
      await show(
        const LocalAccount(
          email: 'new@example.com',
          name: 'Người mới',
          storageId: 'new-account',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GuidedTourOverlay), findsNothing);
      expect(
        await const UserGuidePreferences().shouldOffer('account:new-account'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _savePreview(
  WidgetTester tester,
  GlobalKey key,
  String name,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final path = File('build/guide-previews/$name');
      await path.parent.create(recursive: true);
      await path.writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

class _GuestRepository extends LocalAccountRepository {
  @override
  Future<LocalAccount?> restoreSession() async => null;
}
