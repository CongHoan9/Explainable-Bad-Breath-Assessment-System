import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobileapp/data/database/co_so_du_lieu.dart';
import 'package:mobileapp/data/database/luoc_do_du_lieu.dart';
import 'package:mobileapp/data/database/kho_lich_cham_soc.dart';
import 'package:mobileapp/data/database/du_lieu_cham_soc.dart';
import 'package:mobileapp/data/database/ma_hoa_du_lieu_cuc_bo.dart';
import 'package:mobileapp/data/history/du_lieu_lich_su.dart';
import 'package:mobileapp/data/history/kho_lich_su.dart';
import 'package:mobileapp/data/kho_cau_hoi.dart';
import 'package:mobileapp/model/nguoi_duoc_danh_gia.dart';
import 'package:mobileapp/model/du_lieu_bang_hoi.dart';
import 'package:mobileapp/ui/chon_nguoi_duoc_danh_gia.dart';
import 'package:mobileapp/ui/dieu_huong_ung_dung.dart';
import 'package:mobileapp/ui/man_hinh_lich_su.dart';
import 'package:mobileapp/data/kho_tai_khoan.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const owner = AssessmentPerson(
    name: 'Nguyễn An',
    ageGroup: '18-34',
    gender: 'female',
    isSelf: true,
    confirmedAt: 123,
  );
  const other = AssessmentPerson(
    name: 'Nguyễn An',
    ageGroup: '35-54',
    gender: 'male',
    isSelf: false,
    confirmedAt: 124,
    familyMemberId: 'saved-relative',
    relationship: 'Anh',
  );
  test('Profile labels show only the name and optional relationship', () {
    expect(owner.displayLabel, 'Nguyễn An');
    expect(other.displayLabel, 'Nguyễn An · Anh');
    expect(owner.filterKey, isNot(other.filterKey));
  });

  const thickRegion = TongueRegionWTCI(
    regionIndex: 0,
    regionName: 'Vùng A',
    isBackRegion: true,
    coatingThicknessEstimate: CoatingThicknessEstimate.thick,
  );

  test('Photos, overlay, geometry and confirmed identity survive a database reopen', () async {
    final dir = await Directory.systemTemp.createTemp(
      'breathcare_history_media_',
    );
    addTearDown(() => dir.delete(recursive: true));
    final dbPath = '${dir.path}/history.db';
    final keyPath = '${dir.path}/keys';
    var db = await BreathCareDatabase.openAtPathStatic(
      dbPath,
      cipher: await LocalPayloadCipher.openOrCreateInDirectory(keyPath),
    );
    addTearDown(() => db.close());
    var repo = AssessmentHistoryRepository.withDatabase(db);
    final base = QuestionnaireRepository.createSampleResult(level: 2);
    final regions = [thickRegion, ...base.tongueRegions.skip(1)];
    final result = base.copyWith(
      id: 'photo-session',
      tongueRegions: regions,
      tongueSegmentation: TongueSegmentationModelOutput(
        regions: regions,
        contourPoints: const [
          NormalizedPoint(0.1, 0.1),
          NormalizedPoint(0.9, 0.1),
          NormalizedPoint(0.5, 0.9),
        ],
        gridFrame: const [
          NormalizedPoint(0.1, 0.2),
          NormalizedPoint(0.9, 0.2),
          NormalizedPoint(0.9, 0.85),
          NormalizedPoint(0.1, 0.85),
        ],
        dividerPolylines: const [
          [NormalizedPoint(0.1, 0.5), NormalizedPoint(0.9, 0.5)],
        ],
        regionCentroids: const {'A': NormalizedPoint(0.25, 0.25)},
        regionOutlines: const {
          0: [
            [
              NormalizedPoint(0.1, 0.1),
              NormalizedPoint(0.4, 0.1),
              NormalizedPoint(0.25, 0.5),
            ],
          ],
        },
        totalCoveragePercent: 47.5,
        totalScoreWTCI: 8,
        coatingColorEstimate: const TongueCoatingColor(
          status: CoatingColorStatus.estimated,
          colors: ['yellow'],
          scores: {'yellow': .87},
        ),
      ),
    );
    final photo = File('assets/images/guide_posture_standard.png')
        .readAsBytesSync();
    final overlay = Uint8List.fromList([137, 80, 78, 71, 1, 2, 3]);
    await repo.saveAssessmentAsync(
      result,
      person: other,
      media: AssessmentMedia(photoPng: photo, overlayPng: overlay),
    );
    await repo.saveAssessmentAsync(base.copyWith(id: 'legacy'));
    final currentRows = await (await db.database).query(
      BreathCareSchema.tableAssessments,
      columns: ['history_summary', 'photo_thumbnail'],
      where: 'id = ?',
      whereArgs: [result.id],
    );
    expect(currentRows.single['history_summary'], isA<String>());
    expect(currentRows.single['photo_thumbnail'], isA<String>());
    await (await db.database).update(
      BreathCareSchema.tableAssessments,
      {'history_summary': null, 'photo_thumbnail': null},
      where: 'id = ?',
      whereArgs: [result.id],
    );
    final care = CareScheduleRepository.withDatabase(db);
    final profile = await care.getProfile();
    await care.updateProfile(
      profile.copyWith(displayName: 'Tên mới', ageGroup: '55+'),
    );
    await db.close();

    db = await BreathCareDatabase.openAtPathStatic(
      dbPath,
      cipher: await LocalPayloadCipher.openOrCreateInDirectory(keyPath),
    );
    addTearDown(db.close);
    repo = AssessmentHistoryRepository.withDatabase(db);
    final summaries = await repo.loadSummaries();
    final summary = summaries.singleWhere((row) => row.id == result.id);
    expect(summary.person!.filterKey, other.filterKey);
    expect(summary.hasAnalysisPhoto, isTrue);
    expect(repo.getAllHistory(), isEmpty);
    final thumb = (await repo.loadThumbnail(result.id))!;
    final header = ByteData.sublistView(thumb);
    expect(header.getUint32(16), lessThanOrEqualTo(192));
    expect(header.getUint32(20), lessThanOrEqualTo(192));
    final entry = (await repo.loadEntry(result.id))!;
    expect(entry.media!.photoPng, orderedEquals(photo));
    expect(entry.media!.overlayPng, orderedEquals(overlay));
    expect(
      entry.item.fullResult.tongueSegmentation!.totalCoveragePercent,
      47.5,
    );
    final rows = await repo.reloadFromDatabase();
    final item = rows.singleWhere((row) => row.id == result.id);
    expect(item.person!.name, other.name);
    expect(item.person!.isSelf, isFalse);
    expect(item.hasAnalysisPhoto, isTrue);
    expect(
      item.fullResult.tongueRegions.first.coatingThicknessEstimate,
      CoatingThicknessEstimate.thick,
    );
    expect(item.fullResult.tongueSegmentation!.totalCoveragePercent, 47.5);
    expect(item.fullResult.tongueSegmentation!.coatingColorEstimate!.colors, [
      'yellow',
    ]);
    expect(
      item
          .fullResult
          .tongueSegmentation!
          .coatingColorEstimate!
          .scores['yellow'],
      .87,
    );
    expect(
      item.fullResult.tongueSegmentation!.regionOutlines[0]!.single.length,
      3,
    );
    expect(item.fullResult.tongueSegmentation!.gridFrame, hasLength(4));
    expect(item.fullResult.tongueSegmentation!.gridFrame.last.y, 0.85);
    expect(item.fullResult.tongueSegmentation!.regionCentroids['A']!.x, 0.25);
    final media = (await repo.loadMedia(item.id))!;
    expect(media.photoPng, orderedEquals(photo));
    expect(media.overlayPng, orderedEquals(overlay));
    expect(rows.singleWhere((row) => row.id == 'legacy').person, isNull);
    expect(
      rows
          .singleWhere((row) => row.id == 'legacy')
          .fullResult
          .tongueRegions
          .first
          .coatingThicknessEstimate,
      isNull,
    );
    expect(await repo.loadMedia('legacy'), isNull);
    final stored = await (await db.database).query(
      BreathCareSchema.tableAssessments,
      where: 'id = ?',
      whereArgs: [result.id],
    );
    expect(
      stored.single['encrypted_payload'],
      isNot(contains(base64Encode(photo))),
    );
    await repo.deleteAssessmentAsync(result.id);
    expect(await repo.loadMedia(result.id), isNull);
    expect(await repo.loadThumbnail(result.id), isNull);
    expect(repo.getAllHistory().any((row) => row.id == result.id), isFalse);
    final restoredProfile = await CareScheduleRepository.withDatabase(db)
        .getProfile();
    expect(restoredProfile.displayName, 'Tên mới');
  });

  test('A failed history transaction leaves neither a cached photo nor a partial record', () async {
    final db = await BreathCareDatabase.openInMemory();
    addTearDown(db.close);
    final repo = AssessmentHistoryRepository.withDatabase(db);
    await (await db.database).execute("""
      CREATE TRIGGER reject_region BEFORE INSERT ON assessment_tongue_regions
      BEGIN SELECT RAISE(ABORT, 'Injected region write failure'); END;
    """);
    final broken = QuestionnaireRepository.createSampleResult().copyWith(
      id: 'failed-save',
    );
    await expectLater(
      repo.saveAssessmentAsync(
        broken,
        person: owner,
        media: AssessmentMedia(photoPng: Uint8List.fromList([1, 2, 3])),
      ),
      throwsException,
    );
    expect(repo.getAllHistory(), isEmpty);
    expect(await repo.loadMedia(broken.id), isNull);
    final rows = await (await db.database).query(
      BreathCareSchema.tableAssessments,
    );
    expect(rows, isEmpty);
  });

  test('History filters separate the same name, roles, legacy records and inclusive dates', () {
    final base = QuestionnaireRepository.createSampleResult();
    AssessmentHistoryItem record(
      String id,
      AssessmentPerson? person,
      DateTime day,
      int severity,
    ) => AssessmentHistoryItem(
      id: id,
      person: person,
      timestamp: day.millisecondsSinceEpoch,
      severityLevel: severity,
      severityTitle: '',
      averageCoveragePercentage: 30,
      primaryCause: '',
      fullResult: base,
    );
    final rows = [
      record('self', owner, DateTime(2026, 12, 3, 23, 59), 2),
      record('other', other, DateTime(2026, 12, 3, 10), 2),
      record('next', owner, DateTime(2026, 12, 4), 2),
      record('low', owner, DateTime(2026, 12, 3, 8), 0),
      record('legacy', null, DateTime(2026, 12, 3), 2),
    ];
    final filter = AssessmentHistoryFilter(
      severity: 2,
      type: 'self',
      personKey: owner.filterKey,
      fromDay: DateTime(2026, 12, 3),
      toDay: DateTime(2026, 12, 3),
    );
    expect(rows.where(filter.matches).map((row) => row.id), ['self']);
    expect(
      rows
          .where(const AssessmentHistoryFilter(type: 'other').matches)
          .single
          .id,
      'other',
    );
    expect(
      rows
          .where(const AssessmentHistoryFilter(type: 'legacy').matches)
          .single
          .id,
      'legacy',
    );
    expect(
      rows
          .where(AssessmentHistoryFilter(personKey: other.filterKey).matches)
          .single
          .id,
      'other',
    );
  });

  testWidgets(
    'Opening saved history restores the photo and coating overlay in the result',
    (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final png = File('assets/images/guide_posture_standard.png')
          .readAsBytesSync();
      final expectedWidth = ByteData.sublistView(png).getUint32(16);
      late BreathCareDatabase database;
      await tester.runAsync(() async {
        database = await BreathCareDatabase.openInMemory();
        BreathCareDatabase.setTestInstance(database);
        final result = QuestionnaireRepository.createSampleResult(level: 2);
        final regions = [thickRegion, ...result.tongueRegions.skip(1)];
        await AssessmentHistoryRepository.instance.saveAssessmentAsync(
          result.copyWith(id: 'saved-photo', tongueRegions: regions),
          person: other,
          media: AssessmentMedia(photoPng: png, overlayPng: png),
        );
        await AssessmentHistoryRepository.instance.saveAssessmentAsync(
          result.copyWith(
            id: 'owner-result',
            severityTitle: 'Mức đánh giá chính chủ',
          ),
          timestamp: DateTime.now()
              .subtract(const Duration(days: 1))
              .millisecondsSinceEpoch,
          person: owner,
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          home: BreathCareAppNavigation(
            account: const LocalAccount(
              email: 'user@example.com',
              name: 'Chính chủ',
            ),
            onSignIn: (_) async => true,
            onSignOut: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Lịch sử'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'History layout');
      final card = find.byKey(const ValueKey('history-saved-photo'));
      await tester.scrollUntilVisible(
        card,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      final thumbnail = find.descendant(of: card, matching: find.byType(Image));
      expect(thumbnail, findsOneWidget);
      expect(tester.widget<Image>(thumbnail).semanticLabel, 'Ảnh lưỡi đã lưu');
      expect(tester.takeException(), isNull, reason: 'History card layout');
      final historyScreen = tester.widget<BreathCareHistoryScreen>(
        find.byType(BreathCareHistoryScreen),
      );
      final item = AssessmentHistoryRepository.getAll().singleWhere(
        (item) => item.id == 'saved-photo',
      );
      await tester.runAsync(() => historyScreen.onSelectAssessment(item));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Saved result overview layout',
      );
      expect(find.text(other.displayLabel), findsOneWidget);
      expect(find.byType(RawImage), findsNothing);
      await tester.tap(find.text('Nhấn để xem'));
      await tester.pumpAndSettle();
      expect(find.byType(RawImage), findsNWidgets(2));
      expect(
        tester.widget<RawImage>(find.byType(RawImage).first).image!.width,
        expectedWidth,
      );
      expect(find.byTooltip('Cài đặt hiển thị ảnh lưỡi'), findsNothing);
      await tester.ensureVisible(find.byType(InteractiveViewer));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(InteractiveViewer));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tùy chọn ảnh'), findsOneWidget);
      expect(find.byTooltip('Cài đặt hiển thị ảnh lưỡi'), findsOneWidget);
      await tester.tap(find.byTooltip('Cài đặt hiển thị ảnh lưỡi'));
      await tester.pumpAndSettle();
      expect(find.byType(SwitchListTile), findsNWidgets(6));
      expect(find.text('Ảnh này chưa có dữ liệu'), findsWidgets);
      await tester.tap(find.text('Rêu lưỡi'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Đóng cài đặt'));
      await tester.pumpAndSettle();
      expect(find.byType(RawImage), findsOneWidget);
      await tester.tap(find.byTooltip('Đóng ảnh'));
      await tester.pumpAndSettle();
      expect(find.byType(RawImage), findsOneWidget);
      expect(find.text('Độ phủ'), findsOneWidget);
      expect(find.text('Độ dày AI'), findsNothing);
      expect(find.text('Dày'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Cá nhân'), findsNothing);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cá nhân'));
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('Mức đánh giá chính chủ'), findsOneWidget);
      expect(find.text('Tổng số lần đánh giá: 1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await AssessmentHistoryRepository.instance.clearAllHistoryAsync();
        await database.close();
        BreathCareDatabase.resetSingleton();
      });
      AssessmentHistoryRepository.clearAll();
    },
  );

  testWidgets(
    'Personal confirmation is mandatory and switching to another person clears the owner details',
    (tester) async {
      AssessmentPerson? confirmed;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BreathCarePersonScreen(
              initialName: owner.name,
              profile: const UserProfileRecord(
                id: 'self',
                pseudonymCode: 'owner',
                displayName: 'Nguyễn An',
                ageGroup: '18-34',
                age: 30,
                gender: 'female',
                occupation: 'Giáo viên',
                address: 'Hà Nội',
                phone: '0123456789',
                familyMembers: [
                  FamilyMember(
                    id: 'saved-relative',
                    name: 'Người được chụp hộ',
                    relationship: 'Anh',
                  ),
                ],
                createdAt: 0,
                updatedAt: 0,
              ),
              onBack: () {},
              onSave: (person) async => confirmed = person,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final submit = find.widgetWithText(
        FilledButton,
        'Xác nhận và mở bảng hỏi',
      );
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      final name = find.byKey(const ValueKey('person-name'));
      expect(tester.widget<TextFormField>(name).controller!.text, owner.name);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is EditableText &&
              widget.controller ==
                  tester.widget<TextFormField>(name).controller &&
              widget.readOnly,
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Chụp cho người khác'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('person-age')), findsOneWidget);
      for (final field in tester.widgetList<TextFormField>(
        find.byType(TextFormField),
      )) {
        expect(field.controller!.text, '');
      }
      final picker = find.byKey(const ValueKey('person-family-member'));
      await tester.ensureVisible(picker);
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Người được chụp hộ · Anh').last);
      await tester.pumpAndSettle();
      final checkbox = find.byType(CheckboxListTile);
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(confirmed!.isSelf, isFalse);
      expect(confirmed!.name, 'Người được chụp hộ');
      expect(confirmed!.familyMemberId, 'saved-relative');
      expect(confirmed!.relationship, 'Anh');
      expect(confirmed!.age, isNull);
      expect(confirmed!.gender, 'unspecified');
      expect(confirmed!.address, '');
    },
  );
}
