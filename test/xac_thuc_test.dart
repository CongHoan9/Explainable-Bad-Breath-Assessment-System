import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/dang_nhap_google.dart';
import 'package:mobileapp/data/dia_chi_viet_nam.dart';
import 'package:mobileapp/data/kho_tai_khoan.dart';
import 'package:mobileapp/main.dart';
import 'package:mobileapp/ui/dieu_huong_ung_dung.dart';
import 'package:mobileapp/ui/man_hinh_dang_ky.dart';
import 'package:mobileapp/ui/man_hinh_dang_nhap.dart';
import 'package:mobileapp/ui/man_hinh_quen_mat_khau.dart';
import 'package:mobileapp/ui/theme/giao_dien_chung.dart';

const _key = 'breathcare.local_accounts.v1';
const _notice = 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.';
const _storage = FlutterSecureStorage();
final _start = DateTime.utc(2026, 12, 24, 10);
const _week = Duration(seconds: 604800);

class _Identity extends GoogleAccountProvider {
  @override
  Future<GoogleAccountIdentity> authenticate() async =>
      const GoogleAccountIdentity(
        subject: '123',
        email: 'an@example.com',
        name: 'An',
      );
}

class _Delayed extends LocalAccountRepository {
  final result = Completer<LocalAccount>();
  int calls = 0;
  @override
  Future<LocalAccount> signIn({
    required String contact,
    required String password,
  }) {
    calls++;
    return result.future;
  }

