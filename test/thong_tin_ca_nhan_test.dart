import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/database/co_so_du_lieu.dart';
import 'package:mobileapp/data/database/kho_lich_cham_soc.dart';
import 'package:mobileapp/data/dia_chi_viet_nam.dart';
import 'package:mobileapp/data/kho_tai_khoan.dart';
import 'package:mobileapp/model/ngay_sinh.dart';
import 'package:mobileapp/ui/cai_dat_ca_nhan_va_gia_dinh.dart';
import 'package:mobileapp/ui/components/thong_tin_ca_nhan.dart';

Future<void> tapText(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    VietnamAddresses.configure(
      cacheDirectory: () async => throw const FileSystemException('No cache'),
      fetcher: (_) async => throw const SocketException('Offline'),
    );
    addTearDown(VietnamAddresses.resetForTesting);
  });

  test('Birthday is a real calendar date and respects age limits', () {
    final today = DateTime(2026, 12, 24);
    expect(BirthDate.parse('2001-02-29'), isNull);
    expect(BirthDate.parse('2024-02-31'), isNull);
    expect(BirthDate.valid('2027-01-01', today: today), isFalse);
    expect(BirthDate.valid('2025-12-25', today: today), isFalse);
    expect(BirthDate.valid('2025-12-24', today: today), isTrue);
    expect(BirthDate.valid('1905-12-24', today: today), isFalse);
    expect(BirthDate.valid('1905-12-25', today: today), isTrue);
    expect(BirthDate.age('1991-12-25', today: today), 34);
    expect(BirthDate.age('1991-12-24', today: today), 35);
    expect(BirthDate.group(35), '35-54');
    expect(BirthDate.display('2000-02-29'), '29/02/2000');
    expect(BirthDate.fromInput('29/02/2000'), '2000-02-29');
  });

  test(
    'Old pending profile retains its age without guessing a birthday or gender',
    () {
      final old = AccountProfileSeed.fromJson({
        'age': 32,
        'occupation': 'QA',
        'address': 'TP HCM',
      })!;
      expect(old.age, 32);
      expect(old.birthDate, isEmpty);
      expect(old.gender, 'unspecified');
      expect(old.address, 'TP HCM');
    },
  );

  test(
    'Both address directories are complete and selected names round trip',
    () async {
      final book = await VietnamAddresses.load();
      expect(book.provinces(false).length, 34);
      expect(book.provinces(true).length, 63);
      var districts = 0, wards = 0, islands = 0, current = 0;
      for (final legacy in [false, true]) {
        for (final p in book.provinces(legacy)) {
          final choices = legacy ? book.districts(p) : <String?>[null];
          for (final d in choices) {
            if (d != null) districts++;
            final children = book.wards(p, d);
            if (legacy) {
              wards += children.length;
            } else {
              current += children.length;
            }
            if (children.isEmpty) islands++;
            for (final w in children.isEmpty ? <String?>[null] : children) {
              final address = AddressSelection(
                province: p,
                district: d,
                ward: w,
                detail: 'Số 5, ngõ 1',
              );
              final restored = book.match(address.formatted);
              expect(restored?.formatted, address.formatted);
              expect(restored?.district, d);
              expect(restored?.ward, w);
            }
          }
        }
      }
      expect([districts, wards, islands, current], [696, 10035, 5, 3321]);
      expect(
        book.match('Phường Phúc Xá, Quận Cầu Giấy, Thành phố Hà Nội'),
        isNull,
      );
      final island = book.match('Huyện Côn Đảo, Tỉnh Bà Rịa - Vũng Tàu');
      expect(island?.district, 'Huyện Côn Đảo');
      expect(island?.ward, isNull);
    },
  );

  testWidgets(
    'Changing an address clears its children, search ignores accents and mode changes reset selections',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final data = PersonalFormData();
      addTearDown(data.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Form(child: PersonalFields(data: data)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '29022001');
      await tester.pumpAndSettle();
      expect(
        find.text('Nhập ngày sinh hợp lệ (từ 1 đến 120 tuổi).'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextFormField).first, '29022000');
      await tester.pumpAndSettle();
      expect(data.birthDate, '2000-02-29');
      await tapText(tester, 'Tỉnh / Thành phố');
      await tester.enterText(find.byType(TextField).last, 'ha noi');
      await tester.pumpAndSettle();
      await tapText(tester, 'Thành phố Hà Nội');
      await tapText(tester, 'Quận / Huyện');
      await tapText(tester, 'Quận Ba Đình');
      await tapText(tester, 'Xã / Phường');
      await tapText(tester, 'Phường Phúc Xá');
      expect(data.address, 'Phường Phúc Xá, Quận Ba Đình, Thành phố Hà Nội');
      await tapText(tester, 'Quận / Huyện');
      await tapText(tester, 'Quận Hoàn Kiếm');
      expect(data.ward, isNull);
      await tapText(tester, 'Tỉnh / Thành phố');
      await tester.enterText(find.byType(TextField).last, 'da nang');
      await tester.pumpAndSettle();
      await tapText(tester, 'Thành phố Đà Nẵng');
      expect(data.district, isNull);
      await tapText(tester, 'Hai cấp');
      expect(data.province, isNull);
      expect(find.text('Quận / Huyện'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Personal settings edit and persist birth date, sex and a linked address in SQLite',
    (tester) async {
      late BreathCareDatabase db;
      await tester.runAsync(() async {
        db = await BreathCareDatabase.openInMemory();
        BreathCareDatabase.setTestInstance(db);
        final repo = CareScheduleRepository.instance;
        final profile = await repo.getProfile();
        await repo.updateProfile(
          profile.copyWith(displayName: 'An', age: 29, address: 'HN cũ'),
        );
      });
      var saved = false;
      Future<void> open() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BreathCarePersonalSettings(
                account: const LocalAccount(
                  name: 'An',
                  email: 'an@example.com',
                ),
                onSaved: () => saved = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await open();
      expect(find.text('HN cũ'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(1), '01011990');
      await tapText(tester, 'Nam');
      await tapText(tester, 'Đổi địa chỉ');
      await tapText(tester, 'Hai cấp');
      await tapText(tester, 'Tỉnh / Thành phố');
      await tapText(tester, 'Thành phố Hà Nội');
      await tapText(tester, 'Xã / Phường');
      await tapText(tester, 'Phường Ba Đình');
      await tester.ensureVisible(find.text('Lưu thông tin'));
      await tester.pumpAndSettle();
      final save = tester
          .widget<FilledButton>(find.byType(FilledButton))
          .onPressed!;
      await tester.runAsync(() async {
        save();
        for (var i = 0; !saved && i < 100; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        final restored = await CareScheduleRepository.instance.getProfile();
        expect(restored.birthDate, '1990-01-01');
        expect(restored.currentAge, DateTime.now().year - 1990);
        expect(restored.gender, 'male');
        expect(restored.address, 'Phường Ba Đình, Thành phố Hà Nội');
      });
      expect(saved, isTrue);
      await tester.pumpWidget(const SizedBox());
      await open();
      expect(find.text('01/01/1990'), findsOneWidget);
      expect(find.text('Phường Ba Đình'), findsOneWidget);
      expect(find.text('Quận / Huyện'), findsNothing);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Nam'))
            .selected,
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await db.close();
        BreathCareDatabase.resetSingleton();
      });
    },
  );
}
