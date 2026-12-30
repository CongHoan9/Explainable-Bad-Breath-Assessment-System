import '../data/database/du_lieu_cham_soc.dart';
import '../data/history/du_lieu_lich_su.dart';
import '../data/bang_hoi_va_trong_so.dart';
import '../model/nguoi_duoc_danh_gia.dart';
import '../model/du_lieu_bang_hoi.dart';

part 'danh_gia/danh_gia_day_du.dart';
part 'danh_gia/theo_doi_tien_trien.dart';

/// Lượt đầu tính điểm sàng lọc. Lượt sau ghi nhận tiến triển, không
/// gán 0 cho các yếu tố chưa hỏi lại hoặc dùng lại điểm cũ làm điểm mới.
abstract final class WeightedAssessment {
  static FullAssessmentResult evaluate({
    required TongueSegmentationModelOutput tongue,
    required Map<String, Set<String>> answers,
    AssessmentPerson? person,
    AssessmentHistorySummary? previous,
    int? daysUntilFull,
  }) {
    if (previous != null &&
        (person == null || previous.person?.key != person.key)) {
      throw ArgumentError('Lần đánh giá trước phải thuộc cùng một người.');
    }
    final report = _Visit(tongue, answers, person);
    return previous == null
        ? report.initial()
        : report.followUp(
            previous,
            daysUntilFull ?? QuestionnaireCycle.lengthDays,
          );
  }
}

class _Visit {
  _Visit(this.tongue, this.answers, this.person);
  final TongueSegmentationModelOutput tongue;
  final Map<String, Set<String>> answers;
  final AssessmentPerson? person;
  late final double? coverage =
      tongue.posteriorCoveragePercent?.isFinite == true
      ? tongue.posteriorCoveragePercent!.clamp(0.0, 100.0)
      : null;
  // Độ phủ một phần ba sau lưỡi đóng góp tối đa 35 điểm.
  late final double? image = coverage == null ? null : coverage! * 35 / 100;
  late final bool highCoating = (image ?? 0) >= 18;
  bool q(int n, String option) => answers['BC_Q$n']?.contains(option) == true;
  bool r(int n, String option) => answers['BC_R$n']?.contains(option) == true;
  bool positive(String id) => answers[id]?.any((s) => s != 'none') == true;
  String pct(double value) =>
      '${value.toStringAsFixed(1).replaceAll('.', ',')}%';
  String get photo => coverage == null
      ? 'Chưa đủ dữ liệu để so sánh rêu ở phần sau lưỡi.'
      : 'Ảnh ghi nhận rêu phủ khoảng ${pct(coverage!)} diện tích một phần ba sau lưỡi.';
  String get access => person?.address.trim().isNotEmpty == true
      ? 'Bạn có thể chọn cơ sở gần địa chỉ đã khai. Nếu đi lại khó khăn, hãy liên hệ trước để sắp xếp lịch khám.'
      : '';

  Iterable<String> get personalTips sync* {
    final age = person?.age;
    if (age != null && age < 18) {
      yield 'Hãy chia sẻ kết quả với cha mẹ hoặc người giám hộ để được hỗ trợ khi đi khám.';
    } else if (age != null && age >= 60) {
      yield 'Bạn có thể nhờ người thân hoặc người chăm sóc hỗ trợ vệ sinh răng miệng và nhắc lịch khám.';
    }
    final job = person?.occupation.toLowerCase() ?? '';
    if (RegExp(
      r'giáo viên|giảng viên|bán hàng|tư vấn|tổng đài|hướng dẫn viên|teacher|sales',
    ).hasMatch(job)) {
      yield 'Khi phải nói nhiều, hãy tranh thủ nhấp nước giữa các cuộc trò chuyện.';
    } else if (RegExp(r'văn phòng|kế toán|lập trình|office').hasMatch(job)) {
      yield 'Bạn có thể để sẵn chỉ nha khoa ở bàn làm việc.';
    } else if (RegExp(
      r'lái xe|tài xế|giao hàng|di chuyển|theo ca|làm ca|công nhân|driver',
    ).hasMatch(job)) {
      yield 'Khi làm ca hoặc di chuyển nhiều, hãy mang theo một chai nước.';
    }
  }

