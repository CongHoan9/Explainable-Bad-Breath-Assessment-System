import 'dart:convert';

import 'package:sqflite/sqflite.dart' as sqflite;

import '../../model/questionnaire_models.dart';
import '../history/assessment_history_models.dart';
import '../care_notification_service.dart';
import 'breath_care_database.dart';
import 'breath_care_schema.dart';
import 'care_tracking_models.dart';

/// =========================================================================
/// KHO LƯU TRỮ HỒ SƠ, LỊCH NHẮC NHỞ & THEO DÕI TUÂN THỦ CHĂM SÓC (SQLITE)
/// =========================================================================
/// Phục vụ trực tiếp yêu cầu:
/// - "database: cần có hệ thống lưu trữ và theo dõi tình trạng để lên lịch, tính năng"
/// - "tính năng: thêm tính năng nhắc nhở vd, tăng thời gian chải răng, v..."
/// - Đề cương Mục 17.4.2 & 17.6.3 (hồ sơ giả danh hóa, đồng ý quyền riêng tư, theo dõi sau điều trị).
class CareScheduleRepository {
  static final _instances = Expando<CareScheduleRepository>();

  static CareScheduleRepository get instance {
    final database = BreathCareDatabase.instance;
    return _instances[database] ??= CareScheduleRepository._(database);
  }

  final BreathCareDatabase _dbHelper;
  final bool _syncNotifications;

  CareScheduleRepository._(this._dbHelper) : _syncNotifications = true;

  /// Constructor phục vụ unit test với CSDL độc lập.
  CareScheduleRepository.withDatabase(this._dbHelper)
    : _syncNotifications = false;

  UserProfileRecord? _cachedProfile;
  List<CareReminder> _cachedReminders = <CareReminder>[];
  CareAdherenceSummary _cachedAdherence = const CareAdherenceSummary();

  UserProfileRecord? get cachedProfile => _cachedProfile;
  List<CareReminder> get cachedReminders =>
      List<CareReminder>.unmodifiable(_cachedReminders);
  CareAdherenceSummary get cachedAdherence => _cachedAdherence;

  /// Khởi tạo và đồng bộ bộ nhớ đệm từ SQLite.
  Future<void> initialize() async {
    await getProfile();
    await getReminders();
    await calculateAdherenceSummary();
  }

