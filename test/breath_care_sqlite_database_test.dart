import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobileapp/data/database/breath_care_database.dart';
import 'package:mobileapp/data/database/breath_care_schema.dart';
import 'package:mobileapp/data/database/care_schedule_repository.dart';
import 'package:mobileapp/data/database/care_tracking_models.dart';
import 'package:mobileapp/data/database/local_payload_cipher.dart';
import 'package:mobileapp/data/history/assessment_history_repository.dart';
import 'package:mobileapp/data/questionnaire_repository.dart';
import 'package:mobileapp/engine/ai_interfaces.dart';
import 'package:mobileapp/model/assessment_person.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test(
    'Switching accounts isolates data and preserves the legacy owner database',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'breathcare_accounts_',
      );
      addTearDown(() async {
        await BreathCareDatabase.instance.close();
        BreathCareDatabase.resetSingleton();
        await directory.delete(recursive: true);
      });
      final original = BreathCareDatabase.instance;
      await original.initialize(customDirectoryPath: directory.path);
      final originalCare = CareScheduleRepository.instance;
      final originalProfile = await originalCare.getProfile();
      await originalCare.updateProfile(
        originalProfile.copyWith(displayName: 'Hồ sơ cũ'),
      );
      await AssessmentHistoryRepository.instance.saveAssessmentAsync(
        QuestionnaireRepository.createSampleResult().copyWith(
          id: 'legacy-result',
        ),
      );

      Future<void> select(String? id, {bool legacy = false}) =>
          BreathCareDatabase.selectAccount(
            id,
            usesLegacyData: legacy,
            customDirectoryPath: directory.path,
          );
      const ownerId = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
      const otherId = 'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
      await select(ownerId, legacy: true);
      expect(
        (await CareScheduleRepository.instance.getProfile()).displayName,
        'Hồ sơ cũ',
      );
      expect(
        (await AssessmentHistoryRepository.instance.loadSummaries()).single.id,
        'legacy-result',
      );
      final ownerCare = CareScheduleRepository.instance;
      final ownerHistory = AssessmentHistoryRepository.instance;
      await ownerHistory.reloadFromDatabase();
      await select(otherId);
      expect(
        (await CareScheduleRepository.instance.getProfile()).displayName,
        isNot('Hồ sơ cũ'),
      );
      expect(
        await AssessmentHistoryRepository.instance.loadSummaries(),
        isEmpty,
      );
      await expectLater(ownerCare.getProfile(), throwsStateError);
      expect(ownerHistory.getAllHistory().single.id, 'legacy-result');
      final otherCare = CareScheduleRepository.instance;
      await otherCare.updateProfile(
        (await otherCare.getProfile()).copyWith(displayName: 'Hồ sơ khác'),
      );
      await select(null);
      expect(BreathCareDatabase.instance.isOpen, isFalse);
      expect(CareScheduleRepository.instance.cachedProfile, isNull);
      expect(AssessmentHistoryRepository.instance.getAllHistory(), isEmpty);
      await select(otherId);
      expect(
        (await CareScheduleRepository.instance.getProfile()).displayName,
        'Hồ sơ khác',
      );
      await select(ownerId, legacy: true);
      expect(
        (await CareScheduleRepository.instance.getProfile()).displayName,
        'Hồ sơ cũ',
      );
    },
  );

  test(
    'v1 database upgrades and encrypts additional profile details',
    () async {
      sqfliteFfiInit();
      final temp = await Directory.systemTemp.createTemp('breathcare_profile_');
      addTearDown(() => temp.delete(recursive: true));
      final path = p.join(temp.path, 'old.db');
      final oldDb = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            for (final statement in BreathCareSchema.createStatementsV1) {
              await db.execute(statement);
            }
            await db.insert(
              BreathCareSchema.tableUserProfiles,
              const UserProfileRecord(
                id: BreathCareSchema.defaultProfileId,
                pseudonymCode: 'old-profile',
                displayName: 'Tên cũ',
                createdAt: 0,
                updatedAt: 0,
              ).toRow(),
            );
          },
        ),
      );
      await oldDb.close();

      final upgraded = await BreathCareDatabase.openAtPathStatic(path);
      addTearDown(upgraded.close);
      final repo = CareScheduleRepository.withDatabase(upgraded);
      final previous = await repo.getProfile();
      expect(previous.displayName, 'Tên cũ');
      expect(previous.age, isNull);
      await repo.updateProfile(
        previous.copyWith(
          age: 35,
          occupation: 'Giáo viên',
          address: 'Địa chỉ thử',
          phone: '0123456789',
          birthDate: '1990-01-02',
          contactEmail: 'contact@example.invalid',
          familyMembers: const [
            FamilyMember(
              id: 'relative',
              name: 'Tên thân nhân',
              relationship: 'Anh',
            ),
          ],
        ),
      );

      final restored = await repo.getProfile();
      expect(restored.age, 35);
      expect(restored.occupation, 'Giáo viên');
      expect(restored.address, 'Địa chỉ thử');
      expect(restored.phone, '0123456789');
      expect(restored.birthDate, '1990-01-02');
      expect(restored.contactEmail, 'contact@example.invalid');
      expect(restored.familyMembers.single.relationship, 'Anh');
      final rows = await (await upgraded.database).query(
        BreathCareSchema.tableUserProfiles,
      );
      expect(
        rows.single['encrypted_personal_details'],
        isNot(contains('0123456789')),
      );
      expect(
        rows.single['encrypted_personal_details'],
        isNot(contains('Tên thân nhân')),
      );
    },
  );

  test(
    'Dated appointments are stored once and can be moved or deleted',
    () async {
      final database = await BreathCareDatabase.openInMemory();
      addTearDown(database.close);
      final repository = CareScheduleRepository.withDatabase(database);
      final now = DateTime.now();
      final at = DateTime(now.year, now.month, now.day + 1, 9, 15);
      final appointment = await repository.saveAppointment(
        title: 'Tư vấn',
        at: at,
      );
      final saved = (await repository.getReminders()).singleWhere(
        (item) => item.isAppointment,
      );
      expect(saved.nextTriggerAt, at.millisecondsSinceEpoch);
      expect(saved.formattedTime, '09:15');
      expect(saved.scheduleSummary, contains('Hẹn ngày'));
      final later = at.add(const Duration(days: 2, hours: 4));
      final edited = await repository.saveAppointment(
        title: 'Chăm sóc',
        at: later,
        existing: appointment,
      );
      expect(edited.id, appointment.id);
      final appointments = (await repository.getReminders()).where(
        (item) => item.isAppointment,
      );
      expect(appointments.single.nextTriggerAt, later.millisecondsSinceEpoch);
      await repository.deleteReminder(appointment.id);
      expect(
        (await repository.getReminders()).where((item) => item.isAppointment),
        isEmpty,
      );
    },
  );

  test(
    'SQLite Test 1: Schema v1, Pragmas (FK + secure_delete) & Default Seeding',
    () async {
      final dbHelper = await BreathCareDatabase.openInMemory();
      addTearDown(dbHelper.close);

      final db = await dbHelper.database;

      // Kiểm tra đầy đủ 8 bảng trong sqlite_master
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
      );
      final tableNames = tables.map((r) => r['name'] as String).toSet();
      for (final expected in BreathCareSchema.allTables) {
        expect(
          tableNames.contains(expected),
          isTrue,
          reason: 'Thiếu bảng $expected',
        );
      }

      // Kiểm tra bật khóa ngoại và xóa an toàn
      final fk = await db.rawQuery('PRAGMA foreign_keys;');
      expect(fk.first.values.first, 1);

      final sd = await db.rawQuery('PRAGMA secure_delete;');
      expect(sd.first.values.first, 1);

      // Kiểm tra hồ sơ giả danh và 2 lịch nhắc mặc định
      final careRepo = CareScheduleRepository.withDatabase(dbHelper);
      final profile = await careRepo.getProfile();
      expect(profile.pseudonymCode, startsWith('BC-UID-'));
      expect(profile.targetBrushDurationSec, 120);

      final reminders = await careRepo.getReminders();
      expect(reminders.length, 2);
    },
  );

  test(
    'SQLite Test 2: Authenticated Local Cipher Round-Trip & Tamper Detection',
    () {
      final cipher = LocalPayloadCipher.ephemeral();
      const secretText = 'Phân tích FKG: Rêu dày cuống lưỡi + trào ngược GERD';

      final enc1 = cipher.encryptString(secretText);
      final enc2 = cipher.encryptString(secretText);

      expect(enc1.ciphertextBase64, isNot(equals(secretText)));
      expect(enc1.ivBase64, isNot(equals(enc2.ivBase64)));
      expect(cipher.decryptField(enc1), equals(secretText));
      expect(cipher.decryptField(enc2), equals(secretText));

      // Giả lập chỉnh sửa 1 byte trong ciphertext -> phải phát hiện sai HMAC
      final tamperedBytes = base64Decode(enc1.ciphertextBase64);
      tamperedBytes[0] ^= 0xFF;
      final tamperedField = EncryptedField(
        ciphertextBase64: base64Encode(tamperedBytes),
        ivBase64: enc1.ivBase64,
        macBase64: enc1.macBase64,
      );
      expect(
        () => cipher.decryptField(tamperedField),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test('SQLite Test 3: Persistent File-Backed Storage, Reopen & Cascade Delete', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'breathcare_sqlite_test_',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final dbPath = p.join(tempDir.path, BreathCareSchema.databaseName);
    final keyDir = p.join(tempDir.path, 'keystore');
    final cipher1 = await LocalPayloadCipher.openOrCreateInDirectory(keyDir);

    final dbHelper1 = await BreathCareDatabase.openAtPathStatic(
      dbPath,
      cipher: cipher1,
      keyDirectoryPath: keyDir,
    );
    final historyRepo1 = AssessmentHistoryRepository.withDatabase(dbHelper1);

    final questions = QuestionnaireRepository.loadQuestions();
    final answers = <String, Set<String>>{
      'Q_GI': <String>{'GI_1', 'GI_5'},
      'Q_ENT': <String>{'ENT_5'},
      'Q_METABOLIC': <String>{'MET_4'},
      'Q_DIET_ODOR': <String>{'DO_4'},
      'Q_BRUSH_FREQ': <String>{'BF_1'},
      'Q_EXTRA_TOOLS': <String>{'ET_5'},
      'Q_ODOR_TIME': <String>{'OT_2'},
      'Q_GUM_CONDITION': <String>{'GC_1'},
      'Q_DRY_MOUTH': <String>{'DM_YES'},
      'Q_SELF_RATE': <String>{'SR_2'},
    };
    final details = <String, String>{'Q_GI': 'Ợ chua nhiều sau bữa tối muộn'};

    final sampleRegions = QuestionnaireRepository.createSampleResult(level: 2)
        .tongueRegions;
    expect(sampleRegions.length, 6);

    final evaluated = FuzzyClinicalDiagnosticEngine()
        .evaluate(
          tongueRegions: sampleRegions,
          answers: answers,
          questions: questions,
        )
        .copyWith(id: 'BC-PERSIST-01');

    await historyRepo1.saveAssessmentAsync(
      evaluated,
      timestamp: 1730000000000,
      answers: answers,
      details: details,
      questions: questions,
    );
    await dbHelper1.close();

    // Mở lại cùng tệp SQLite và cùng khóa cục bộ -> kiểm tra bền vững hoàn toàn
    final cipher2 = await LocalPayloadCipher.openOrCreateInDirectory(keyDir);
    final dbHelper2 = await BreathCareDatabase.openAtPathStatic(
      dbPath,
      cipher: cipher2,
      keyDirectoryPath: keyDir,
    );
    addTearDown(dbHelper2.close);

    final historyRepo2 = AssessmentHistoryRepository.withDatabase(dbHelper2);
    final restoredList = await historyRepo2.reloadFromDatabase();
    expect(restoredList.length, 1);
    expect(restoredList.first.id, 'BC-PERSIST-01');
    expect(restoredList.first.fullResult.tongueRegions.length, 6);
    expect(restoredList.first.fullResult.treatmentAdviceSteps, isNotEmpty);

    final restoredAnswers = await historyRepo2.getAnswersForAssessment(
      'BC-PERSIST-01',
    );
    expect(restoredAnswers.length, 10);
    final giAnswer = restoredAnswers.firstWhere((a) => a.questionId == 'Q_GI');
    expect(giAnswer.detailText, 'Ợ chua nhiều sau bữa tối muộn');
    expect(giAnswer.clinicalTags, contains('GERD'));

    // Kiểm tra xóa 1 phiên -> cascade xóa sạch bảng con
    await historyRepo2.deleteAssessmentAsync('BC-PERSIST-01');
    final counts = await dbHelper2.getTableCounts();
    expect(counts[BreathCareSchema.tableAssessments], 0);
    expect(counts[BreathCareSchema.tableAssessmentTongueRegions], 0);
    expect(counts[BreathCareSchema.tableAssessmentCauses], 0);
    expect(counts[BreathCareSchema.tableAssessmentAnswers], 0);
  });

  test(
    'SQLite Test 4: Adaptive Reminder Scheduling from Clinical Risk Tags',
    () async {
      final dbHelper = await BreathCareDatabase.openInMemory();
      addTearDown(dbHelper.close);

      final historyRepo = AssessmentHistoryRepository.withDatabase(dbHelper);
      final careRepo = CareScheduleRepository.withDatabase(dbHelper);

      final questions = QuestionnaireRepository.loadQuestions();
      final highRiskAnswers = <String, Set<String>>{
        'Q_GI': <String>{'GI_1'},
        'Q_ENT': <String>{'ENT_1'},
        'Q_METABOLIC': <String>{'MET_4'},
        'Q_DIET_ODOR': <String>{'DO_3'},
        'Q_BRUSH_FREQ': <String>{'BF_1'},
        'Q_EXTRA_TOOLS': <String>{'ET_5'},
        'Q_ODOR_TIME': <String>{'OT_2'},
        'Q_GUM_CONDITION': <String>{'GC_1', 'GC_2'},
        'Q_DRY_MOUTH': <String>{'DM_YES'},
        'Q_SELF_RATE': <String>{'SR_2'},
      };
      final sampleRegions = QuestionnaireRepository.createSampleResult(level: 2)
          .tongueRegions;
      final evaluated = FuzzyClinicalDiagnosticEngine()
          .evaluate(
            tongueRegions: sampleRegions,
            answers: highRiskAnswers,
            questions: questions,
          )
          .copyWith(id: 'BC-RISK-01');

      await historyRepo.saveAssessmentAsync(
        evaluated,
        answers: highRiskAnswers,
        questions: questions,
      );

      final synced = await careRepo.syncRemindersFromAssessment(
        result: evaluated,
        answers: highRiskAnswers,
        questions: questions,
      );

      // Mục tiêu thời gian chải răng phải tự động tăng lên 180 giây (3 phút)
      final updatedProfile = await careRepo.getProfile();
      expect(updatedProfile.targetBrushDurationSec, 180);
      expect(updatedProfile.targetWaterMl, 2500);

      final reminderTypes = synced.map((r) => r.type).toSet();
      expect(reminderTypes, contains(CareReminderType.brushTeeth));
      expect(reminderTypes, contains(CareReminderType.tongueScrape));
      expect(reminderTypes, contains(CareReminderType.flossInterdental));
      expect(reminderTypes, contains(CareReminderType.hydration));
      expect(reminderTypes, contains(CareReminderType.gerdHabit));
      expect(reminderTypes, contains(CareReminderType.followUpAssessment));
      expect(reminderTypes, contains(CareReminderType.clinicVisit));

      final brushRem = synced.firstWhere(
        (r) => r.type == CareReminderType.brushTeeth,
      );
      expect(brushRem.targetDurationSec, 180);
      expect(brushRem.title, contains('3 phút'));
    },
  );

  test(
    'SQLite Test 5: Daily Activity Logging, Streak & Adherence Analytics',
    () async {
      final dbHelper = await BreathCareDatabase.openInMemory();
      addTearDown(dbHelper.close);

      final careRepo = CareScheduleRepository.withDatabase(dbHelper);
      final reminders = await careRepo.getReminders();
      final morningId = reminders.first.id;

      final now = DateTime(2026, 11, 25, 8, 0);
      await careRepo.logCareActivity(
        reminderId: morningId,
        activityType: CareReminderType.brushTeeth,
        durationSec: 180,
        completedAt: now,
      );
      await careRepo.logCareActivity(
        reminderId: morningId,
        activityType: CareReminderType.brushTeeth,
        durationSec: 160,
        completedAt: now.subtract(const Duration(days: 1)),
      );
      await careRepo.logCareActivity(
        reminderId: morningId,
        activityType: CareReminderType.brushTeeth,
        durationSec: 170,
        completedAt: now.subtract(const Duration(days: 2)),
      );

      final summary = await careRepo.calculateAdherenceSummary(now: now);
      expect(summary.currentStreakDays, 3);
      expect(summary.todayCompletedCount, 1);
      expect(summary.isReminderDoneToday(morningId), isTrue);
      expect(summary.averageBrushDurationSec, 170);
      expect(summary.weeklyAdherencePercent, greaterThan(0));
    },
  );

  test('SQLite Test 6: Clinical JSON Export & Secure Data Wipe', () async {
    final dbHelper = await BreathCareDatabase.openInMemory();
    addTearDown(dbHelper.close);

    final historyRepo = AssessmentHistoryRepository.withDatabase(dbHelper);
    final sample = QuestionnaireRepository.createSampleResult(level: 1)
        .copyWith(id: 'BC-EXP-01');
    await historyRepo.saveAssessmentAsync(sample);

    final exportedJson = await dbHelper.exportClinicalBundleJson();
    final decoded = jsonDecode(exportedJson) as Map<String, dynamic>;
    expect(decoded['schema_version'], BreathCareSchema.databaseVersion);
    final assessments = decoded['assessments'] as List<dynamic>;
    expect(assessments.length, 1);
    final firstRow = assessments.first as Map<String, dynamic>;
    expect(firstRow.containsKey('encrypted_payload'), isFalse);
    expect(firstRow['payload'], isNotNull);

    // Xóa sạch dữ liệu cá nhân theo quyền chủ thể dữ liệu
    await dbHelper.secureWipeAllData(reseedDefaults: true);
    final counts = await dbHelper.getTableCounts();
    expect(counts[BreathCareSchema.tableAssessments], 0);
    expect(counts[BreathCareSchema.tableCareActivityLogs], 0);
    expect(counts[BreathCareSchema.tableUserProfiles], 1);
    expect(counts[BreathCareSchema.tableCareReminders], 2);
  });
}
