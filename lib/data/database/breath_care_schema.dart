/// =========================================================================
/// LƯỢC ĐỒ CƠ SỞ DỮ LIỆU SQLITE BREATHCARE AI (DATABASE SCHEMA v1)
/// =========================================================================
/// Thiết kế bám sát Đề cương "Khung thuyết minh chi tiết – Ứng dụng AI hỗ trợ
/// đánh giá hôi miệng" (Mục 13.1, 17.1.2, 17.3.4, 17.3.5, 17.4.2, 17.6.3, 22.2)
/// và yêu cầu theo dõi tình trạng - lên lịch nhắc nhở cá nhân hóa.
///
/// 8 bảng chuẩn hóa (3NF + Encrypted JSON Payload + Secure Delete):
/// 1. `user_profiles`             : Hồ sơ giả danh hóa, tay thuận, mục tiêu chăm sóc, đồng ý (consent)
/// 2. `assessments`               : Phiên đánh giá đa phương thức (4 mức, 3 nhóm nguyên nhân, giả hôi miệng, cảnh báo đỏ)
/// 3. `assessment_tongue_regions` : Ma trận 6 vùng giải phẫu lưỡi WTCI (A..F: độ dày + độ bao phủ + màu rêu)
/// 4. `assessment_causes`         : Danh sách nguyên nhân đóng góp đa nhãn (multi-label causes)
/// 5. `assessment_answers`        : Đáp án bộ câu hỏi động (tách biệt theo câu hỏi để suy luận lịch chăm sóc)
/// 6. `care_reminders`            : Lịch nhắc nhở thông minh (tăng thời gian chải răng, chải lưỡi, uống nước, tái khám...)
/// 7. `care_activity_logs`        : Nhật ký tuân thủ chăm sóc hằng ngày (streak, thời lượng chải thực tế)
/// 8. `privacy_audit_logs`        : Nhật ký bảo mật & quản lý dữ liệu cục bộ (Mục 17.6.3)
class BreathCareSchema {
  const BreathCareSchema._();

  static const String databaseName = 'breath_care.db';
  static const int databaseVersion = 3;
  static const String defaultProfileId = 'default_user';

  // Tên các bảng
  static const String tableUserProfiles = 'user_profiles';
  static const String tableAssessments = 'assessments';
  static const String tableAssessmentTongueRegions =
      'assessment_tongue_regions';
  static const String tableAssessmentCauses = 'assessment_causes';
  static const String tableAssessmentAnswers = 'assessment_answers';
  static const String tableCareReminders = 'care_reminders';
  static const String tableCareActivityLogs = 'care_activity_logs';
  static const String tablePrivacyAuditLogs = 'privacy_audit_logs';

  static const List<String> allTables = <String>[
    tableUserProfiles,
    tableAssessments,
    tableAssessmentTongueRegions,
    tableAssessmentCauses,
    tableAssessmentAnswers,
    tableCareReminders,
    tableCareActivityLogs,
    tablePrivacyAuditLogs,
  ];