  /// Đọc hồ sơ người dùng hiện tại từ bảng `user_profiles`.
  Future<UserProfileRecord> getProfile({
    String profileId = BreathCareSchema.defaultProfileId,
  }) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      BreathCareSchema.tableUserProfiles,
      where: 'id = ?',
      whereArgs: <Object?>[profileId],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      final row = rows.first;
      final details = _dbHelper.cipher.decryptCompactOrNull(
        row['encrypted_personal_details'] as String?,
      );
      final record = UserProfileRecord.fromRow(
        row,
        personalDetails: details == null
            ? const {}
            : jsonDecode(details) as Map<String, dynamic>,
      );
      _cachedProfile = record;
      return record;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final created = UserProfileRecord(
      id: profileId,
      pseudonymCode: 'BC-UID-${(now % 900000) + 100000}',
      createdAt: now,
      updatedAt: now,
      consentUpdatedAt: now,
    );
    await db.insert(
      BreathCareSchema.tableUserProfiles,
      created.toRow(),
      conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
    );
    _cachedProfile = created;
    return created;
  }

  /// Cập nhật hồ sơ người dùng (dùng UPDATE thay vì INSERT OR REPLACE để không kích hoạt ON DELETE CASCADE).
  Future<UserProfileRecord> updateProfile(UserProfileRecord profile) async {
    final db = await _dbHelper.database;
    final updated = profile.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    final row = updated.toRow()
      ..['encrypted_personal_details'] = _dbHelper.cipher.encryptCompact(
        jsonEncode({
          'age': updated.age,
          'occupation': updated.occupation,
          'address': updated.address,
          'phone': updated.phone,
          'birthDate': updated.birthDate,
          'contactEmail': updated.contactEmail,
          'familyMembers': updated.familyMembers
              .map((member) => member.toJson())
              .toList(),
        }),
      );
    final affected = await db.update(
      BreathCareSchema.tableUserProfiles,
      row,
      where: 'id = ?',
      whereArgs: <Object?>[updated.id],
    );
    if (affected == 0) {
      await db.insert(
        BreathCareSchema.tableUserProfiles,
        row,
        conflictAlgorithm: sqflite.ConflictAlgorithm.abort,
      );
    }
    _cachedProfile = updated;
    await _dbHelper.recordAuditEvent(
      'PROFILE_UPDATED',
      details:
          'Cập nhật hồ sơ (brushTarget=${updated.targetBrushDurationSec}s, leftHanded=${updated.isLeftHanded}, researchShare=${updated.consentResearchShare}).',
    );
    return updated;
  }

  /// Cập nhật mục tiêu thời gian chải răng và đồng bộ sang nhắc nhở chải răng.
  Future<UserProfileRecord> updateTargetBrushDuration(int durationSec) async {
    final clamped = durationSec.clamp(60, 300);
    final profile = await getProfile();
    final updated = await updateProfile(
      profile.copyWith(targetBrushDurationSec: clamped),
    );

    final db = await _dbHelper.database;
    final reminders = await getReminders();
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final rem in reminders) {
      if (rem.type == CareReminderType.brushTeeth) {
        final minsLabel = _formatDurationLabel(clamped);
        final upgraded = rem.copyWith(
          targetDurationSec: clamped,
          title: clamped >= 150
              ? 'Chải răng kỹ ($minsLabel) & chải lưỡi'
              : 'Chải răng & chải lưỡi buổi sáng',
          description:
              'Mục tiêu $minsLabel mỗi lần chải theo kỹ thuật Bass cải tiến, kết hợp chải lưỡi 3 đợt.',
          updatedAt: now,
        );
        await db.update(
          BreathCareSchema.tableCareReminders,
          upgraded.toRow(),
          where: 'id = ?',
          whereArgs: <Object?>[rem.id],
        );
      }
    }
    await getReminders();
    return updated;
  }

  /// Lấy toàn bộ danh sách nhắc nhở đã lưu trong SQLite.
  Future<List<CareReminder>> getReminders({
    String profileId = BreathCareSchema.defaultProfileId,
    bool onlyEnabled = false,
  }) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      BreathCareSchema.tableCareReminders,
      where: onlyEnabled
          ? 'profile_id = ? AND is_enabled = 1'
          : 'profile_id = ?',
      whereArgs: <Object?>[profileId],
      orderBy: 'priority DESC, hour ASC, minute ASC',
    );
    final list = rows.map(CareReminder.fromRow).toList();
    if (!onlyEnabled) {
      _cachedReminders = list;
      if (_syncNotifications) {
        await CareNotificationService.sync(
          list,
          accountStorageId: _dbHelper.accountStorageId,
        );
      }
    }
    return list;
  }

  /// Thêm mới hoặc cập nhật một nhắc nhở trong SQLite (UPDATE-first để giữ nguyên FK trong `care_activity_logs`).
  Future<CareReminder> upsertReminder(CareReminder reminder) async {
    final db = await _dbHelper.database;
    final updated = reminder.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    final row = updated.toRow();
    final affected = await db.update(
      BreathCareSchema.tableCareReminders,
      row,
      where: 'id = ?',
      whereArgs: <Object?>[updated.id],
    );
    if (affected == 0) {
      await db.insert(BreathCareSchema.tableCareReminders, row);
    }
    await getReminders(profileId: reminder.profileId);
    await calculateAdherenceSummary(profileId: reminder.profileId);
    return updated;
  }

  /// Tạo nhắc nhở tùy chỉnh mới từ người dùng.
  Future<CareReminder> addCustomReminder({
    required CareReminderType type,
    required String title,
    required String description,
    required int hour,
    required int minute,
    int? targetDurationSec,
    int intervalDays = 1,
    int priority = 2,
    String profileId = BreathCareSchema.defaultProfileId,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final nextTrigger = intervalDays > 1
        ? DateTime.now()
              .add(Duration(days: intervalDays))
              .millisecondsSinceEpoch
        : _computeNextDailyTrigger(hour, minute);
    final reminder = CareReminder(
      id: 'rem_user_$now',
      profileId: profileId,
      type: type,
      title: title.trim(),
      description: description.trim(),
      hour: hour.clamp(0, 23),
      minute: minute.clamp(0, 59),
      targetDurationSec: targetDurationSec,
      intervalDays: intervalDays,
      nextTriggerAt: nextTrigger,
      isEnabled: true,
      isAutoGenerated: false,
      priority: priority,
      createdAt: now,
      updatedAt: now,
    );
    return upsertReminder(reminder);
  }

  Future<CareReminder> saveAppointment({
    required String title,
    required DateTime at,
    CareReminder? existing,
  }) {
    final now = DateTime.now();
    if (title.trim().isEmpty || !at.isAfter(now)) {
      throw const FormatException(
        'An appointment needs a title and a future time.',
      );
    }
    if (existing != null && !existing.isAppointment) {
      throw ArgumentError('Only a one-time appointment can be edited here.');
    }
    return upsertReminder(
      CareReminder(
        id: existing?.id ?? 'rem_calendar_${now.microsecondsSinceEpoch}',
        profileId: existing?.profileId ?? BreathCareSchema.defaultProfileId,
        type: CareReminderType.custom,
        title: title.trim(),
        description: 'Đã đến giờ tư vấn hoặc chăm sóc bạn đã đánh dấu.',
        hour: at.hour,
        minute: at.minute,
        intervalDays: 0,
        nextTriggerAt: at.millisecondsSinceEpoch,
        priority: 2,
        createdAt: existing?.createdAt ?? now.millisecondsSinceEpoch,
        updatedAt: now.millisecondsSinceEpoch,
      ),
    );
  }

  /// Bật/tắt một nhắc nhở trong SQLite.
  Future<void> toggleReminder(String reminderId, bool enabled) async {
    final db = await _dbHelper.database;
    await db.update(
      BreathCareSchema.tableCareReminders,
      <String, Object?>{
        'is_enabled': enabled ? 1 : 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: <Object?>[reminderId],
    );
    await getReminders();
    await calculateAdherenceSummary();
  }

  /// Chỉnh giờ hoặc thời lượng mục tiêu của một nhắc nhở.
  Future<void> updateReminderSchedule(
    String reminderId, {
    int? hour,
    int? minute,
    int? targetDurationSec,
    String? title,
    String? description,
  }) async {
    final db = await _dbHelper.database;
    final updates = <String, Object?>{
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    };
    if (hour != null) updates['hour'] = hour.clamp(0, 23);
    if (minute != null) updates['minute'] = minute.clamp(0, 59);
    if (targetDurationSec != null) {
      updates['target_duration_sec'] = targetDurationSec.clamp(30, 600);
    }
    if (title != null) updates['title'] = title;
    if (description != null) updates['description'] = description;

    await db.update(
      BreathCareSchema.tableCareReminders,
      updates,
      where: 'id = ?',
      whereArgs: <Object?>[reminderId],
    );
    await getReminders();
  }

  /// Xóa nhắc nhở khỏi SQLite.
  Future<void> deleteReminder(String reminderId) async {
    final db = await _dbHelper.database;
    await db.delete(
      BreathCareSchema.tableCareReminders,
      where: 'id = ?',
      whereArgs: <Object?>[reminderId],
    );
    await getReminders();
    await calculateAdherenceSummary();
  }

  /// Ghi nhận một lần thực hiện chăm sóc hằng ngày (chải răng, chải lưỡi, uống nước...).
  Future<CareActivityLog> logCareActivity({
    String? reminderId,
    required CareReminderType activityType,
    int? durationSec,
    String status = 'COMPLETED',
    String? note,
    DateTime? completedAt,
    String profileId = BreathCareSchema.defaultProfileId,
  }) async {
    final db = await _dbHelper.database;
    final dt = completedAt ?? DateTime.now();
    final log = CareActivityLog(
      profileId: profileId,
      reminderId: reminderId,
      activityType: activityType,
      completedAt: dt.millisecondsSinceEpoch,
      dateKey: CareActivityLog.formatDateKey(dt),
      durationSec: durationSec,
      status: status,
      note: note,
    );
    final id = await db.insert(
      BreathCareSchema.tableCareActivityLogs,
      log.toRow(),
    );
    await calculateAdherenceSummary(profileId: profileId, now: dt);
    return CareActivityLog(
      id: id,
      profileId: log.profileId,
      reminderId: log.reminderId,
      activityType: log.activityType,
      completedAt: log.completedAt,
      dateKey: log.dateKey,
      durationSec: log.durationSec,
      status: log.status,
      note: log.note,
    );
  }

  /// Lấy danh sách nhật ký hoạt động gần đây.
  Future<List<CareActivityLog>> getRecentActivityLogs({
    int limit = 30,
    String profileId = BreathCareSchema.defaultProfileId,
  }) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      BreathCareSchema.tableCareActivityLogs,
      where: 'profile_id = ?',
      whereArgs: <Object?>[profileId],
      orderBy: 'completed_at DESC',
      limit: limit,
    );
    return rows.map(CareActivityLog.fromRow).toList();
  }

  /// Tính toán chỉ số tuân thủ hôm nay, chuỗi ngày (streak), và thời lượng chải trung bình.
  Future<CareAdherenceSummary> calculateAdherenceSummary({
    String profileId = BreathCareSchema.defaultProfileId,
    DateTime? now,
  }) async {
    final db = await _dbHelper.database;
    final current = now ?? DateTime.now();
    final todayKey = CareActivityLog.formatDateKey(current);

    final reminders = await getReminders(profileId: profileId);
    final activeDaily = reminders
        .where((r) => r.isEnabled && r.intervalDays == 1)
        .toList();

    final todayLogs = await db.query(
      BreathCareSchema.tableCareActivityLogs,
      where: 'profile_id = ? AND date_key = ? AND status = ?',
      whereArgs: <Object?>[profileId, todayKey, 'COMPLETED'],
    );

    final completedIdsToday = <String>{};
    for (final row in todayLogs) {
      final remId = row['reminder_id'] as String?;
      if (remId != null && remId.isNotEmpty) {
        completedIdsToday.add(remId);
      }
    }

    final sevenDaysAgo = current.subtract(const Duration(days: 6));
    final sevenDaysAgoKey = CareActivityLog.formatDateKey(sevenDaysAgo);

    final last7DaysRows = await db.query(
      BreathCareSchema.tableCareActivityLogs,
      where: 'profile_id = ? AND date_key >= ? AND status = ?',
      whereArgs: <Object?>[profileId, sevenDaysAgoKey, 'COMPLETED'],
      orderBy: 'date_key DESC',
    );

    // Tính chuỗi ngày liên tiếp có thực hiện chăm sóc
    final distinctDatesRows = await db.rawQuery(
      '''
      SELECT DISTINCT date_key
      FROM ${BreathCareSchema.tableCareActivityLogs}
      WHERE profile_id = ? AND status = 'COMPLETED'
      ORDER BY date_key DESC
      LIMIT 60
      ''',
      <Object?>[profileId],
    );
    final completedDates = distinctDatesRows
        .map((r) => r['date_key'] as String)
        .toSet();

    var streak = 0;
    var cursor = DateTime(current.year, current.month, current.day);
    if (!completedDates.contains(CareActivityLog.formatDateKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    while (completedDates.contains(CareActivityLog.formatDateKey(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    // Thời gian chải răng trung bình 7 ngày
    var brushDurationSum = 0;
    var brushCount = 0;
    for (final row in last7DaysRows) {
      final type = row['activity_type'] as String?;
      final dur = row['duration_sec'] as int?;
      if (type == CareReminderType.brushTeeth.code && dur != null && dur > 0) {
        brushDurationSum += dur;
        brushCount++;
      }
    }

    final expected7DaySessions = activeDaily.isEmpty
        ? 7
        : activeDaily.length * 7;
    final adherencePct = expected7DaySessions > 0
        ? ((last7DaysRows.length / expected7DaySessions) * 100.0).clamp(
            0.0,
            100.0,
          )
        : 0.0;

    // Tìm mốc tái đánh giá kế tiếp
    int? nextRecheck;
    for (final rem in reminders) {
      if (rem.isEnabled &&
          rem.type == CareReminderType.followUpAssessment &&
          rem.nextTriggerAt != null) {
        nextRecheck = rem.nextTriggerAt;
        break;
      }
    }

    final summary = CareAdherenceSummary(
      todayCompletedCount: completedIdsToday.length,
      todayTotalDailyReminders: activeDaily.length,
      completedReminderIdsToday: completedIdsToday,
      currentStreakDays: streak,
      weeklyAdherencePercent: adherencePct,
      totalSessionsLast7Days: last7DaysRows.length,
      averageBrushDurationSec: brushCount > 0
          ? (brushDurationSum / brushCount).round()
          : null,
      nextRecheckTimestamp: nextRecheck,
    );
    _cachedAdherence = summary;
    return summary;
  }

  /// =========================================================================
  /// ĐỘNG CƠ LÊN LỊCH NHẮC NHỞ THÍCH ỨNG THEO TÌNH TRẠNG LÂM SÀNG (SQLITE)
  /// =========================================================================
  /// Phân tích kết quả đánh giá AI + đáp án bảng hỏi + tiến triển lịch sử
  /// để tự động thiết lập/nâng cấp các nhắc nhở cá nhân hóa (vd: tăng thời gian
  /// chải răng lên 3 phút, thêm nhắc uống nước, chải lưỡi, kiểm soát trào ngược,
  /// và đặt lịch tái đánh giá / khám chuyên khoa).
  Future<List<CareReminder>> syncRemindersFromAssessment({
    required FullAssessmentResult result,
    Map<String, Set<String>> answers = const <String, Set<String>>{},
    List<Question> questions = const <Question>[],
    AssessmentProgressTrend? progressTrend,
    String profileId = BreathCareSchema.defaultProfileId,
  }) async {
    final db = await _dbHelper.database;
    final nowDt = DateTime.now();
    final now = nowDt.millisecondsSinceEpoch;
    final profile = await getProfile(profileId: profileId);

    // 1. Trích xuất tập nhãn lâm sàng từ câu trả lời
    final selectedTags = <String>{};
    for (final q in questions) {
      final picked = answers[q.id];
      if (picked == null || picked.isEmpty) continue;
      for (final opt in q.luachon) {
        if (picked.contains(opt.id) && opt.clinicalTag.isNotEmpty) {
          selectedTags.add(opt.clinicalTag);
        }
      }
    }

    var backCoatingSum = 0;
    for (final r in result.tongueRegions) {
      if (r.isBackRegion) {
        backCoatingSum += r.coatingThicknessLevel;
      }
    }

    final hasLowBrush =
        selectedTags.contains('LOW_BRUSH') || selectedTags.contains('NO_BRUSH');
    final hasGumRisk =
        selectedTags.contains('GINGIVITIS') ||
        selectedTags.contains('PERIODONTITIS');
    final hasDryMouth = selectedTags.contains('XEROSTOMIA');
    final hasGerd =
        selectedTags.contains('GERD') || selectedTags.contains('HP');
    final hasSinus =
        selectedTags.contains('SINUS') ||
        selectedTags.contains('TONSIL') ||
        selectedTags.contains('POST_NASAL');
    final hasTongueTool = selectedTags.contains('TONGUE_CLEAN');
    final hasFlossTool =
        selectedTags.contains('FLOSS') || selectedTags.contains('WATER_FLOSS');
    final hasNoExtraTools = selectedTags.contains('NO_EXTRA_TOOLS');
    final isStagnantOrWorsening =
        progressTrend != null &&
        progressTrend.totalAssessments >= 2 &&
        !progressTrend.isImproving &&
        result.severityLevel >= 1;

    // 2. Xác định mục tiêu thời gian chải răng cá thể hóa (120s -> 150s -> 180s)
    int recommendedBrushSec = 120;
    if (hasLowBrush ||
        hasGumRisk ||
        result.severityLevel >= 2 ||
        isStagnantOrWorsening) {
      recommendedBrushSec = 180; // Tăng lên 3 phút
    } else if (result.severityLevel == 1 || backCoatingSum >= 4) {
      recommendedBrushSec = 150; // Tăng lên 2 phút 30 giây
    }

    final targetWaterMl = hasDryMouth ? 2500 : 2000;
    if (profile.targetBrushDurationSec != recommendedBrushSec ||
        profile.targetWaterMl != targetWaterMl) {
      await updateProfile(
        profile.copyWith(
          targetBrushDurationSec: recommendedBrushSec,
          targetWaterMl: targetWaterMl,
        ),
      );
    }

    final generated = <CareReminder>[];
    final brushLabel = _formatDurationLabel(recommendedBrushSec);

    // 3. Nâng cấp nhắc chải răng buổi sáng (tăng thời gian chải răng)
    generated.add(
      CareReminder(
        id: 'rem_morning_brush_tongue',
        profileId: profileId,
        sourceAssessmentId: result.id,
        type: CareReminderType.brushTeeth,
        title: recommendedBrushSec > 120
            ? 'Tăng thời gian chải răng lên $brushLabel (Sáng)'
            : 'Chải răng & chải lưỡi buổi sáng ($brushLabel)',
        description: hasLowBrush || hasGumRisk
            ? 'Dành $brushLabel để chải răng bằng bàn chải lông mềm và chải nhẹ dọc viền nướu.'
            : 'Chải răng đủ $brushLabel và chải nhẹ 3 đợt từ cuống ra đầu lưỡi sau khi ngủ dậy.',
        hour: 7,
        minute: 0,
        targetDurationSec: recommendedBrushSec,
        intervalDays: 1,
        nextTriggerAt: _computeNextDailyTrigger(7, 0),
        isEnabled: true,
        isAutoGenerated: true,
        priority: recommendedBrushSec >= 180 ? 3 : 2,
        createdAt: now,
        updatedAt: now,
      ),
    );

    // 4. Nhắc chải răng & chải lưỡi buổi tối
    generated.add(
      CareReminder(
        id: 'rem_evening_hygiene',
        profileId: profileId,
        sourceAssessmentId: result.id,
        type: CareReminderType.tongueScrape,
        title: !hasTongueTool || backCoatingSum >= 4
            ? 'Chải lưỡi 3 đợt chuyên sâu buổi tối'
            : 'Vệ sinh răng & chải lưỡi buổi tối ($brushLabel)',
        description: backCoatingSum >= 4
            ? 'Rêu tập trung ở 1/3 sau cuống lưỡi. Thực hiện chải từ trong ra ngoài nhẹ nhàng (nghiêng 45°) trước khi ngủ.'
            : 'Chải răng $brushLabel và súc miệng sạch trước khi đi ngủ.',
        hour: 21,
        minute: 30,
        targetDurationSec: recommendedBrushSec,
        intervalDays: 1,
        nextTriggerAt: _computeNextDailyTrigger(21, 30),
        isEnabled: true,
        isAutoGenerated: true,
        priority: backCoatingSum >= 4 ? 3 : 2,
        createdAt: now,
        updatedAt: now,
      ),
    );

    // 5. Nhắc làm sạch kẽ răng nếu có nguy cơ nướu hoặc chưa dùng chỉ nha khoa
    if (hasGumRisk ||
        hasNoExtraTools ||
        (!hasFlossTool && result.severityLevel >= 1)) {
      generated.add(
        CareReminder(
          id: 'rem_auto_floss_evening',
          profileId: profileId,
          sourceAssessmentId: result.id,
          type: CareReminderType.flossInterdental,
          title: 'Làm sạch kẽ răng bằng chỉ nha khoa / tăm nước',
          description: 'Loại bỏ thức ăn giắt ở kẽ răng hàm trước khi chải răng tối để giảm ổ vi khuẩn nha chu.',
          hour: 21,
          minute: 20,
          targetDurationSec: 90,
          intervalDays: 1,
          nextTriggerAt: _computeNextDailyTrigger(21, 20),
          isEnabled: true,
          isAutoGenerated: true,
          priority: hasGumRisk ? 3 : 2,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    // 6. Nhắc uống nước nếu khô miệng
    if (hasDryMouth) {
      generated.add(
        CareReminder(
          id: 'rem_auto_hydration',
          profileId: profileId,
          sourceAssessmentId: result.id,
          type: CareReminderType.hydration,
          title: 'Uống nước giữ ẩm khoang miệng (2,5L/ngày)',
          description: 'Tình trạng khô miệng làm tăng nhanh vi khuẩn kỵ khí. Uống từng ngụm nước lọc đều trong ngày.',
          hour: 14,
          minute: 30,
          intervalDays: 1,
          nextTriggerAt: _computeNextDailyTrigger(14, 30),
          isEnabled: true,
          isAutoGenerated: true,
          priority: 2,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    // 7. Nhắc thói quen chống trào ngược nếu có GERD / HP
    if (hasGerd) {
      generated.add(
        CareReminder(
          id: 'rem_auto_gerd_habit',
          profileId: profileId,
          sourceAssessmentId: result.id,
          type: CareReminderType.gerdHabit,
          title: 'Hạn chế ăn đêm (cách giờ ngủ 2–3 giờ)',
          description: 'Tránh ăn no, đồ cay chua hoặc nằm ngay sau ăn để hạn chế trào ngược dịch vị gây mùi buổi sáng.',
          hour: 19,
          minute: 30,
          intervalDays: 1,
          nextTriggerAt: _computeNextDailyTrigger(19, 30),
          isEnabled: true,
          isAutoGenerated: true,
          priority: 2,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    // 8. Nhắc lịch tái đánh giá AI để theo dõi cải thiện
    final recheckDays = result.nextRecheckDays.clamp(1, 30);
    final recheckAt = nowDt
        .add(Duration(days: recheckDays))
        .millisecondsSinceEpoch;
    generated.add(
      CareReminder(
        id: 'rem_auto_follow_up',
        profileId: profileId,
        sourceAssessmentId: result.id,
        type: CareReminderType.followUpAssessment,
        title: 'Đánh giá lại hơi thở sau $recheckDays ngày',
        description: 'Chụp ảnh lưỡi và trả lời lại bảng hỏi để so sánh với kết quả trước.',
        hour: 8,
        minute: 30,
        intervalDays: recheckDays,
        nextTriggerAt: recheckAt,
        isEnabled: true,
        isAutoGenerated: true,
        priority: result.severityLevel >= 2 ? 3 : 2,
        createdAt: now,
        updatedAt: now,
      ),
    );

    // 9. Nhắc đặt lịch khám chuyên khoa khi có cảnh báo đỏ hoặc mức độ trung bình/nặng/ngoài khoang miệng
    if (result.hasRedFlag ||
        result.recommendedSpecialty == RecommendedSpecialty.dentalRhm.code ||
        result.severityLevel >= 2 ||
        hasGumRisk ||
        hasSinus ||
        hasGerd) {
      final spec = RecommendedSpecialty.fromCode(result.recommendedSpecialty);
      final visitDays = result.hasRedFlag ? 1 : 3;
      generated.add(
        CareReminder(
          id: 'rem_auto_clinic_visit',
          profileId: profileId,
          sourceAssessmentId: result.id,
          type: CareReminderType.clinicVisit,
          title: result.hasRedFlag
              ? 'Cần khám sớm · ${spec.displayName}'
              : 'Đặt lịch khám ${spec.displayName}',
          description: result.hasRedFlag
              ? 'Hãy sắp xếp khám trực tiếp sớm. Mang theo kết quả đánh giá để bác sĩ tham khảo.'
              : 'Khuyến nghị thăm khám trực tiếp tại ${spec.displayName} để kiểm tra chuyên sâu nguyên nhân.',
          hour: 9,
          minute: 0,
          intervalDays: visitDays,
          nextTriggerAt: nowDt
              .add(Duration(days: visitDays))
              .millisecondsSinceEpoch,
          isEnabled: true,
          isAutoGenerated: true,
          priority: 3,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    await db.transaction((txn) async {
      for (final rem in generated) {
        final row = rem.toRow();
        final affected = await txn.update(
          BreathCareSchema.tableCareReminders,
          row,
          where: 'id = ?',
          whereArgs: <Object?>[rem.id],
        );
        if (affected == 0) {
          await txn.insert(BreathCareSchema.tableCareReminders, row);
        }
      }
    });

    await _dbHelper.recordAuditEvent(
      'REMINDER_GENERATED',
      details:
          'Tự động đồng bộ ${generated.length} lịch nhắc từ phiên ${result.id} (brushTarget=${recommendedBrushSec}s, recheck=${recheckDays}d).',
    );

    await getReminders(profileId: profileId);
    await calculateAdherenceSummary(profileId: profileId);
    return generated;
  }

  static int _computeNextDailyTrigger(int hour, int minute) {
    final now = DateTime.now();
    var target = DateTime(now.year, now.month, now.day, hour, minute);
    if (!target.isAfter(now)) {
      target = target.add(const Duration(days: 1));
    }
    return target.millisecondsSinceEpoch;
  }

  static String _formatDurationLabel(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    if (s == 0) return '$m phút';
    return '$m phút $s giây';
  }
}