  String signs(String id) {
    const labels = {
      'gum': 'nướu sưng hoặc chảy máu',
      'calculus': 'răng lung lay hoặc cao răng',
      'cavity': 'răng sâu',
      'wisdom': 'đau răng khôn',
      'device': 'khí cụ hoặc phục hình',
      'dry': 'khô miệng hoặc khó nuốt',
      'lesion': 'tổn thương niêm mạc',
    };
    final items = labels.entries
        .where((e) => answers[id]?.contains(e.key) == true)
        .map((e) => e.value);
    return items.isEmpty ? '' : 'Bạn ghi nhận ${items.join(', ')}.';
  }

  FullAssessmentResult _result({
    required int level,
    required String title,
    required String intro,
    required String branch,
    required List<String> explanation,
    required List<String> steps,
    required String recommendation,
    required RecommendedSpecialty specialty,
    required bool redFlag,
    double oral = 0,
    double extra = 0,
    int days = QuestionnaireCycle.lengthDays,
    AssessmentHistorySummary? previous,
    double? baseline,
  }) => FullAssessmentResult(
    id: 'BC-${DateTime.now().microsecondsSinceEpoch}',
    severityLevel: level,
    severityTitle: title,
    tongueRegions: tongue.regions,
    tongueSegmentation: tongue,
    coatingColor: tongue.coatingColorEstimate?.storageValue ?? 'unknown',
    consultationIntro: intro,
    consultationBranch: branch,
    previousAssessmentId: previous?.id,
    baselinePosteriorCoverage: previous == null ? coverage : baseline,
    aiExplanation: explanation.where((s) => s.isNotEmpty).join(' '),
    personalizedRecommendation: [
      recommendation,
      if (access.isNotEmpty && specialty != RecommendedSpecialty.selfCare)
        access,
    ].join(' '),
    recommendedSpecialty: specialty.code,
    hasRedFlag: redFlag,
    oralRiskScore: oral,
    extraOralRiskScore: extra,
    imageRiskScore: image,
    usesWeightedQuestionnaire: true,
    nextRecheckDays: days,
    treatmentAdviceSteps: [
      if (redFlag) 'Ưu tiên kiểm tra tổn thương niêm mạc trực tiếp, kể cả khi điểm ảnh thấp.',
      ...steps,
      ...personalTips,
    ],
  );
}

const _lesion =
    'Ưu tiên khám Răng Hàm Mặt sớm để kiểm tra vết loét hoặc khối bất thường. Đừng chờ đến lần đánh giá tiếp theo.';
const _dry =
    'Nếu khô miệng, hãy nhấp nước thường xuyên. Trao đổi với bác sĩ nếu khó nuốt hoặc nghi thuốc gây khô miệng. Không tự ý ngừng thuốc.';
const _hygiene =
    'Chải răng khoảng 2 phút, ít nhất hai lần mỗi ngày, gồm buổi tối trước khi ngủ. Dùng kem có fluor và làm sạch kẽ răng hằng ngày.';
const _clean =
    'Làm sạch lưỡi nhẹ nhàng mỗi ngày, kéo dụng cụ từ sau ra trước trong giới hạn dễ chịu. Không ấn mạnh.';
const _maintain =
    'Duy trì làm sạch lưỡi nhẹ nhàng mỗi ngày, tránh chà xát mạnh.';
const _confirm =
    'Cử chỉ của người khác chưa đủ xác nhận hơi thở có mùi. Nếu còn lo, bạn có thể nhờ nha sĩ đánh giá trực tiếp hoặc hỏi về đo khí hơi thở.';