  /// Danh sách câu lệnh DDL tạo bảng và chỉ mục cho phiên bản lược đồ v1.
  static const List<String> createStatementsV1 = <String>[
    '''
    CREATE TABLE $tableUserProfiles (
      id TEXT PRIMARY KEY,
      pseudonym_code TEXT NOT NULL UNIQUE,
      display_name TEXT NOT NULL DEFAULT 'Thành viên BreathCare',
      age_group TEXT NOT NULL DEFAULT '18-34',
      gender TEXT NOT NULL DEFAULT 'unspecified',
      is_left_handed INTEGER NOT NULL DEFAULT 0,
      target_brush_duration_sec INTEGER NOT NULL DEFAULT 120,
      target_tongue_clean_per_day INTEGER NOT NULL DEFAULT 2,
      target_water_ml INTEGER NOT NULL DEFAULT 2000,
      consent_ai_screening INTEGER NOT NULL DEFAULT 1,
      consent_local_storage INTEGER NOT NULL DEFAULT 1,
      consent_research_share INTEGER NOT NULL DEFAULT 0,
      consent_updated_at INTEGER,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );
    ''',
    '''
    CREATE TABLE $tableAssessments (
      id TEXT PRIMARY KEY,
      profile_id TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      severity_level INTEGER NOT NULL CHECK(severity_level BETWEEN 0 AND 3),
      severity_title TEXT NOT NULL,
      wtci_total_score INTEGER NOT NULL DEFAULT 0,
      back_wtci_score INTEGER NOT NULL DEFAULT 0,
      front_wtci_score INTEGER NOT NULL DEFAULT 0,
      avg_coverage_pct REAL NOT NULL DEFAULT 0.0,
      total_coverage_pct REAL,
      coating_color TEXT NOT NULL DEFAULT 'white',
      cause_tongue_coating INTEGER NOT NULL DEFAULT 0,
      cause_dental_gum INTEGER NOT NULL DEFAULT 0,
      cause_extra_oral INTEGER NOT NULL DEFAULT 0,
      is_pseudo_halitosis INTEGER NOT NULL DEFAULT 0,
      has_red_flag INTEGER NOT NULL DEFAULT 0,
      primary_cause TEXT NOT NULL,
      oral_risk_score REAL NOT NULL DEFAULT 0.0,
      extra_oral_risk_score REAL NOT NULL DEFAULT 0.0,
      fkg_confidence REAL NOT NULL DEFAULT 0.90,
      recommended_specialty TEXT NOT NULL DEFAULT 'SELF_CARE',
      next_recheck_at INTEGER,
      image_quality_passed INTEGER NOT NULL DEFAULT 1,
      sharpness_score REAL NOT NULL DEFAULT 0.0,
      brightness_score REAL NOT NULL DEFAULT 0.0,
      image_path TEXT,
      encrypted_payload TEXT NOT NULL,
      payload_iv TEXT NOT NULL,
      payload_mac TEXT NOT NULL,
      FOREIGN KEY (profile_id) REFERENCES $tableUserProfiles(id) ON DELETE CASCADE
    );
    ''',
    '''
    CREATE TABLE $tableAssessmentTongueRegions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      assessment_id TEXT NOT NULL,
      region_index INTEGER NOT NULL CHECK(region_index BETWEEN 0 AND 5),
      region_code TEXT NOT NULL,
      region_name TEXT NOT NULL,
      is_back_region INTEGER NOT NULL,
      thickness_level INTEGER NOT NULL CHECK(thickness_level BETWEEN 0 AND 3),
      coverage_pct REAL NOT NULL,
      coating_color TEXT NOT NULL DEFAULT 'white',
      UNIQUE(assessment_id, region_index),
      FOREIGN KEY (assessment_id) REFERENCES $tableAssessments(id) ON DELETE CASCADE
    );
    ''',
    '''
    CREATE TABLE $tableAssessmentCauses (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      assessment_id TEXT NOT NULL,
      cause_group TEXT NOT NULL,
      cause_name TEXT NOT NULL,
      category TEXT NOT NULL,
      contribution_pct INTEGER NOT NULL,
      description TEXT NOT NULL,
      FOREIGN KEY (assessment_id) REFERENCES $tableAssessments(id) ON DELETE CASCADE
    );
    ''',
    '''
    CREATE TABLE $tableAssessmentAnswers (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      assessment_id TEXT NOT NULL,
      question_id TEXT NOT NULL,
      section_code TEXT NOT NULL,
      selected_option_ids TEXT NOT NULL,
      clinical_tags TEXT NOT NULL,
      encrypted_detail_text TEXT,
      question_weight REAL NOT NULL DEFAULT 1.0,
      computed_score REAL NOT NULL DEFAULT 0.0,
      UNIQUE(assessment_id, question_id),
      FOREIGN KEY (assessment_id) REFERENCES $tableAssessments(id) ON DELETE CASCADE
    );
    ''',
    '''
    CREATE TABLE $tableCareReminders (
      id TEXT PRIMARY KEY,
      profile_id TEXT NOT NULL,
      source_assessment_id TEXT,
      reminder_type TEXT NOT NULL,
      title TEXT NOT NULL,
      description TEXT NOT NULL,
      hour INTEGER NOT NULL CHECK(hour BETWEEN 0 AND 23),
      minute INTEGER NOT NULL CHECK(minute BETWEEN 0 AND 59),
      days_of_week TEXT NOT NULL DEFAULT '1,2,3,4,5,6,7',
      target_duration_sec INTEGER,
      interval_days INTEGER NOT NULL DEFAULT 1,
      next_trigger_at INTEGER,
      is_enabled INTEGER NOT NULL DEFAULT 1,
      is_auto_generated INTEGER NOT NULL DEFAULT 0,
      priority INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      FOREIGN KEY (profile_id) REFERENCES $tableUserProfiles(id) ON DELETE CASCADE,
      FOREIGN KEY (source_assessment_id) REFERENCES $tableAssessments(id) ON DELETE SET NULL
    );
    ''',
    '''
    CREATE TABLE $tableCareActivityLogs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      profile_id TEXT NOT NULL,
      reminder_id TEXT,
      activity_type TEXT NOT NULL,
      completed_at INTEGER NOT NULL,
      date_key TEXT NOT NULL,
      duration_sec INTEGER,
      status TEXT NOT NULL DEFAULT 'COMPLETED',
      note TEXT,
      FOREIGN KEY (profile_id) REFERENCES $tableUserProfiles(id) ON DELETE CASCADE,
      FOREIGN KEY (reminder_id) REFERENCES $tableCareReminders(id) ON DELETE SET NULL
    );
    ''',
    '''
    CREATE TABLE $tablePrivacyAuditLogs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      event_type TEXT NOT NULL,
      details TEXT,
      created_at INTEGER NOT NULL
    );
    ''',
    // Chỉ mục tối ưu truy vấn lịch sử, theo dõi xu hướng & lên lịch nhắc nhở
    'CREATE INDEX idx_assessments_profile_created ON $tableAssessments(profile_id, created_at DESC);',
    'CREATE INDEX idx_regions_assessment ON $tableAssessmentTongueRegions(assessment_id, region_index);',
    'CREATE INDEX idx_causes_assessment ON $tableAssessmentCauses(assessment_id);',
    'CREATE INDEX idx_answers_assessment ON $tableAssessmentAnswers(assessment_id, question_id);',
    'CREATE INDEX idx_reminders_profile_enabled ON $tableCareReminders(profile_id, is_enabled, hour, minute);',
    'CREATE INDEX idx_activity_logs_profile_date ON $tableCareActivityLogs(profile_id, date_key DESC, completed_at DESC);',
    'CREATE INDEX idx_audit_logs_created ON $tablePrivacyAuditLogs(created_at DESC);',
  ];
}
