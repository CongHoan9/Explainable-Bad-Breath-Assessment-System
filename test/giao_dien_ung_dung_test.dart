import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileapp/data/dang_nhap_google.dart';
import 'package:mobileapp/data/dia_chi_viet_nam.dart';
import 'package:mobileapp/data/history/kho_lich_su.dart';
import 'package:mobileapp/data/kho_tai_khoan.dart';
import 'package:mobileapp/data/kho_cau_hoi.dart';
import 'package:mobileapp/engine/vision/chay_mo_hinh_onnx.dart';
import 'package:mobileapp/engine/vision/danh_gia_anh_sau_chup_onnx.dart';
import 'package:mobileapp/engine/vision/hien_thi_mat_na_luoi.dart';
import 'package:mobileapp/engine/vision/xem_truoc_anh_luoi.dart';
import 'package:mobileapp/engine/vision/kieu_du_lieu_thi_giac.dart';
import 'package:mobileapp/main.dart';
import 'package:mobileapp/model/du_lieu_bang_hoi.dart';
import 'package:mobileapp/ui/dieu_huong_ung_dung.dart';
import 'package:mobileapp/ui/components/lop_phu_phan_tich_luoi.dart';
import 'package:mobileapp/ui/man_hinh_chup_anh.dart';
import 'package:mobileapp/ui/lich_cham_soc.dart';
import 'package:mobileapp/ui/man_hinh_tu_van.dart';
import 'package:mobileapp/ui/man_hinh_bang_hoi.dart';
import 'package:mobileapp/ui/man_hinh_ket_qua.dart';
import 'package:mobileapp/ui/man_hinh_dang_ky.dart';
import 'package:mobileapp/ui/man_hinh_dang_nhap.dart';
import 'package:mobileapp/ui/man_hinh_chao.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    final ref =
        jsonDecode(File('assets/dia_chi_viet_nam.json').readAsStringSync())
            as Map<String, dynamic>;
    final legacyBytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode([
          for (final p in (ref['districts'] as Map<String, dynamic>).entries)
            {
              'FullName': p.key,
              'District': [
                for (final d in (p.value as Map<String, dynamic>).entries)
                  {
                    'FullName': d.key,
                    'Ward': [
                      for (final w in (d.value as List)) {'FullName': w},
                    ],
                  },
              ],
            },
        ]),
      ),
    );
    final currentBytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode([
          for (final p in (ref['current'] as Map<String, dynamic>).entries)
            {
              'FullName': p.key,
              'Wards': [
                for (final w in (p.value as List)) {'FullName': w},
              ],
            },
        ]),
      ),
    );
    VietnamAddresses.configure(
      cacheDirectory: () => throw UnsupportedError('memory only'),
      fetcher: (uri) async =>
          uri.toString() == VietnamAddresses.defaultLegacyPackUrl
          ? legacyBytes
          : currentBytes,
    );
    addTearDown(VietnamAddresses.resetForTesting);
    final platform = TestWidgetsFlutterBinding.instance.platformDispatcher;
    platform.localesTestValue = const [Locale('vi')];
    addTearDown(platform.clearLocalesTestValue);
  });
  setUp(() {
    AssessmentHistoryRepository.clearAll();
  });

  test(
    'Password accounts share a device and restore only the active session',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const repository = LocalAccountRepository();
      const password = 'Verification only 2026';
      const otherPassword = 'A separate password';
      const profile = AccountProfileSeed(
        birthDate: '1994-05-12',
        gender: 'female',
        occupation: 'Giáo viên',
        address: 'Phường Ba Đình, Thành phố Hà Nội',
      );
      expect(await repository.restoreSession(), isNull);
      final account = await repository.register(
        familyName: 'Nguyễn',
        givenName: 'An',
        profile: profile,
        contact: 'USER@example.com',
        password: password,
        passwordConfirmation: password,
      );
      expect((await repository.restoreSession())?.email, account.email);
      final other = await repository.register(
        familyName: 'Người',
        givenName: 'Khác',
        profile: profile,
        contact: '090 123 4567',
        password: otherPassword,
        passwordConfirmation: otherPassword,
      );
      expect(other.storageId, isNot(account.storageId));
      expect(other.primaryContact, '+84901234567');
      expect(other.email, isEmpty);
      expect(other.pendingProfile?.birthDate, '1994-05-12');
      expect(other.pendingProfile?.gender, 'female');
      expect(other.pendingProfile?.address, profile.address);
      expect((await repository.restoreSession())?.storageId, other.storageId);
      await repository.completeProfileSetup(other);
      expect((await repository.restoreSession())?.pendingProfile, isNull);
      await expectLater(
        repository.register(
          familyName: 'Trùng',
          givenName: 'Số',
          profile: profile,
          contact: '+84901234567',
          password: password,
          passwordConfirmation: password,
        ),
        throwsA(isA<LocalAccountException>()),
      );
      final stored = await const FlutterSecureStorage().readAll();
      expect(stored.values.single, isNot(contains(password)));
      await repository.signOut();
      expect(await repository.restoreSession(), isNull);
      expect(
        (await repository.signIn(
          contact: account.email,
          password: password,
        )).name,
        'Nguyễn An',
      );
      await repository.signOut();
      expect(
        (await repository.signIn(
          contact: '0901234567',
          password: otherPassword,
        )).storageId,
        other.storageId,
      );
    },
  );

  test(
    'Google identity stays separate from an unverified legacy email',
    () async {
      const storage = FlutterSecureStorage();
      FlutterSecureStorage.setMockInitialValues({
        'breathcare.local_accounts.v1': jsonEncode({
          'accounts': {
            'user@example.com': {'name': 'Tài khoản cũ'},
          },
          'session': 'user@example.com',
        }),
      });
      final google = _TestGoogleAccountProvider();
      final repository = LocalAccountRepository(storage, google);
      final session = await repository.readSession();
      expect(session.expired, isTrue);
      expect(session.account, isNull);
      expect(await repository.restoreSession(), isNull);
      final migrated = jsonDecode(
        (await storage.read(key: 'breathcare.local_accounts.v1'))!,
      );
      final old = migrated['accounts']['password:user@example.com'];
      expect(old['usesLegacyData'], isTrue);
      expect(old['storageId'], isNotEmpty);
      final first = (await repository.signInWithGoogle())!;
      expect(first.email, old['email']);
      expect(first.storageId, isNot(old['storageId']));
      expect(first.usesLegacyData, isFalse);
      await repository.signOut();
      expect(await repository.restoreSession(), isNull);
      google.identity = const GoogleAccountIdentity(
        subject: 'google-subject',
        email: 'changed@example.com',
        name: 'Tên Google',
      );
      final returning = (await repository.signInWithGoogle())!;
      expect(returning.storageId, first.storageId);
      expect(returning.email, 'changed@example.com');
      google.identity = null;
      expect(await repository.signInWithGoogle(), isNull);
      expect((await repository.restoreSession())?.storageId, first.storageId);
    },
  );

  testWidgets('Google sign-in button forwards the authenticated identity', (
    tester,
  ) async {
    LocalAccount? signedIn;
    await tester.pumpWidget(
      MaterialApp(
        home: BreathCareSignInScreen(
          repository: _TestAccountRepository(),
          onAuthenticated: (account) async => signedIn = account,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.text('Đăng nhập bằng Google');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(signedIn?.email, 'google@example.com');
  });

  testWidgets(
    'Registration validates four steps and accepts a phone without an email',
    (tester) async {
      final repository = _TestAccountRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        BreathCareRegistrationScreen(repository: repository),
                  ),
                ),
                child: const Text('Mở đăng ký'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở đăng ký'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      Future<void> submit(String label) async {
        final action = find.text(label);
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        await tester.tap(action);
        await tester.pumpAndSettle();
      }

      expect(find.text('Bước 1/4'), findsOneWidget);
      await tester.enterText(fields.at(0), 'Nguyễn');
      await tester.enterText(fields.at(1), 'An');
      await submit('Tiếp tục');
      expect(find.text('Bước 2/4'), findsOneWidget);
      await submit('Tiếp tục');
      expect(find.text('Bước 2/4'), findsOneWidget);
      expect(find.text('Tuổi'), findsNothing);
      expect(find.text('Vui lòng chọn giới tính.'), findsOneWidget);
      await tester.enterText(fields.at(0), '12051994');
      await submit('Nữ');
      await tester.enterText(fields.at(1), 'Giáo viên');
      await submit('Tỉnh / Thành phố');
      await submit('Thành phố Hà Nội');
      await submit('Quận / Huyện');
      await submit('Quận Ba Đình');
      await submit('Xã / Phường');
      await submit('Phường Phúc Xá');
      await submit('Tiếp tục');
      expect(find.text('Bước 3/4'), findsOneWidget);
      expect(fields, findsOneWidget);
      await tester.enterText(fields, '0901234567');
      await submit('Tiếp tục');
      expect(find.text('Bước 4/4'), findsOneWidget);
      await tester.enterText(fields.at(0), 'Test password');
      await tester.enterText(fields.at(1), 'Wrong password');
      await submit('Đăng ký');
      expect(find.text('Mật khẩu xác nhận chưa trùng khớp.'), findsOneWidget);
      expect(repository.registered, isNull);
      await tester.enterText(fields.at(1), 'Test password');
      await submit('Đăng ký');
      expect(repository.registered?.name, 'Nguyễn An');
      expect(repository.registered?.phone, '+84901234567');
      expect(repository.registered?.email, isEmpty);
      expect(repository.registered?.pendingProfile?.occupation, 'Giáo viên');
      expect(repository.registered?.pendingProfile?.birthDate, '1994-05-12');
      expect(repository.registered?.pendingProfile?.gender, 'female');
      expect(
        repository.registered?.pendingProfile?.address,
        'Phường Phúc Xá, Quận Ba Đình, Thành phố Hà Nội',
      );
    },
  );

  testWidgets('Guest and signed-in menus route to the requested screens', (
    WidgetTester tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'breathcare.onboarding_completed.v1': '1',
    });
    const notificationChannel = MethodChannel(
      'com.example.mobileapp/care_notifications',
    );
    Map<Object?, Object?>? notificationPreferences;
    var requestedNotificationPermission = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      notificationChannel,
      (call) async {
        if (call.method == 'state') {
          return {
            'enabled': true,
            'items': [],
            'preferences': notificationPreferences,
          };
        }
        if (call.method == 'setPreferences') {
          notificationPreferences = Map.of(call.arguments as Map);
          return true;
        }
        if (call.method == 'requestPermission') {
          requestedNotificationPermission = true;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        notificationChannel,
        null,
      ),
    );
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      BreathCareApp(
        accountRepository: _TestAccountRepository(),
        openWorkspace: (_) async {},
      ),
    );
    await tester.pumpAndSettle();

    final menu = find.byTooltip('Mở menu');
    final bell = find.byTooltip('Thông báo');
    final drawer = find.byType(Drawer);
    Finder item(String label) =>
        find.descendant(of: drawer, matching: find.text(label));
    Future<void> revealItem(String label) async {
      if (item(label).evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          item(label),
          120,
          scrollable: find.descendant(
            of: drawer,
            matching: find.byType(Scrollable),
          ),
        );
      } else {
        await tester.ensureVisible(item(label));
      }
      await tester.pumpAndSettle();
    }

    Future<void> openMenu() async {
      while (menu.evaluate().isEmpty) {
        expect(bell, findsNothing);
        final back = find.byTooltip('Quay lại');
        if (back.evaluate().isNotEmpty) {
          await tester.tap(back);
        } else {
          await tester.binding.handlePopRoute();
        }
        await tester.pumpAndSettle();
      }
      await tester.tap(menu);
      await tester.pumpAndSettle();
    }

    Future<void> choose(String label) async {
      await openMenu();
      await revealItem(label);
      await tester.tap(item(label));
      await tester.pumpAndSettle();
    }

    expect(find.text('Bắt đầu đánh giá'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Việc chăm sóc hôm nay'), findsNothing);
    expect(tester.getCenter(menu).dx, lessThan(tester.getCenter(bell).dx));
    await openMenu();
    expect(item('Đăng nhập'), findsOneWidget);
    expect(item('Đăng xuất'), findsNothing);
    expect(
      tester.getTopLeft(item('Đăng nhập')).dy,
      lessThan(tester.getTopLeft(item('Trang chủ')).dy),
    );
    await tester.tap(item('Đăng nhập'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Chưa có tài khoản? Đăng ký'));
    await tester.tap(find.text('Chưa có tài khoản? Đăng ký'));
    await tester.pumpAndSettle();
    expect(find.text('Tạo tài khoản'), findsOneWidget);
    expect(find.text('Họ và tên'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Bắt đầu đánh giá'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);

    await choose('Lịch sử chẩn đoán');
    expect(find.text('Chưa có lần đánh giá nào'), findsNothing);
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'user@example.com',
    );
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'Verification only',
    );
    await tester.ensureVisible(find.text('Đăng nhập'));
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có lần đánh giá nào'), findsOneWidget);

    await openMenu();
    expect(item('Nguyễn An'), findsOneWidget);
    expect(item('user@example.com'), findsOneWidget);
    expect(item('Đổi tài khoản'), findsNothing);
    for (final label in [
      'Trang chủ',
      'Chẩn đoán',
      'Chăm sóc hàng ngày',
      'Lịch sử chẩn đoán',
      'Cài đặt',
      'Đăng xuất',
    ]) {
      await revealItem(label);
      expect(item(label), findsOneWidget);
    }
    final historyTile = find.ancestor(
      of: item('Lịch sử chẩn đoán'),
      matching: find.byType(ListTile),
    );
    expect(tester.widget<ListTile>(historyTile).selected, isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(drawer, findsNothing);
    expect(find.text('Bắt đầu đánh giá'), findsOneWidget);

    await tester.tap(bell);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Quay lại'), findsOneWidget);
    for (final label in [
      'Tất cả',
      'Kết quả chẩn đoán',
      'Quản lý nhắc nhở',
      'Thông báo',
      'Tư vấn hỗ trợ',
      'Khác',
    ]) {
      expect(find.widgetWithText(Tab, label), findsOneWidget);
    }
    final supportTab = find.widgetWithText(Tab, 'Tư vấn hỗ trợ');
    await tester.ensureVisible(supportTab);
    await tester.pumpAndSettle();
    await tester.tap(supportTab);
    await tester.pumpAndSettle();
    expect(find.text('Hướng dẫn đi khám'), findsOneWidget);
    final remindersTab = find.widgetWithText(Tab, 'Quản lý nhắc nhở');
    await tester.ensureVisible(remindersTab);
    await tester.pumpAndSettle();
    await tester.tap(remindersTab);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lịch nhắc chăm sóc'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lịch nhắc chăm sóc'));
    await tester.pumpAndSettle();
    expect(find.text('Lịch nhắc chăm sóc'), findsWidgets);
    expect(find.text('Dữ liệu và quyền riêng tư'), findsNothing);

    await choose('Cài đặt');
    expect(find.text('Cài đặt thông tin cá nhân'), findsOneWidget);
    expect(find.text('Cài đặt thông báo'), findsOneWidget);
    expect(find.text('Về chúng tôi'), findsOneWidget);
    await tester.tap(find.text('Cài đặt thông tin cá nhân'));
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn An'), findsOneWidget);
    expect(find.text('Ngày tháng năm sinh'), findsOneWidget);
    expect(find.text('Email liên hệ'), findsOneWidget);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cài đặt ứng dụng'));
    await tester.pumpAndSettle();
    expect(find.text('Cỡ chữ'), findsOneWidget);
    expect(find.text('Dữ liệu và quyền riêng tư'), findsOneWidget);
    expect(find.text('Thời gian chải răng'), findsNothing);

    await tester.ensureVisible(find.text('Lưu bản sao'));
    await tester.tap(find.text('Lưu bản sao'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa lưu được bản sao'), findsOneWidget);
    expect(find.text('Đã lưu bản sao'), findsNothing);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cài đặt thông báo'));
    await tester.pumpAndSettle();
    expect(find.text('Quyền thông báo Android'), findsOneWidget);
    await tester.tap(find.text('Quyền thông báo Android'));
    await tester.pumpAndSettle();
    expect(requestedNotificationPermission, isTrue);
    await tester.tap(find.text('Rung khi có thông báo'));
    await tester.pumpAndSettle();
    expect(notificationPreferences?['vibrate'], isTrue);
    final remindersSwitch = find.widgetWithText(
      SwitchListTile,
      'Quản lý nhắc nhở',
    );
    final notificationSettingsList = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      remindersSwitch,
      160,
      scrollable: notificationSettingsList,
    );
    await tester.pumpAndSettle();
    await tester.tap(remindersSwitch);
    await tester.pumpAndSettle();
    expect(
      notificationPreferences?['categories'],
      isNot(contains('reminders')),
    );
    final masterSwitch = find.widgetWithText(
      SwitchListTile,
      'Hiển thị thông báo',
    );
    await tester.scrollUntilVisible(
      masterSwitch,
      -160,
      scrollable: notificationSettingsList,
    );
    await tester.pumpAndSettle();
    await tester.tap(masterSwitch);
    await tester.pumpAndSettle();
    expect(notificationPreferences?['showNotifications'], isFalse);
    final vibrationSwitch = find.widgetWithText(
      SwitchListTile,
      'Rung khi có thông báo',
    );
    expect(tester.widget<SwitchListTile>(vibrationSwitch).onChanged, isNull);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Về chúng tôi'));
    await tester.pumpAndSettle();
    expect(find.text('BreathCare AI'), findsOneWidget);

    // Giả lập thiết bị không có camera để kiểm tra thao tác thử lại.
    const cameras = MethodChannel('plugins.flutter.io/camera');
    final cameraCalls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(cameras, (
      call,
    ) async {
      cameraCalls.add(call.method);
      return [];
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        cameras,
        null,
      ),
    );
    await choose('Chẩn đoán');
    expect(find.text('Chụp ảnh lưỡi'), findsOneWidget);
    expect(find.byIcon(Icons.camera_alt), findsNothing);
    expect(find.text('Tải ảnh lên'), findsOneWidget);
    expect(
      find.text('Tự chụp chưa khả dụng. Hãy thử lại hoặc tải ảnh lên.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Thử lại'));
    await tester.pumpAndSettle();
    expect(cameraCalls, ['availableCameras', 'availableCameras']);
    expect(
      find.byKey(const ValueKey('capture-camera-preview')),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.camera_alt), findsNothing);
    await tester.tap(find.text('?'));
    await tester.pumpAndSettle();
    expect(find.text('Hướng dẫn chụp ảnh'), findsOneWidget);
    expect(find.text('3 mẹo chụp ảnh rõ'), findsOneWidget);
    expect(find.byTooltip('Lịch sử'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Lịch sử'));
    await tester.pumpAndSettle();
    await choose('Chẩn đoán');
    expect(find.text('Chụp ảnh lưỡi'), findsOneWidget);
    expect(find.text('Hướng dẫn chụp ảnh'), findsNothing);

    expect(find.byTooltip('Cá nhân'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cá nhân'));
    await tester.pumpAndSettle();
    expect(find.text('Cá nhân'), findsNWidgets(2));
    expect(find.text('Đánh giá tổng quát'), findsOneWidget);
    expect(find.text('Lần chẩn đoán gần đây nhất'), findsOneWidget);
    expect(find.text('Thống kê'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Thông tin thân nhân'), 180);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thông tin thân nhân'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm thân nhân'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Mối quan hệ'), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Lịch tư vấn và chăm sóc'), 180);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lịch tư vấn và chăm sóc'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Đánh dấu lịch'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đánh dấu lịch'));
    await tester.pumpAndSettle();
    expect(find.text('Tên lịch hẹn'), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    await tester.pumpAndSettle();
    await choose('Đăng xuất');
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.text('Bắt đầu đánh giá'), findsOneWidget);

    await choose('Đăng xuất');
    await tester.tap(find.widgetWithText(FilledButton, 'Đăng xuất'));
    await tester.pumpAndSettle();
    expect(find.text('Bắt đầu đánh giá'), findsOneWidget);
    expect(find.text('Việc chăm sóc hôm nay'), findsNothing);
    await openMenu();
    expect(item('Đăng nhập'), findsOneWidget);
    expect(item('Nguyễn An'), findsNothing);
    expect(item('Đăng xuất'), findsNothing);
  });

  testWidgets('Consultation opens from home and bottom navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var signInRequests = 0;
    Future<void> showApp(LocalAccount? account) => tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: BreathCareAppNavigation(
          account: account,
          onSignIn: (_) async {
            signInRequests++;
            return false;
          },
          onSignOut: () async {},
        ),
      ),
    );

    await showApp(null);
    await tester.pumpAndSettle();
    final heroAction = find.text('Mở tư vấn');
    await tester.ensureVisible(heroAction);
    await tester.tap(heroAction);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Mở menu'), findsNothing);
    expect(find.byTooltip('Thông báo'), findsNothing);
    expect(find.text('Tư vấn'), findsOneWidget);
    final resultTopic = find.widgetWithText(ActionChip, 'Kết quả gần nhất');
    final visitTopic = find.widgetWithText(ActionChip, 'Hướng dẫn đi khám');
    final calendarTopic = find.widgetWithText(ActionChip, 'Lịch tư vấn');
    Future<void> tapVisible(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tapVisible(resultTopic);
    await tapVisible(find.widgetWithText(TextButton, 'Đăng nhập'));
    await tester.pumpAndSettle();
    expect(signInRequests, 1);
    await tapVisible(visitTopic);
    await tapVisible(find.widgetWithText(TextButton, 'Mở hướng dẫn'));
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Đã hiểu'));
    await tester.pumpAndSettle();

    const account = LocalAccount(name: 'Nguyễn An', email: 'test@example.com');
    await showApp(account);
    await tester.pumpAndSettle();
    expect(
      find.text('Đăng nhập để xem tư vấn theo kết quả đã lưu.'),
      findsNothing,
    );
    await tapVisible(resultTopic);
    expect(find.text('Chưa có kết quả đánh giá.'), findsOneWidget);
    await tapVisible(calendarTopic);
    await tapVisible(find.widgetWithText(TextButton, 'Mở lịch'));
    expect(find.byType(BreathCareCareCalendar), findsOneWidget);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, 'Mở lịch'), findsOneWidget);

    AssessmentHistoryRepository.save(
      QuestionnaireRepository.createSampleResult(level: 2)
          .copyWith(id: 'consultation-result', severityTitle: 'Kết quả đã lưu'),
    );
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tư vấn'));
    await tester.pumpAndSettle();
    await tapVisible(resultTopic);
    expect(find.textContaining('Kết quả đã lưu').hitTestable(), findsWidgets);
    await tapVisible(
      find.widgetWithText(TextButton, 'Xem tư vấn').hitTestable(),
    );
    expect(find.byType(BreathCareConsultationPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Consultation handles typed topics and copies a doctor draft', (
    tester,
  ) async {
    String? clipboardText;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboardText = call.arguments['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BreathCareAppNavigation(
          account: null,
          onSignIn: (_) async => false,
          onSignOut: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tư vấn'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Soạn tin cho bác sĩ'), findsOneWidget);

    Future<void> send(String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
    }

    await send('Xin chào');
    expect(find.text('Xin chào'), findsOneWidget);
    expect(find.textContaining('Mình hỗ trợ theo các chủ đề'), findsOneWidget);
    await send('Nhắn bác sĩ');
    await tester.tap(find.text('Soạn nội dung'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    final copy = find.widgetWithText(FilledButton, 'Sao chép');
    expect(tester.widget<FilledButton>(copy).onPressed, isNull);
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextField)),
      'Tôi muốn trao đổi về kết quả đánh giá gần nhất.',
    );
    await tester.pumpAndSettle();
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(clipboardText, 'Tôi muốn trao đổi về kết quả đánh giá gần nhất.');
    expect(dialog, findsNothing);
  });

  testWidgets('Doctor contact shares the viewed assessment with consultation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    AssessmentHistoryRepository.save(
      FullAssessmentResult(
        id: 'older-assessment-for-chat',
        severityTitle: 'Kết quả cũ đang xem',
        usesWeightedQuestionnaire: true,
        imageRiskScore: 28,
        oralRiskScore: 28,
        extraOralRiskScore: 3,
        aiExplanation: 'Ảnh cho thấy rêu ở phần sau lưỡi.',
        personalizedRecommendation: 'Trao đổi với nha sĩ về kết quả này.',
      ),
      timestamp: 100,
    );
    AssessmentHistoryRepository.save(
      FullAssessmentResult(
        id: 'newest-assessment-for-chat',
        severityTitle: 'Kết quả mới nhất của tài khoản',
      ),
      timestamp: 200,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BreathCareAppNavigation(
          account: const LocalAccount(
            name: 'Nguyễn An',
            email: 'test@example.com',
          ),
          onSignIn: (_) async => false,
          onSignOut: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('Lịch sử'));
    await tap(find.text('Kết quả cũ đang xem'));
    expect(find.text('Chưa có ảnh phân tích'), findsOneWidget);
    expect(find.text('Phân tích kết quả'), findsOneWidget);
    await tap(find.text('Liên hệ bác sĩ'));
    expect(find.byType(BreathCareConsultationScreen), findsOneWidget);
    expect(find.byType(BreathCareConsultationPage), findsNothing);
    expect(find.textContaining('Kết quả cũ đang xem'), findsOneWidget);
    expect(find.textContaining(RegExp(r'/ (100|65|45|35|20)\b')), findsNothing);
    expect(find.textContaining('Kết quả mới nhất của tài khoản'), findsNothing);
    expect(
      find.textContaining('Ảnh cho thấy rêu ở phần sau lưỡi.'),
      findsOneWidget,
    );

    await tap(find.text('Soạn tin kèm kết quả'));
    final dialog = find.byType(AlertDialog);
    final note = tester.widget<TextField>(
      find.descendant(of: dialog, matching: find.byType(TextField)),
    );
    expect(note.controller?.text, contains('Kết quả cũ đang xem'));
    expect(
      note.controller?.text,
      isNot(contains(RegExp(r'/ (100|65|45|35|20)\b'))),
    );
    expect(note.controller?.text, isNot(contains('test@example.com')));
    await tap(find.text('Đóng'));
    await tap(find.byTooltip('Quay lại'));
    expect(find.byType(BreathCareResultScreen), findsOneWidget);
    expect(find.text('Phân tích kết quả'), findsOneWidget);

    await tap(find.text('Liên hệ bác sĩ'));
    expect(find.textContaining('Kết quả cũ đang xem'), findsOneWidget);
    await tap(find.byTooltip('Quay lại'));
    await tap(find.byTooltip('Quay lại'));
    expect(find.byTooltip('Tư vấn'), findsNothing);
    await tap(find.byTooltip('Quay lại'));
    await tap(find.byTooltip('Tư vấn'));
    expect(find.textContaining('Kết quả cũ đang xem'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('First launch shows splash, onboarding and redesigned sign-in', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ready = Completer<void>();
    await tester.pumpWidget(
      BreathCareApp(
        accountRepository: _TestAccountRepository(),
        openWorkspace: (_) => ready.future,
      ),
    );
    await tester.pump();
    expect(find.byType(BreathCareSplashScreen), findsOneWidget);
    expect(find.byType(BreathCareOnboardingScreen), findsNothing);
    ready.complete();
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng chọn ngôn ngữ'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('language-continue')));
    await tester.pumpAndSettle();
    expect(find.text('Bắt đầu bằng ảnh lưỡi'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Hiểu kết quả đánh giá'), findsOneWidget);
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(find.text('Theo dõi chăm sóc'), findsOneWidget);
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(find.text('Luôn có hướng dẫn bên bạn'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.byType(BreathCareAuthWelcomeScreen), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('welcome-sign-in')));
    await tester.tap(find.byKey(const ValueKey('welcome-sign-in')));
    await tester.pumpAndSettle();
    expect(find.text('Chào mừng trở lại'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(BreathCareAuthWelcomeScreen), findsOneWidget);
    await tester.ensureVisible(find.text('Khám phá trước'));
    await tester.tap(find.text('Khám phá trước'));
    await tester.pumpAndSettle();
    expect(find.text('Bắt đầu đánh giá'), findsOneWidget);
    expect(find.byType(BreathCareOnboardingScreen), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      BreathCareApp(
        accountRepository: _TestAccountRepository(),
        openWorkspace: (_) async {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bắt đầu đánh giá'), findsOneWidget);
    expect(find.byType(BreathCareOnboardingScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Skipping onboarding opens authentication before exploring', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(
      BreathCareApp(
        accountRepository: _TestAccountRepository(),
        openWorkspace: (_) async {},
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('language-continue')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ qua'));
    await tester.pumpAndSettle();
    expect(find.byType(BreathCareAuthWelcomeScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('welcome-register')), findsOneWidget);
    expect(find.byKey(const ValueKey('welcome-sign-in')), findsOneWidget);
    await tester.ensureVisible(find.text('Khám phá trước'));
    await tester.tap(find.text('Khám phá trước'));
    await tester.pumpAndSettle();
    expect(find.text('Bắt đầu đánh giá'), findsOneWidget);
    expect(
      await const FlutterSecureStorage().read(
        key: 'breathcare.onboarding_completed.v1',
      ),
      '1',
    );
  });

  testWidgets('Text defaults to 1.2× and slider choices survive restarts', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'breathcare.onboarding_completed.v1': '1',
    });
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final homeAction = find.text('Bắt đầu đánh giá');
    double scaledSize() =>
        MediaQuery.textScalerOf(tester.element(homeAction)).scale(14);

    await tester.pumpWidget(
      BreathCareApp(
        accountRepository: _TestAccountRepository(),
        openWorkspace: (_) async {},
      ),
    );
    await tester.pumpAndSettle();
    expect(scaledSize(), closeTo(16.8, .001));
    await tester.tap(find.byTooltip('Mở menu'));
    await tester.pumpAndSettle();
    final settingsItem = find.descendant(
      of: find.byType(Drawer),
      matching: find.text('Cài đặt'),
    );
    await tester.ensureVisible(settingsItem);
    await tester.pumpAndSettle();
    await tester.tap(settingsItem);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cài đặt ứng dụng'));
    await tester.pumpAndSettle();
    final slider = find.byKey(const ValueKey('text-size-slider'));
    expect(tester.widget<Slider>(slider).value, 1.2);
    await tester.ensureVisible(slider);
    await tester.drag(slider, const Offset(1000, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(slider).value, 2);
    await tester.drag(slider, const Offset(-1000, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(slider).value, 1);
    await tester.tapAt(tester.getCenter(slider));
    await tester.pumpAndSettle();
    expect(
      MediaQuery.textScalerOf(tester.element(find.text('Cỡ chữ'))).scale(14),
      21,
    );
    await tester.dragFrom(
      tester.getCenter(slider),
      Offset((tester.getSize(slider).width - 48) * .2, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(slider).value, 1.7);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      BreathCareApp(
        accountRepository: _TestAccountRepository(),
        openWorkspace: (_) async {},
      ),
    );
    await tester.pumpAndSettle();
    expect(scaledSize(), closeTo(23.8, .001));
    // Preset names stored by earlier versions remain valid on upgrade.
    for (final (saved, multiplier) in [
      ('standard', 1.0),
      ('large', 1.5),
      ('extraLarge', 2.0),
      ('NaN', 1.2),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      FlutterSecureStorage.setMockInitialValues({
        'breathcare.onboarding_completed.v1': '1',
        'breathcare.text_size': saved,
      });
      await tester.pumpWidget(
        BreathCareApp(
          accountRepository: _TestAccountRepository(),
          openWorkspace: (_) async {},
        ),
      );
      await tester.pumpAndSettle();
      expect(scaledSize(), closeTo(14 * multiplier, .001));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Usable photos show confirmation and can be retaken or continued',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previews = <ui.Image>[];
      final originals = <ui.Image>[];
      var accepted = false;
      var calls = 0;

      await tester.pumpWidget(
        MaterialApp(
          builder: _withLargeText,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => accepted
                  ? const Text('Đã chuyển sang bảng hỏi')
                  : BreathCareCameraScreen(
                      onBackToHome: () {},
                      pickPhoto: () async =>
                          XFile.fromData(Uint8List.fromList([12, 34])),
                      recognizePhoto: (_) async {
                        calls++;
                        if (calls == 1) {
                          return (
                            capture: null,
                            message: 'Không xác định được lưỡi',
                          );
                        }
                        final recorder = ui.PictureRecorder();
                        ui.Canvas(recorder).drawColor(
                          const ui.Color(0xFFA45665),
                          ui.BlendMode.src,
                        );
                        final picture = recorder.endRecording();
                        final preview = picture.toImageSync(75, 100);
                        final original = picture.toImageSync(75, 100);
                        picture.dispose();
                        previews.add(preview);
                        originals.add(original);
                        return (
                          message: null,
                          capture: RecognizedTongueCapture(
                            snapshot: CapturedTongueAnalysis(
                              uiImage: original,
                              image: RgbImage(
                                width: 75,
                                height: 100,
                                pixels: Int32List(7500),
                              ),
                              analysis: TongueAnalysis(
                                masks: TongueMasks(
                                  width: 75,
                                  height: 100,
                                  labels: Uint8List(7500)
                                    ..fillRange(0, 7500, 1),
                                ),
                                status: AnalysisStatus.needsLandmarks,
                                message: '',
                              ),
                            ),
                            contour: const ContourExtraction(
                              normalizedPoints: [],
                              svgPath: '',
                              viewBoxWidth: 75,
                              viewBoxHeight: 100,
                            ),
                            landmarks: const TongueLandmarks(
                              base: PixelPoint(37, 10),
                              tip: PixelPoint(37, 90),
                              confirmed: false,
                            ),
                            preview: TonguePhotoPreview(
                              image: preview,
                              contourPoints: const [],
                              base: const NormalizedPoint(0.5, 0.2),
                              tip: const NormalizedPoint(0.5, 0.8),
                            ),
                          ),
                        );
                      },
                      onProceedToQuiz: (capture) {
                        expect(capture.snapshot.analysis.partition, isNull);
                        expect(capture.capturedImage, same(originals.last));
                        capture.dispose();
                        update(() => accepted = true);
                      },
                    ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tải ảnh lên'));
      await tester.pumpAndSettle();
      expect(find.text('Không xác định được lưỡi'), findsOneWidget);
      expect(find.text('Chụp ảnh lưỡi'), findsOneWidget);
      expect(find.text('Đã chuyển sang bảng hỏi'), findsNothing);

      expect(find.text('Xác nhận ảnh'), findsNothing);

      Future<void> selectUsablePhoto() async {
        await tester.tap(find.text('Tải ảnh lên'));
        await tester.pumpAndSettle();
        expect(find.text('Xác nhận ảnh'), findsOneWidget);
        expect(find.text('Đã nhận diện vùng lưỡi'), findsOneWidget);
        expect(
          tester.widget<RawImage>(find.byType(RawImage)).image,
          same(previews.last),
        );
        final viewportWidth =
            tester.view.physicalSize.width / tester.view.devicePixelRatio;
        expect(
          tester.getSize(find.byType(RawImage)).width,
          greaterThan(viewportWidth * .94),
        );
        expect(previews.last.width / previews.last.height, 3 / 4);
        expect(find.text('Đã chuyển sang bảng hỏi'), findsNothing);
      }

      await selectUsablePhoto();
      tester.view.physicalSize = const Size(960, 1704);
      await tester.pumpAndSettle();
      for (final key in [
        'turn--90',
        'turn-90',
        'turn-180',
        'turn--1',
        'turn-1',
        'turn-0',
        'axis-2',
        'axis-3',
        'confirm-tongue-direction',
      ]) {
        expect(find.byKey(ValueKey(key)).hitTestable(), findsOneWidget);
      }
      expect(tester.getBottomLeft(find.text('Tiếp tục')).dy, lessThan(568));
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(1170, 2532);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(InteractiveViewer));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(InteractiveViewer));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Đóng ảnh'), findsOneWidget);
      expect(find.byTooltip('Cài đặt hiển thị ảnh lưỡi'), findsOneWidget);
      expect(find.byTooltip('Tùy chọn ảnh'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Xác nhận ảnh'), findsOneWidget);
      expect(previews.last.debugDisposed, isFalse);
      await tester.tap(find.text('Chụp lại'));
      await tester.pumpAndSettle();
      expect(previews.last.debugDisposed, isTrue);
      expect(originals.last.debugDisposed, isTrue);
      expect(find.text('Chụp ảnh lưỡi'), findsOneWidget);

      await selectUsablePhoto();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(previews.last.debugDisposed, isTrue);
      expect(originals.last.debugDisposed, isTrue);
      expect(find.text('Chụp ảnh lưỡi'), findsOneWidget);

      await selectUsablePhoto();
      final editLine = find.byKey(const ValueKey('axis-3'));
      await tester.ensureVisible(editLine);
      await tester.tap(editLine);
      await tester.pumpAndSettle();
      expect(
        find.text('Chạm một đầu rãnh chữ V phía sau các nhú đài.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Hủy chọn điểm'));
      await tester.tap(find.text('Hủy chọn điểm'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(editLine);
      await tester.tap(editLine);
      await tester.pumpAndSettle();
      Future<void> touch(double x, double y) async {
        final raw = find.byType(RawImage);
        await tester.ensureVisible(raw);
        await tester.pumpAndSettle();
        final photo = tester.getRect(raw);
        await tester.tapAt(
          photo.topLeft + Offset(x * photo.width, y * photo.height),
        );
        await tester.pumpAndSettle();
      }

      await touch(.2, .15);
      expect(find.text('Chạm đầu còn lại của rãnh chữ V.'), findsOneWidget);
      await touch(.8, .15);
      await tester.tap(find.text('Lùi một mốc'));
      await tester.pumpAndSettle();
      expect(find.text('Chạm đầu còn lại của rãnh chữ V.'), findsOneWidget);
      await touch(.8, .15);
      expect(find.text('Chạm điểm tận cùng của chóp lưỡi.'), findsOneWidget);
      await touch(.5, .92);
      expect(find.text('Hủy chọn điểm'), findsNothing);
      final overlay = tester.widget<TongueAnalyzedCanvasOverlay>(
        find.byType(TongueAnalyzedCanvasOverlay),
      );
      expect(overlay.modelOutput.regionCentroids.keys.join(), 'ABCDEF');
      expect(find.byTooltip('Cài đặt hiển thị ảnh lưỡi'), findsNothing);
      expect(overlay.modelOutput.gridFrame.first.y, closeTo(.15, .001));
      expect(overlay.modelOutput.gridFrame.last.y, closeTo(.92, .001));
      expect(
        overlay.modelOutput.dividerPolylines.last.first.y,
        closeTo(.535, .001),
      );
      // A visual correction must invalidate the confirmation before proceeding.
      final direction = find.byKey(const ValueKey('confirm-tongue-direction'));
      await tester.tap(direction);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(direction).value, isTrue);
      for (final degrees in [90, -90, 180, 1, -1, 0]) {
        final rotate = find.byKey(ValueKey('turn-$degrees'));
        await tester.ensureVisible(rotate);
        await tester.pumpAndSettle();
        await tester.tap(rotate);
        await tester.pumpAndSettle();
        expect(tester.widget<CheckboxListTile>(direction).value, isFalse);
        final view = tester.widget<TongueAnalyzedCanvasOverlay>(
          find.byType(TongueAnalyzedCanvasOverlay),
        );
        expect(view.image.height, greaterThan(view.image.width));
        expect(view.axisBase!.x, closeTo(view.axisTip!.x, 1e-7));
        expect(view.axisBase!.y, lessThan(view.axisTip!.y));
        expect(view.modelOutput.regionCentroids, hasLength(6));
      }
      await tester.tap(find.text('Chụp lại'));
      await tester.pumpAndSettle();
      await selectUsablePhoto();
      final editAxis = find.byKey(const ValueKey('axis-2'));
      await tester.ensureVisible(editAxis);
      await tester.tap(editAxis);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Chạm vào giữa viền sau cùng của mặt lưng lưỡi nhìn thấy rõ.',
        ),
        findsOneWidget,
      );
      final continueButton = find.widgetWithText(FilledButton, 'Tiếp tục');
      expect(tester.widget<FilledButton>(continueButton).onPressed, isNull);
      final cancelAxis = find.text('Hủy chọn điểm');
      await tester.ensureVisible(cancelAxis);
      await tester.tap(cancelAxis);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(continueButton).onPressed, isNull);
      final confirm = find.byKey(const ValueKey('confirm-tongue-direction'));
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(continueButton).onPressed, isNotNull);
      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      expect(find.text('Đã chuyển sang bảng hỏi'), findsOneWidget);
      expect(find.text('Xác nhận ảnh'), findsNothing);
    },
  );

  testWidgets(
    'Quiz free Next, Header answered/unanswered tracker, Summary table & Submit gate',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final questions = QuestionnaireRepository.defaultQuestions;
      Map<String, Set<String>>? submittedAnswers;
      var isAnalyzingCoating = true;
      late StateSetter updateQuiz;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                updateQuiz = setState;
                return BreathCareQuizScreen(
                  questions: questions,
                  onBack: () {},
                  isAnalyzingCoating: isAnalyzingCoating,
                  onCompleteQuiz: (answers) => submittedAnswers = answers,
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Header hiển thị câu đã chọn / chưa chọn
      expect(find.text('BẢNG CÂU HỎI'), findsOneWidget);
      expect(find.text('Câu hỏi 1 / 10'), findsOneWidget);
      expect(find.text('Đang phân tích rêu lưỡi…'), findsOneWidget);
      expect(find.text('Đã chọn (0)'), findsOneWidget);
      expect(find.text('Chưa chọn (10)'), findsOneWidget);

      // Cho phép bấm "Câu tiếp theo" tự do dù chưa chọn câu 1
      await tester.tap(find.text('Câu tiếp theo'));
      await tester.pumpAndSettle();
      expect(find.text('Câu hỏi 2 / 10'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('quiz_header_summary')));
      await tester.pumpAndSettle();
      expect(find.text('Bảng tổng hợp câu trả lời'), findsOneWidget);
      expect(find.text('Còn 10 câu chưa hoàn tất'), findsOneWidget);
      expect(find.byKey(const ValueKey('quiz_submit_btn')), findsNothing);
      expect(find.text('Trả lời câu 1'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('quiz_next_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Câu hỏi 1 / 10'), findsOneWidget);
      expect(submittedAnswers, isNull);

      for (var i = 0; i < questions.length; i++) {
        final firstOptionLabel = questions[i].luachon.first.noidung;
        await tester.ensureVisible(find.text(firstOptionLabel));
        await tester.tap(find.text(firstOptionLabel));
        await tester.pumpAndSettle();
        if (i < questions.length - 1) {
          await tester.tap(find.text('Câu tiếp theo'));
          await tester.pumpAndSettle();
        } else {
          await tester.tap(find.text('Xem bảng tổng hợp'));
          await tester.pumpAndSettle();
        }
      }

      // Đã đủ 10/10 -> nút Submit được kích hoạt và trả về kết quả
      expect(find.text('Đã trả lời đủ 10/10 câu'), findsOneWidget);
      expect(find.text('Hoàn tất & Xem kết quả'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('quiz_submit_btn')));
      await tester.pumpAndSettle();
      expect(submittedAnswers, isNull);
      updateQuiz(() => isAnalyzingCoating = false);
      await tester.pumpAndSettle();
      expect(find.text('Đang phân tích rêu lưỡi…'), findsNothing);
      expect(find.text('Đã trả lời đủ 10/10 câu'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('quiz_submit_btn')));
      await tester.pumpAndSettle();
      expect(submittedAnswers, isNotNull);
      expect(submittedAnswers!.length, 10);
    },
  );

  testWidgets(
    'Result overview and separate consultation for legacy results render without overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          builder: _withLargeText,
          home: Scaffold(
            body: BreathCareResultScreen(
              result: QuestionnaireRepository.createSampleResult(level: 2)
                  .copyWith(
                    aiExplanation: 'Bản ghi cũ có nội dung FKG.',
                    causeAnalysis: const [
                      CauseContribution(
                        causeName: 'Rêu vi khuẩn cuống lưỡi (WTCI)',
                        category: 'Trong khoang miệng',
                        contributionPercent: 65,
                        description: 'Rêu tập trung tại 1/3 sau cuống lưỡi sản sinh hợp chất lưu huỳnh dễ bay hơi (VSC).',
                      ),
                    ],
                  ),
              onBackToHome: () {},
              onStartNewAssessment: () {},
              onShowVisitGuidance: () {},
              onOpenCareSchedule: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mức độ'), findsOneWidget);
      expect(find.text('Phân tích kết quả'), findsOneWidget);
      expect(find.text('Rêu ở gốc lưỡi'), findsOneWidget);
      expect(
        find.text('Ảnh cho thấy nhiều rêu ở phần sau của lưỡi.'),
        findsOneWidget,
      );
      expect(find.textContaining(RegExp('FKG|WTCI|VSC|65%')), findsNothing);

      await tester.ensureVisible(find.text('Xem dữ liệu đã lưu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem dữ liệu đã lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Rêu lưỡi theo từng vùng'), findsOneWidget);
      expect(find.byType(RawImage), findsNothing);
      expect(find.text('Ảnh chụp gốc'), findsNothing);

      await tester.ensureVisible(find.text('Thu gọn'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thu gọn'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Hướng dẫn chải lưỡi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hướng dẫn chải lưỡi'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Chọn tay bạn thường dùng'), findsNothing);
      expect(find.text('Cách giảm buồn nôn khi chải lưỡi'), findsOneWidget);
      await tester.tap(find.byTooltip('Quay lại').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Liên hệ bác sĩ'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Tư vấn'), findsOneWidget);
      expect(find.text('Bạn nên làm gì tiếp theo?'), findsOneWidget);
      expect(find.text('Các bước chăm sóc'), findsOneWidget);
    },
  );
}

Widget _withLargeText(BuildContext context, Widget? child) => MediaQuery(
  data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
  child: child!,
);

class _TestAccountRepository extends LocalAccountRepository {
  @override
  bool get googleAvailable => true;

  LocalAccount? registered;

  @override
  Future<LocalAccount> register({
    required String familyName,
    required String givenName,
    required AccountProfileSeed profile,
    required String contact,
    required String password,
    required String passwordConfirmation,
  }) async => registered = LocalAccount(
    name: '$familyName $givenName',
    email: '',
    phone: AccountContact.parse(contact)!.value,
    pendingProfile: profile,
  );

  @override
  Future<LocalAccount?> restoreSession() async => null;

  @override
  Future<LocalAccount> signIn({
    required String contact,
    required String password,
  }) async => LocalAccount(
    email: contact,
    name: 'Nguyễn An',
    sessionCreatedAt: DateTime.now().toUtc(),
  );

  @override
  Future<LocalAccount?> signInWithGoogle() async =>
      const LocalAccount(email: 'google@example.com', name: 'Tên Google');

  @override
  Future<void> completeProfileSetup(LocalAccount account) async {}

  @override
  Future<void> signOut() async {}
}

class _TestGoogleAccountProvider extends GoogleAccountProvider {
  GoogleAccountIdentity? identity = const GoogleAccountIdentity(
    subject: 'google-subject',
    email: 'user@example.com',
    name: 'Tên Google',
  );

  @override
  Future<GoogleAccountIdentity?> authenticate() async => identity;
}
