import 'dart:convert';

import '../../model/nguoi_duoc_danh_gia.dart';

/// Loại nhắc nhở chăm sóc sức khỏe răng miệng & theo dõi lâm sàng.
enum CareReminderType {
  brushTeeth('BRUSH_TEETH', 'Chải răng'),
  tongueScrape('TONGUE_SCRAPE', 'Chải lưỡi'),
  flossInterdental('FLOSS_INTERDENTAL', 'Làm sạch kẽ răng'),
  hydration('HYDRATION', 'Uống nước'),
  gerdHabit('GERD_HABIT', 'Kiểm soát trào ngược'),
  followUpAssessment('FOLLOW_UP_ASSESSMENT', 'Tái đánh giá AI'),
  clinicVisit('CLINIC_VISIT', 'Khám chuyên khoa'),
  custom('CUSTOM', 'Tùy chỉnh');

  final String code;
  final String label;
  const CareReminderType(this.code, this.label);

  static CareReminderType fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return CareReminderType.custom;
  }
}

/// Chuyên khoa khuyến nghị chuyển khám theo Đề cương Mục 13.1 & 17.3.5.
enum RecommendedSpecialty {
  selfCare('SELF_CARE', 'Tự chăm sóc tại nhà'),
  pseudoHalitosisReassurance('PSEUDO_REASSURANCE', 'Tư vấn trấn an & Theo dõi'),
  dentalRhm('DENTAL_RHM', 'Chuyên khoa Răng – Hàm – Mặt'),
  ent('ENT', 'Chuyên khoa Tai – Mũi – Họng'),
  gastro('GI', 'Chuyên khoa Tiêu hóa'),
  generalUrgent('GENERAL_URGENT', 'Khám Nội khoa / Bệnh viện Đa khoa sớm');

  final String code;
  final String displayName;
  const RecommendedSpecialty(this.code, this.displayName);

  static RecommendedSpecialty fromCode(String? code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return RecommendedSpecialty.selfCare;
  }
}

/// Hồ sơ người dùng giả danh hóa lưu trong bảng `user_profiles`.
class UserProfileRecord {
  final String id;
  final String pseudonymCode;
  final String displayName;
  final String ageGroup;
  final String gender;
  final int? age;
  final String occupation;
  final String address;
  final String phone;
  final String birthDate;
  final String contactEmail;
  final List<FamilyMember> familyMembers;
  final bool isLeftHanded;
  final int targetBrushDurationSec;
  final int targetTongueCleanPerDay;
  final int targetWaterMl;
  final bool consentAiScreening;
  final bool consentLocalStorage;
  final bool consentResearchShare;
  final int? consentUpdatedAt;
  final int createdAt;
  final int updatedAt;