  @override
  Future<LocalAccount> register({
    required String familyName,
    required String givenName,
    required AccountProfileSeed profile,
    required String contact,
    required String password,
    required String passwordConfirmation,
  }) async => throw const LocalAccountException(
    'Số điện thoại hoặc email này đã được đăng ký trên thiết bị.',
    duplicateContact: true,
  );
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DateTime now;
  late LocalAccountRepository repository;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'breathcare.onboarding_completed.v1': '1',
      'breathcare.language': 'vi',
    });
    now = _start;
    repository = LocalAccountRepository(_storage, _Identity(), () => now);
  });

  Future<Map<String, dynamic>> stored() async =>
      jsonDecode((await _storage.read(key: _key))!);

  test('Restore never extends either timestamp, even one millisecond before expiry', () async {
    final first = (await repository.signInWithGoogle())!;
    expect(first.sessionCreatedAt, _start);
    expect(first.sessionExpiresAt, _start.add(_week));
    final initial = await stored();
    expect(
      initial['sessionExpiresAt'] - initial['sessionCreatedAt'],
      604800000,
    );
    now = _start.add(_week).subtract(const Duration(milliseconds: 1));
    final reopened = LocalAccountRepository(_storage, _Identity(), () => now);
    final account = (await reopened.restoreSession())!;
    expect(reopened.remaining(account), const Duration(milliseconds: 1));
    expect(await stored(), initial);
    now = _start.add(_week);
    final expired = await reopened.readSession();
    expect(expired.account, isNull);
    expect(expired.expired, isTrue);
    expect(
      (await stored()).keys.where((key) => key.startsWith('session')),
      isEmpty,
    );
    expect(await repository.restoreSession(), isNull);
    final next = (await repository.signInWithGoogle())!;
    expect(next.storageId, first.storageId);
    expect(next.sessionCreatedAt, now);
    await repository.signOut();
    expect(
      (await stored()).keys.where((key) => key.startsWith('session')),
      isEmpty,
    );
    expect((await repository.readSession()).expired, isFalse);
  });

  test('Missing dates, extended deadlines, absent accounts and clock rollback fail closed', () async {
    for (final change in <void Function(Map<String, dynamic>)>[
      (data) => data.remove('sessionCreatedAt'),
      (data) => data['sessionExpiresAt'] += 1000,
      (data) => data['session'] = 'missing',
      (data) => now = _start.subtract(const Duration(seconds: 1)),
    ]) {
      await repository.signInWithGoogle();
      final data = await stored();
      change(data);
      await _storage.write(key: _key, value: jsonEncode(data));
      expect((await repository.readSession()).expired, isTrue);
      expect((await stored())['accounts'], isNotEmpty);
    }
  });

  test('Repository rejects invalid profiles, contacts, short and mismatched passwords', () async {
    for (final (age, contact, password, confirm) in [
      (121, 'an@example.com', '12345678', '12345678'),
      (25, 'a@', '12345678', '12345678'),
      (25, 'an@-example.com', '12345678', '12345678'),
      (25, 'an@domain..com', '12345678', '12345678'),
      (25, '.an@example.com', '12345678', '12345678'),
      (25, 'an@example.com', '1234567', '1234567'),
      (25, 'an@example.com', '12345678', 'different'),
    ]) {
      await expectLater(
        repository.register(
          familyName: 'Nguyễn',
          givenName: 'An',
          profile: AccountProfileSeed(
            birthDate: '${DateTime.now().year - age}-01-01',
            gender: 'male',
            occupation: 'Test',
            address: 'Phường Ba Đình, Thành phố Hà Nội',
          ),
          contact: contact,
          password: password,
          passwordConfirmation: confirm,
        ),
        throwsA(isA<LocalAccountException>()),
      );
    }
    expect(await repository.restoreSession(), isNull);
  });

  for (final mode in [
    'cold start',
    'foreground timer',
    'resume',
    'short sleep',
    'revoked',
  ]) {
    testWidgets(
      'Session lock on $mode removes private routes and detaches the workspace',
      (tester) async {
        await repository.signInWithGoogle();
        now = _start
            .add(_week)
            .subtract(Duration(seconds: mode == 'cold start' ? 0 : 10));
        final opened = <LocalAccount?>[];
        await tester.pumpWidget(
          BreathCareApp(
            accountRepository: repository,
            openWorkspace: (account) async => opened.add(account),
          ),
        );
        await tester.pumpAndSettle();
        final home = find.byType(BreathCareAppNavigation);
        if (mode != 'cold start') {
          expect(opened.single, isNotNull);
          unawaited(
            Navigator.of(tester.element(home)).push(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Private route')),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Private route'), findsOneWidget);
          if (mode == 'foreground timer') {
            now = _start.add(_week);
            await tester.pump(const Duration(seconds: 10));
          } else {
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.paused,
            );
            if (mode == 'revoked') {
              await repository.signOut();
            } else if (mode == 'short sleep') {
              now = _start.add(_week).subtract(const Duration(seconds: 2));
            } else {
              now = _start.add(_week);
            }
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            );
            if (mode == 'short sleep') {
              await tester.pumpAndSettle();
              expect(find.text('Private route'), findsOneWidget);
              now = _start.add(_week);
              await tester.pump(const Duration(seconds: 2));
            }
          }
          await tester.pumpAndSettle();
        }
        expect(opened.last, isNull);
        expect(find.text(_notice), findsOneWidget);
        expect(find.text('Private route', skipOffstage: false), findsNothing);
        expect(
          Navigator.of(tester.element(find.byType(BreathCareSignInScreen)))
              .canPop(),
          isFalse,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(home, findsNothing);
        expect(await repository.restoreSession(), isNull);
      },
    );
  }

  testWidgets(
    'Welcome registration can switch to sign-in without stacking a form',
    (tester) async {
      await _storage.write(
        key: 'breathcare.onboarding_completed.v1',
        value: 'auth',
      );
      await tester.pumpWidget(
        BreathCareApp(
          accountRepository: repository,
          openWorkspace: (_) async {},
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, 'Đăng ký');
      await _tap(tester, 'Đã có tài khoản? Đăng nhập');
      expect(find.byType(BreathCareSignInScreen), findsOneWidget);
      expect(
        find.byType(BreathCareRegistrationScreen, skipOffstage: false),
        findsNothing,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('welcome-register')), findsOneWidget);
    },
  );

  testWidgets(
    'Small screen, keyboard, password help, autofill and single submission',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final fake = _Delayed();
      await tester.pumpWidget(
        MaterialApp(
          theme: BreathCareTheme.lightTheme,
          home: BreathCareSignInScreen(
            repository: fake,
            onAuthenticated: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Đăng nhập bằng Google'), findsNothing);
      await _tap(tester, 'Quên mật khẩu');
      expect(find.byType(BreathCarePasswordHelpScreen), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      await _tap(tester, 'Quay lại đăng nhập');
      await _tap(tester, 'Đăng nhập');
      expect(find.text('Nhập mật khẩu.'), findsOneWidget);
      expect(
        find.text('Nhập số điện thoại hoặc email hợp lệ.'),
        findsOneWidget,
      );
      final fields = find.byType(TextField);
      expect(
        tester.widget<TextField>(fields.first).autofillHints,
        contains(AutofillHints.email),
      );
      expect(
        tester.widget<TextField>(fields.last).autofillHints,
        contains(AutofillHints.password),
      );
      await tester.enterText(fields.first, 'example@example.com');
      await tester.enterText(fields.last, 'test password');
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Hiện mật khẩu'));
      await tester.tap(find.byTooltip('Hiện mật khẩu'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(fields.last).obscureText, isFalse);
      final button = find.byType(FilledButton);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.tap(button);
      await tester.pump();
      expect(fake.calls, 1);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      fake.result.completeError(
        const LocalAccountException(
          'Thông tin đăng nhập hoặc mật khẩu không đúng.',
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Thông tin đăng nhập hoặc mật khẩu không đúng.'),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Duplicate email returns to contact step and clears on correction',
    (tester) async {
      VietnamAddresses.configure(
        cacheDirectory: () async => throw const FileSystemException('No cache'),
        fetcher: (_) async => throw const SocketException('Offline'),
      );
      addTearDown(VietnamAddresses.resetForTesting);
      await tester.pumpWidget(
        MaterialApp(home: BreathCareRegistrationScreen(repository: _Delayed())),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'Nguyễn');
      await tester.enterText(fields.last, 'An');
      await _tap(tester, 'Tiếp tục');
      await tester.enterText(fields.first, '05/10/1997');
      await _tap(tester, 'Nam');
      await tester.enterText(fields.at(1), 'Test');
      await _tap(tester, 'Hai cấp');
      await _tap(tester, 'Tỉnh / Thành phố');
      await _tap(tester, 'Thành phố Hà Nội');
      await _tap(tester, 'Xã / Phường');
      await _tap(tester, 'Phường Ba Đình');
      await _tap(tester, 'Tiếp tục');
      await _tap(tester, 'Email');
      await tester.enterText(fields, 'an@');
      await _tap(tester, 'Tiếp tục');
      expect(find.text('Nhập email hợp lệ.'), findsOneWidget);
      await tester.enterText(fields, 'an@example.com');
      await _tap(tester, 'Tiếp tục');
      for (var i = 0; i < 2; i++) {
        await tester.enterText(fields.at(i), 'test password');
      }
      await _tap(tester, 'Đăng ký');
      expect(find.text('Bước 3/4'), findsOneWidget);
      final error = find.text(
        'Số điện thoại hoặc email này đã được đăng ký trên thiết bị.',
      );
      expect(error, findsOneWidget);
      await tester.enterText(fields, 'another@example.com');
      await tester.pumpAndSettle();
      expect(error, findsNothing);
    },
  );
}
