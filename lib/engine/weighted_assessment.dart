import '../data/database/care_tracking_models.dart';
import '../data/weighted_questionnaire.dart';
import '../model/questionnaire_models.dart';

class WeightedAssessment {
  const WeightedAssessment._();

  static FullAssessmentResult evaluate({
    required TongueSegmentationModelOutput tongue,
    required Map<String, Set<String>> answers,
  }) {
    bool yes(int number) => answers['BC_Q$number']?.contains('yes') ?? false;

    var oral = 0.0;
    var extraOral = 0.0;
    for (final (index, question) in WeightedQuestionnaire.questions.indexed) {
      final number = index + 1;
      if (!yes(number)) continue;
      if (WeightedQuestionnaire.oralQuestions.contains(number)) {
        oral += question.trongso;
      } else {
        extraOral += question.trongso;
      }
    }
    // The source sets the scale and cutoff. Until calibrated against clinical
    // measurements, use the fraction of the visible posterior third with coating.
    final posteriorCoverage = tongue.posteriorCoveragePercent;
    final image = posteriorCoverage == null
        ? null
        : posteriorCoverage.clamp(0.0, 100.0) * .35;
    final total = image == null ? null : (image + oral + extraOral).round();
    final level = switch (total) {
      null => 0,
      <= 20 => 0,
      <= 45 => 1,
      <= 70 => 2,
      _ => 3,
    };
    const titles = [
      'Nguy cơ thấp',
      'Nguy cơ trung bình',
      'Nguy cơ cao',
      'Nguy cơ rất cao',
    ];

    final combined = image != null && image >= 18 && oral >= 20;
    final tongueCoating = image != null && image >= 18 && oral < 18;
    final dental = oral >= 20 && (image == null || image < 18);
    final outsideMouth =
        image != null && image < 12 && oral < 15 && extraOral >= 8;
    final temporary =
        total != null && total <= 15 && (yes(13) || yes(14) || yes(16));
    final summary = switch ((
      combined,
      tongueCoating,
      dental,
      outsideMouth,
      temporary,
    )) {
      (true, _, _, _, _) => 'Ảnh cho thấy nhiều rêu ở phần sau lưỡi và câu trả lời ghi nhận yếu tố ở răng, nướu.',
      (_, true, _, _, _) => 'Ảnh cho thấy rêu tập trung ở phần sau lưỡi.',
      (_, _, true, _, _) =>
        'Câu trả lời ghi nhận các yếu tố ở răng, nướu hoặc thói quen vệ sinh.',
      (_, _, _, true, _) => 'Câu trả lời ghi nhận các yếu tố ngoài miệng hoặc thói quen có thể liên quan.',
      (_, _, _, _, true) => 'Mùi xuất hiện theo thời điểm hoặc bạn còn lo lắng về hơi thở. Hãy theo dõi khi nào mùi xuất hiện.',
      _ => 'Hãy đối chiếu điểm ảnh lưỡi với các yếu tố bạn đã ghi nhận trong bảng hỏi.',
    };
    final persistent = answers['BC_Q12']?.contains('persistent') ?? false;
    final shouldSeeDentist = yes(8) || yes(15) || persistent || level >= 2;
    final recommendation = shouldSeeDentist
        ? 'Bạn nên sắp xếp khám nha sĩ để được kiểm tra răng, nướu và mùi hơi thở.'
        : 'Duy trì vệ sinh răng miệng và theo dõi những thời điểm có mùi hơi thở.';

    return FullAssessmentResult(
      severityLevel: level,
      severityTitle: total == null
          ? 'Chưa đủ dữ liệu ảnh để xếp mức'
          : titles[level],
      tongueRegions: tongue.regions,
      tongueSegmentation: tongue,
      coatingColor: tongue.coatingColorEstimate?.storageValue ?? 'unknown',
      aiExplanation: summary,
      personalizedRecommendation: recommendation,
      recommendedSpecialty: shouldSeeDentist
          ? RecommendedSpecialty.dentalRhm.code
          : RecommendedSpecialty.selfCare.code,
      oralRiskScore: oral,
      extraOralRiskScore: extraOral,
      imageRiskScore: image,
      usesWeightedQuestionnaire: true,
      nextRecheckDays: 14,
      treatmentAdviceSteps: [
        'Chải răng nhẹ nhàng 2 phút, ít nhất 2 lần mỗi ngày. Làm sạch kẽ răng hằng ngày.',
        if (image != null && image >= 18 || yes(11))
          'Làm sạch lưỡi nhẹ nhàng mỗi ngày bằng dụng cụ cạo lưỡi.',
        if (yes(9))
          'Hỏi nha sĩ cách làm sạch răng giả hoặc khí cụ bạn đang dùng.',
        if (yes(4) || yes(10)) 'Trao đổi với bác sĩ hoặc nha sĩ nếu khô miệng kéo dài. Hỏi bác sĩ kê đơn trước khi thay đổi thuốc.',
        if (yes(1) || yes(2) || yes(3)) 'Trao đổi với bác sĩ đang theo dõi nếu triệu chứng ngoài miệng kéo dài.',
        if (yes(5) || yes(14)) 'Ghi lại món ăn, thức uống hoặc thói quen đi kèm khi bạn nhận thấy mùi.',
        if (yes(16)) 'Nếu vẫn lo lắng về mùi, bạn có thể nhờ nha sĩ kiểm tra hơi thở trực tiếp.',
        if (yes(17)) 'Khi đi khám, hãy cho bác sĩ biết về tiền sử gia đình bạn đã ghi nhận.',
      ],
    );
  }
}