  const UserProfileRecord({
    required this.id,
    required this.pseudonymCode,
    this.displayName = 'Thành viên BreathCare',
    this.ageGroup = '18-34',
    this.gender = 'unspecified',
    this.age,
    this.occupation = '',
    this.address = '',
    this.phone = '',
    this.birthDate = '',
    this.contactEmail = '',
    this.familyMembers = const [],
    this.isLeftHanded = false,
    this.targetBrushDurationSec = 120,
    this.targetTongueCleanPerDay = 2,
    this.targetWaterMl = 2000,
    this.consentAiScreening = true,
    this.consentLocalStorage = true,
    this.consentResearchShare = false,
    this.consentUpdatedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  String get formattedBrushDuration {
    final mins = targetBrushDurationSec ~/ 60;
    final secs = targetBrushDurationSec % 60;
    if (secs == 0) return '$mins phút';
    return '$mins phút $secs giây';
  }

  int? get currentAge {
    final birthday = DateTime.tryParse(birthDate);
    if (birthday == null) return age;
    final now = DateTime.now();
    final birthdayThisYear = DateTime(now.year, birthday.month, birthday.day);
    return now.year - birthday.year - (now.isBefore(birthdayThisYear) ? 1 : 0);
  }

  UserProfileRecord copyWith({
    String? pseudonymCode,
    String? displayName,
    String? ageGroup,
    String? gender,
    int? age,
    String? occupation,
    String? address,
    String? phone,
    String? birthDate,
    String? contactEmail,
    List<FamilyMember>? familyMembers,
    bool? isLeftHanded,
    int? targetBrushDurationSec,
    int? targetTongueCleanPerDay,
    int? targetWaterMl,
    bool? consentAiScreening,
    bool? consentLocalStorage,
    bool? consentResearchShare,
    int? consentUpdatedAt,
    int? updatedAt,
  }) {
    return UserProfileRecord(
      id: id,
      pseudonymCode: pseudonymCode ?? this.pseudonymCode,
      displayName: displayName ?? this.displayName,
      ageGroup: ageGroup ?? this.ageGroup,
      gender: gender ?? this.gender,
      age: age ?? this.age,
      occupation: occupation ?? this.occupation,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      birthDate: birthDate ?? this.birthDate,
      contactEmail: contactEmail ?? this.contactEmail,
      familyMembers: familyMembers ?? this.familyMembers,
      isLeftHanded: isLeftHanded ?? this.isLeftHanded,
      targetBrushDurationSec:
          targetBrushDurationSec ?? this.targetBrushDurationSec,
      targetTongueCleanPerDay:
          targetTongueCleanPerDay ?? this.targetTongueCleanPerDay,
      targetWaterMl: targetWaterMl ?? this.targetWaterMl,
      consentAiScreening: consentAiScreening ?? this.consentAiScreening,
      consentLocalStorage: consentLocalStorage ?? this.consentLocalStorage,
      consentResearchShare: consentResearchShare ?? this.consentResearchShare,
      consentUpdatedAt: consentUpdatedAt ?? this.consentUpdatedAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toRow() => <String, Object?>{
    'id': id,
    'pseudonym_code': pseudonymCode,
    'display_name': displayName,
    'age_group': ageGroup,
    'gender': gender,
    'is_left_handed': isLeftHanded ? 1 : 0,
    'target_brush_duration_sec': targetBrushDurationSec,
    'target_tongue_clean_per_day': targetTongueCleanPerDay,
    'target_water_ml': targetWaterMl,
    'consent_ai_screening': consentAiScreening ? 1 : 0,
    'consent_local_storage': consentLocalStorage ? 1 : 0,
    'consent_research_share': consentResearchShare ? 1 : 0,
    'consent_updated_at': consentUpdatedAt,
    'created_at': createdAt,
    'updated_at': updatedAt,
  };

  factory UserProfileRecord.fromRow(
    Map<String, Object?> row, {
    Map<String, dynamic> personalDetails = const {},
  }) {
    return UserProfileRecord(
      id: row['id'] as String,
      pseudonymCode: row['pseudonym_code'] as String,
      displayName: (row['display_name'] as String?) ?? 'Thành viên BreathCare',
      ageGroup: (row['age_group'] as String?) ?? '18-34',
      gender: (row['gender'] as String?) ?? 'unspecified',
      age: personalDetails['age'] as int?,
      occupation: personalDetails['occupation'] as String? ?? '',
      address: personalDetails['address'] as String? ?? '',
      phone: personalDetails['phone'] as String? ?? '',
      birthDate: personalDetails['birthDate'] as String? ?? '',
      contactEmail: personalDetails['contactEmail'] as String? ?? '',
      familyMembers: List.unmodifiable(
        ((personalDetails['familyMembers'] as List?) ?? const [])
            .map(FamilyMember.fromJson)
            .whereType<FamilyMember>(),
      ),
      isLeftHanded: ((row['is_left_handed'] as int?) ?? 0) == 1,
      targetBrushDurationSec: (row['target_brush_duration_sec'] as int?) ?? 120,
      targetTongueCleanPerDay:
          (row['target_tongue_clean_per_day'] as int?) ?? 2,
      targetWaterMl: (row['target_water_ml'] as int?) ?? 2000,
      consentAiScreening: ((row['consent_ai_screening'] as int?) ?? 1) == 1,
      consentLocalStorage: ((row['consent_local_storage'] as int?) ?? 1) == 1,
      consentResearchShare: ((row['consent_research_share'] as int?) ?? 0) == 1,
      consentUpdatedAt: row['consent_updated_at'] as int?,
      createdAt: (row['created_at'] as int?) ?? 0,
      updatedAt: (row['updated_at'] as int?) ?? 0,
    );
  }
}

/// Một mục nhắc nhở chăm sóc / theo dõi lưu trong bảng `care_reminders`.
class CareReminder {
  final String id;
  final String profileId;
  final String? sourceAssessmentId;
  final CareReminderType type;
  final String title;
  final String description;
  final int hour;
  final int minute;
  final List<int> daysOfWeek;
  final int? targetDurationSec;
  final int intervalDays;
  final int? nextTriggerAt;
  final bool isEnabled;
  final bool isAutoGenerated;
  final int priority;
  final int createdAt;
  final int updatedAt;

  const CareReminder({
    required this.id,
    required this.profileId,
    this.sourceAssessmentId,
    required this.type,
    required this.title,
    required this.description,
    required this.hour,
    required this.minute,
    this.daysOfWeek = const <int>[1, 2, 3, 4, 5, 6, 7],
    this.targetDurationSec,
    this.intervalDays = 1,
    this.nextTriggerAt,
    this.isEnabled = true,
    this.isAutoGenerated = false,
    this.priority = 1,
    required this.createdAt,
    required this.updatedAt,
  });

  String get formattedTime =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// Chu kỳ bằng 0 biểu thị lịch hẹn một lần vào ngày cụ thể.
  bool get isAppointment => intervalDays == 0;

  String? get formattedTargetDuration {
    final sec = targetDurationSec;
    if (sec == null || sec <= 0) return null;
    final m = sec ~/ 60;
    final s = sec % 60;
    if (m == 0) return '$s giây';
    if (s == 0) return '$m phút';
    return '$m phút $s giây';
  }

  // Phân biệt lịch do ứng dụng tạo với tiêu đề tự nhập của người dùng.
  bool get hasSystemTitle =>
      isAutoGenerated ||
      id == 'rem_morning_brush_tongue' ||
      id == 'rem_evening_hygiene';

  String get scheduleSummary {
    if (intervalDays != 1 && nextTriggerAt != null) {
      final dt = DateTime.fromMillisecondsSinceEpoch(nextTriggerAt!);
      final dd = dt.day.toString().padLeft(2, '0');
      final mo = dt.month.toString().padLeft(2, '0');
      return 'Hẹn ngày $dd/$mo · $formattedTime';
    }
    return 'Hằng ngày · $formattedTime';
  }

  CareReminder copyWith({
    String? sourceAssessmentId,
    CareReminderType? type,
    String? title,
    String? description,
    int? hour,
    int? minute,
    List<int>? daysOfWeek,
    int? targetDurationSec,
    int? intervalDays,
    int? nextTriggerAt,
    bool? isEnabled,
    bool? isAutoGenerated,
    int? priority,
    int? updatedAt,
  }) {
    return CareReminder(
      id: id,
      profileId: profileId,
      sourceAssessmentId: sourceAssessmentId ?? this.sourceAssessmentId,
      type: type ?? this.type,
      title: title ?? this.title,
      description: description ?? this.description,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      daysOfWeek: daysOfWeek ?? this.daysOfWeek,
      targetDurationSec: targetDurationSec ?? this.targetDurationSec,
      intervalDays: intervalDays ?? this.intervalDays,
      nextTriggerAt: nextTriggerAt ?? this.nextTriggerAt,
      isEnabled: isEnabled ?? this.isEnabled,
      isAutoGenerated: isAutoGenerated ?? this.isAutoGenerated,
      priority: priority ?? this.priority,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toRow() => <String, Object?>{
    'id': id,
    'profile_id': profileId,
    'source_assessment_id': sourceAssessmentId,
    'reminder_type': type.code,
    'title': title,
    'description': description,
    'hour': hour,
    'minute': minute,
    'days_of_week': daysOfWeek.join(','),
    'target_duration_sec': targetDurationSec,
    'interval_days': intervalDays,
    'next_trigger_at': nextTriggerAt,
    'is_enabled': isEnabled ? 1 : 0,
    'is_auto_generated': isAutoGenerated ? 1 : 0,
    'priority': priority,
    'created_at': createdAt,
    'updated_at': updatedAt,
  };

  factory CareReminder.fromRow(Map<String, Object?> row) {
    final daysStr = (row['days_of_week'] as String?) ?? '1,2,3,4,5,6,7';
    final parsedDays = daysStr
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .toList();
    return CareReminder(
      id: row['id'] as String,
      profileId: row['profile_id'] as String,
      sourceAssessmentId: row['source_assessment_id'] as String?,
      type: CareReminderType.fromCode(row['reminder_type'] as String?),
      title: row['title'] as String,
      description: (row['description'] as String?) ?? '',
      hour: (row['hour'] as int?) ?? 7,
      minute: (row['minute'] as int?) ?? 0,
      daysOfWeek: parsedDays.isEmpty
          ? const <int>[1, 2, 3, 4, 5, 6, 7]
          : parsedDays,
      targetDurationSec: row['target_duration_sec'] as int?,
      intervalDays: (row['interval_days'] as int?) ?? 1,
      nextTriggerAt: row['next_trigger_at'] as int?,
      isEnabled: ((row['is_enabled'] as int?) ?? 1) == 1,
      isAutoGenerated: ((row['is_auto_generated'] as int?) ?? 0) == 1,
      priority: (row['priority'] as int?) ?? 1,
      createdAt: (row['created_at'] as int?) ?? 0,
      updatedAt: (row['updated_at'] as int?) ?? 0,
    );
  }
}

/// Một bản ghi thực hiện chăm sóc hằng ngày lưu trong `care_activity_logs`.
class CareActivityLog {
  final int? id;
  final String profileId;
  final String? reminderId;
  final CareReminderType activityType;
  final int completedAt;
  final String dateKey;
  final int? durationSec;
  final String status;
  final String? note;

  const CareActivityLog({
    this.id,
    required this.profileId,
    this.reminderId,
    required this.activityType,
    required this.completedAt,
    required this.dateKey,
    this.durationSec,
    this.status = 'COMPLETED',
    this.note,
  });

  static String formatDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Map<String, Object?> toRow() => <String, Object?>{
    if (id != null) 'id': id,
    'profile_id': profileId,
    'reminder_id': reminderId,
    'activity_type': activityType.code,
    'completed_at': completedAt,
    'date_key': dateKey,
    'duration_sec': durationSec,
    'status': status,
    'note': note,
  };

  factory CareActivityLog.fromRow(Map<String, Object?> row) {
    return CareActivityLog(
      id: row['id'] as int?,
      profileId: row['profile_id'] as String,
      reminderId: row['reminder_id'] as String?,
      activityType: CareReminderType.fromCode(row['activity_type'] as String?),
      completedAt: (row['completed_at'] as int?) ?? 0,
      dateKey: (row['date_key'] as String?) ?? '',
      durationSec: row['duration_sec'] as int?,
      status: (row['status'] as String?) ?? 'COMPLETED',
      note: row['note'] as String?,
    );
  }
}

/// Tổng hợp mức độ tuân thủ chăm sóc và tiến độ thói quen từ SQLite.
class CareAdherenceSummary {
  final int todayCompletedCount;
  final int todayTotalDailyReminders;
  final Set<String> completedReminderIdsToday;
  final int currentStreakDays;
  final double weeklyAdherencePercent;
  final int totalSessionsLast7Days;
  final int? averageBrushDurationSec;
  final int? nextRecheckTimestamp;

  const CareAdherenceSummary({
    this.todayCompletedCount = 0,
    this.todayTotalDailyReminders = 0,
    this.completedReminderIdsToday = const <String>{},
    this.currentStreakDays = 0,
    this.weeklyAdherencePercent = 0.0,
    this.totalSessionsLast7Days = 0,
    this.averageBrushDurationSec,
    this.nextRecheckTimestamp,
  });

  bool isReminderDoneToday(String reminderId) =>
      completedReminderIdsToday.contains(reminderId);
}

/// Bản ghi câu trả lời từng câu hỏi gắn với một phiên đánh giá trong SQLite.
class AssessmentAnswerRecord {
  final String assessmentId;
  final String questionId;
  final String sectionCode;
  final List<String> selectedOptionIds;
  final List<String> clinicalTags;
  final String detailText;
  final double questionWeight;
  final double computedScore;

  const AssessmentAnswerRecord({
    required this.assessmentId,
    required this.questionId,
    required this.sectionCode,
    required this.selectedOptionIds,
    required this.clinicalTags,
    this.detailText = '',
    this.questionWeight = 1.0,
    this.computedScore = 0.0,
  });

  Map<String, Object?> toRow({String? encryptedDetailText}) =>
      <String, Object?>{
        'assessment_id': assessmentId,
        'question_id': questionId,
        'section_code': sectionCode,
        'selected_option_ids': jsonEncode(selectedOptionIds),
        'clinical_tags': jsonEncode(clinicalTags),
        'encrypted_detail_text': encryptedDetailText,
        'question_weight': questionWeight,
        'computed_score': computedScore,
      };

  factory AssessmentAnswerRecord.fromRow(
    Map<String, Object?> row, {
    String decryptedDetail = '',
  }) {
    List<String> decodeList(Object? raw) {
      if (raw is! String || raw.isEmpty) return const <String>[];
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {}
      return const <String>[];
    }

    return AssessmentAnswerRecord(
      assessmentId: row['assessment_id'] as String,
      questionId: row['question_id'] as String,
      sectionCode: (row['section_code'] as String?) ?? 'SYSTEMIC',
      selectedOptionIds: decodeList(row['selected_option_ids']),
      clinicalTags: decodeList(row['clinical_tags']),
      detailText: decryptedDetail,
      questionWeight: ((row['question_weight'] as num?) ?? 1.0).toDouble(),
      computedScore: ((row['computed_score'] as num?) ?? 0.0).toDouble(),
    );
  }
}

/// Biến thiên chỉ số rêu từng vùng giải phẫu A–F giữa lần đầu và lần gần nhất.
class RegionProgressDelta {
  final int regionIndex;
  final String regionName;
  final bool isBackRegion;
  final double baselineCoveragePct;
  final double latestCoveragePct;
  final int baselineThicknessLevel;
  final int latestThicknessLevel;

  const RegionProgressDelta({
    required this.regionIndex,
    required this.regionName,
    required this.isBackRegion,
    required this.baselineCoveragePct,
    required this.latestCoveragePct,
    required this.baselineThicknessLevel,
    required this.latestThicknessLevel,
  });

  double get coverageReductionPct => baselineCoveragePct - latestCoveragePct;
  int get thicknessReduction => baselineThicknessLevel - latestThicknessLevel;
}
