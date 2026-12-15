import 'dart:typed_data';

import '../../model/questionnaire_models.dart';
import '../../model/assessment_person.dart';

/// =========================================================================
/// MÔ-ĐUN 7: LƯU TRỮ VÀ QUẢN LÝ LỊCH SỬ ĐÁNH GIÁ (ASSESSMENT HISTORY MODULE)
/// =========================================================================
/// Tuân thủ mục 17.4.2 và mục 22.2 trong Đề cương nghiên cứu:
/// - Lưu kết quả theo thời gian trong SQLite mã hóa để theo dõi sau điều trị
/// - Cho phép người dùng xóa riêng lẻ hoặc xóa toàn bộ lịch sử (bảo vệ dữ liệu cá nhân)
/// - Tự động tính toán tiến triển cải thiện mảng rêu cuống lưỡi và mức độ hơi thở
class AssessmentHistorySummary {
  final AssessmentPerson? person;
  final bool hasAnalysisPhoto;
  final String id;
  final int timestamp;
  final int severityLevel;
  final String severityTitle;
  final double averageCoveragePercentage;
  final String primaryCause;
  final int wtciTotalScore;
  final int backWtciScore;
  final String recommendedSpecialty;
  final bool hasRedFlag;
  final bool isPseudoHalitosis;
  final int? nextRecheckAt;
  final bool isFollowUp;
  final double? baselinePosteriorCoverage;
  final double? posteriorCoverage;

  const AssessmentHistorySummary({
    this.person,
    this.hasAnalysisPhoto = false,
    required this.id,
    required this.timestamp,
    required this.severityLevel,
    required this.severityTitle,
    required this.averageCoveragePercentage,
    required this.primaryCause,
    this.wtciTotalScore = 0,
    this.backWtciScore = 0,
    this.recommendedSpecialty = 'SELF_CARE',
    this.hasRedFlag = false,
    this.isPseudoHalitosis = false,
    this.nextRecheckAt,
    this.isFollowUp = false,
    this.baselinePosteriorCoverage,
    this.posteriorCoverage,
  });

  String get formattedDate {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return '$hh:$mm - $dd/$mo/${dt.year}';
  }

  String get shortDate {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return '$dd/$mo';
  }
}

/// The clock starts on the local date of a completed full assessment.
/// Follow-ups provide the latest comparison without moving the deadline.
class QuestionnaireCycle {
  static const lengthDays = 15;
  const QuestionnaireCycle._(this.latest, this.nextFullDate, this.daysLeft);

  final AssessmentHistorySummary? latest;
  final DateTime? nextFullDate;
  final int daysLeft;

  AssessmentHistorySummary? get previous => daysLeft > 0 ? latest : null;

  factory QuestionnaireCycle.forPerson(
    AssessmentPerson person,
    Iterable<AssessmentHistorySummary> history, {
    DateTime? now,
  }) {
    final today = (now ?? DateTime.now()).toLocal();
    final cutoff = today.millisecondsSinceEpoch;
    AssessmentHistorySummary? latest;
    AssessmentHistorySummary? baseline;
    final key = person.key;
    for (final visit in history) {
      if (visit.timestamp > cutoff || visit.person?.key != key) continue;
      if (latest == null || visit.timestamp > latest.timestamp) latest = visit;
      if (!visit.isFollowUp &&
          (baseline == null || visit.timestamp > baseline.timestamp)) {
        baseline = visit;
      }
    }
    if (baseline == null) return QuestionnaireCycle._(latest, null, 0);
    final start = DateTime.fromMillisecondsSinceEpoch(baseline.timestamp);
    final due = DateTime(start.year, start.month, start.day + lengthDays);
    // Count calendar days even when a daylight saving change intervenes.
    final days = DateTime.utc(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    return QuestionnaireCycle._(latest, due, days.clamp(0, lengthDays));
  }
}

class AssessmentHistoryItem extends AssessmentHistorySummary {
  final FullAssessmentResult fullResult;

  const AssessmentHistoryItem({
    super.person,
    super.hasAnalysisPhoto,
    required super.id,
    required super.timestamp,
    required super.severityLevel,
    required super.severityTitle,
    required super.averageCoveragePercentage,
    required super.primaryCause,
    required this.fullResult,
    super.wtciTotalScore,
    super.backWtciScore,
    super.recommendedSpecialty,
    super.hasRedFlag,
    super.isPseudoHalitosis,
    super.nextRecheckAt,
    super.isFollowUp,
    super.baselinePosteriorCoverage,
    super.posteriorCoverage,
  });
}

/// Thống kê xu hướng tiến triển điều trị / vệ sinh theo thời gian
class AssessmentProgressTrend {
  final int totalAssessments;
  final int baselineSeverityLevel;
  final int currentSeverityLevel;
  final double baselineCoveragePercentage;
  final double currentCoveragePercentage;
  final int baselineWtciScore;
  final int currentWtciScore;
  final bool isImproving;
  final double coverageReductionPercentage;
  final String summaryMessage;
  final String clinicalGuidance;

  const AssessmentProgressTrend({
    this.totalAssessments = 0,
    this.baselineSeverityLevel = 0,
    this.currentSeverityLevel = 0,
    this.baselineCoveragePercentage = 0.0,
    this.currentCoveragePercentage = 0.0,
    this.baselineWtciScore = 0,
    this.currentWtciScore = 0,
    this.isImproving = false,
    this.coverageReductionPercentage = 0.0,
    this.summaryMessage = '',
    this.clinicalGuidance = '',
  });
}

class AssessmentMedia {
  const AssessmentMedia({required this.photoPng, this.overlayPng});
  final Uint8List photoPng;
  final Uint8List? overlayPng;
}

class AssessmentHistoryFilter {
  const AssessmentHistoryFilter({
    this.severity,
    this.fromDay,
    this.toDay,
    this.personKey,
    this.type = 'all',
  });
  final int? severity;
  final DateTime? fromDay;
  final DateTime? toDay;
  final String? personKey;
  final String type;

  bool matches(AssessmentHistorySummary item) {
    if (severity != null &&
        (item.isFollowUp || item.severityLevel != severity)) {
      return false;
    }
    final person = item.person;
    if (type == 'self' && person?.isSelf != true) return false;
    if (type == 'other' && person?.isSelf != false) return false;
    if (type == 'legacy' && person != null) return false;
    if (personKey != null && person?.filterKey != personKey) return false;
    final day = DateTime.fromMillisecondsSinceEpoch(item.timestamp);
    if (fromDay != null &&
        day.isBefore(DateTime(fromDay!.year, fromDay!.month, fromDay!.day))) {
      return false;
    }
    if (toDay != null &&
        !day.isBefore(DateTime(toDay!.year, toDay!.month, toDay!.day + 1))) {
      return false;
    }
    return true;
  }
}
