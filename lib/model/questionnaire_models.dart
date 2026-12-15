import 'dart:typed_data';

import 'tongue_coating_color.dart';
export 'tongue_coating_color.dart';

/// =========================================================================
/// BỘ MÔ HÌNH DỮ LIỆU TẦNG SÂU (MODELS PHILOSOPHY & STOCKFISH SPECIFICATION)
/// =========================================================================
/// Tuân thủ:
/// - docs/Gemini.md: Zero-Cost Abstraction với `extension type`, `@pragma('vm:prefer-inline')`,
///   Lookup Tables (LUT) thay thế rẽ nhánh, dữ liệu phẳng `TypedData`.
/// - docs/note.txt & Đề cương: Bộ câu hỏi struct/class có trọng số, số câu tối đa,
///   6 vùng giải phẫu lưỡi WTCI, phân tích nguyên nhân đa yếu tố, hướng dẫn chải lưỡi.

/// Zero-Cost Abstraction bọc trực tiếp trên Float32List phẳng [baseX, baseY, tipX, tipY]
/// Hoàn toàn không cấp phát object trên Heap trong vòng lặp 60 FPS (Chuẩn Gemini.md Mục 5).
extension type const LandmarkView(Float32List buffer) {
  @pragma('vm:prefer-inline')
  double get baseX => buffer[0];

  @pragma('vm:prefer-inline')
  double get baseY => buffer[1];

  @pragma('vm:prefer-inline')
  double get tipX => buffer[2];

  @pragma('vm:prefer-inline')
  double get tipY => buffer[3];

  @pragma('vm:prefer-inline')
  void setBase(double x, double y) {
    buffer[0] = x;
    buffer[1] = y;
  }

  @pragma('vm:prefer-inline')
  void setTip(double x, double y) {
    buffer[2] = x;
    buffer[3] = y;
  }
}

/// Zero-Cost Abstraction cho bộ đệm ảnh phẳng 1D ARGB8888
extension type const FlatArgbBuffer(Int32List pixels) {
  @pragma('vm:prefer-inline')
  int pixelAt(int x, int y, int width) => pixels[(y * width) + x];

  @pragma('vm:prefer-inline')
  void setPixelAt(int x, int y, int width, int argb) {
    pixels[(y * width) + x] = argb;
  }
}

/// Phân vùng quy trình câu hỏi theo nhóm bệnh học lâm sàng
enum QuestionSection {
  systemic('SYSTEMIC', 'Tình trạng sức khỏe', 1),
  hygiene('HYGIENE', 'Thói quen vệ sinh răng miệng', 2),
  odor('ODOR', 'Mùi hơi thở bạn nhận thấy', 3),
  oralSigns('ORAL_SIGNS', 'Dấu hiệu ở răng, nướu và miệng', 4);

  final String code;
  final String title;
  final int stepNumber;
  const QuestionSection(this.code, this.title, this.stepNumber);
}

/// Đối tượng Lựa chọn Đáp án (Answer Option Class)
class AnswerOption {
  final String id;
  final String noidung;
  final double trongso;
  final String clinicalTag;
  final bool isExclusiveNone;
  final bool requiresDetail;
  final String detailPlaceholder;

  const AnswerOption({
    required this.id,
    required this.noidung,
    this.trongso = 0.0,
    this.clinicalTag = '',
    this.isExclusiveNone = false,
    this.requiresDetail = false,
    this.detailPlaceholder = 'Vui lòng ghi rõ thông tin...',
  });
}

/// Đối tượng Câu hỏi Chẩn đoán (Question Class)
class Question {
  final String id;
  final String cauhoi;
  final QuestionSection nhom;
  final List<AnswerOption> luachon;
  final double trongso;
  final int soCauToiDa;
  final bool isFemaleOnly;
  final bool isBrushingOnly;
  final String? helperNotice;

  const Question({
    required this.id,
    required this.cauhoi,
    required this.nhom,
    required this.luachon,
    this.trongso = 1.0,
    this.soCauToiDa = 1,
    this.isFemaleOnly = false,
    this.isBrushingOnly = false,
    this.helperNotice,
  });

  @pragma('vm:prefer-inline')
  bool get isMultipleChoice => soCauToiDa > 1;

  /// Nhãn chú thích phương thức chọn đặt trong () và có font size nhỏ hơn label theo note.txt
  String get selectionNoticeText => soCauToiDa == 1
      ? '(chỉ chọn 1 đáp án)'
      : '(chọn nhiều đáp án · tối đa $soCauToiDa)';

  /// Kiểm tra tính hợp lệ của danh sách lựa chọn
  bool isComplete(Set<String> selectedIds, String? detail) =>
      validateSelection(selectedIds) &&
      (detail?.trim().isNotEmpty == true ||
          !luachon.any((o) => o.requiresDetail && selectedIds.contains(o.id)));

  bool validateSelection(Set<String> selectedIds) {
    if (selectedIds.isEmpty) return false;
    if (selectedIds.length > soCauToiDa) return false;
    if (selectedIds.any((id) => !luachon.any((option) => option.id == id))) {
      return false;
    }

    for (var i = 0; i < luachon.length; i++) {
      final opt = luachon[i];
      if (opt.isExclusiveNone &&
          selectedIds.contains(opt.id) &&
          selectedIds.length > 1) {
        return false;
      }
    }
    return true;
  }
}

/// Trạng thái người dùng trả lời 1 câu hỏi
class QuestionAnswerState {
  final String questionId;
  final Set<String> selectedOptionIds;
  final String detailText;

  const QuestionAnswerState({
    required this.questionId,
    this.selectedOptionIds = const <String>{},
    this.detailText = '',
  });
}

/// Kết quả phân tích chất lượng ảnh chụp thời gian thực (Camera Quality Guard)
class CameraQualityAssessment {
  final bool isSharp;
  final double sharpnessScore;
  final bool isLightingGood;
  final double brightnessScore;
  final bool isAlignedProperly;
  final String alignmentMessage;
  final bool isStable;

  const CameraQualityAssessment({
    this.isSharp = true,
    this.sharpnessScore = 88.5,
    this.isLightingGood = true,
    this.brightnessScore = 142.0,
    this.isAlignedProperly = true,
    this.alignmentMessage = 'Lưỡi nằm đúng trọng tâm khung ngắm',
    this.isStable = true,
  });

  @pragma('vm:prefer-inline')
  bool get isAcceptable =>
      isSharp && isLightingGood && isAlignedProperly && isStable;
}

enum CoatingThicknessEstimate {
  thick('Dày'),
  thin('Mỏng'),
  noCoating('Không thấy rêu'),
  uncertain('Chưa đủ rõ'),
  unavailable('Chưa phân tích được');

  const CoatingThicknessEstimate(this.label);

  final String label;

  static CoatingThicknessEstimate? fromName(Object? value) {
    for (final estimate in values) {
      if (estimate.name == value) return estimate;
    }
    return null;
  }
}

/// Dữ liệu độ phủ và ước tính độ dày trên một vùng lưỡi.
class TongueRegionWTCI {
  /// Bảng tra cứu hằng số (LUT) thay thế switch/if-else theo chuẩn Stockfish (Gemini.md Mục 3)
  static const List<String> _thicknessLut = <String>[
    'Không rêu',
    'Rêu mỏng',
    'Rêu vừa',
    'Rêu dày',
  ];

  final int regionIndex;
  final String regionName;
  final bool isBackRegion;
  final int coatingThicknessLevel;
  final double coatingCoveragePercentage;
  final CoatingThicknessEstimate? coatingThicknessEstimate;

  const TongueRegionWTCI({
    required this.regionIndex,
    required this.regionName,
    required this.isBackRegion,
    this.coatingThicknessLevel = 1,
    this.coatingCoveragePercentage = 35.0,
    this.coatingThicknessEstimate,
  });

  @pragma('vm:prefer-inline')
  String get thicknessLabel {
    final idx = coatingThicknessLevel;
    return (idx >= 0 && idx < _thicknessLut.length)
        ? _thicknessLut[idx]
        : 'Chưa rõ';
  }
}

/// Phân tích yếu tố nguyên nhân dự đoán từ AI
class CauseContribution {
  final String causeName;
  final String category;
  final int contributionPercent;
  final String description;

  const CauseContribution({
    required this.causeName,
    required this.category,
    required this.contributionPercent,
    required this.description,
  });
}

/// Tọa độ hình chữ nhật chuẩn hóa (0.0..1.0)
class RectFNormalized {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const RectFNormalized({
    this.left = 0.22,
    this.top = 0.18,
    this.right = 0.88,
    this.bottom = 0.90,
  });
}

/// Điểm tọa độ 2D chuẩn hóa (0.0..1.0)
class NormalizedPoint {
  final double x;
  final double y;

  const NormalizedPoint(this.x, this.y);
}

/// Dữ liệu xuất từ mô hình Deep Learning phân đoạn lưỡi (Tongue Segmentation & WTCI DL Model)
class TongueSegmentationModelOutput {
  final List<NormalizedPoint> contourPoints;
  final String svgPath;
  final RectFNormalized boundingBox;
  final List<TongueRegionWTCI> regions;
  final List<List<NormalizedPoint>> dividerPolylines;
  final List<NormalizedPoint> gridFrame;
  final Map<String, NormalizedPoint> regionCentroids;
  final Map<int, List<List<NormalizedPoint>>> regionOutlines;
  final int totalScoreWTCI;
  final double? totalCoveragePercent;
  final double? posteriorCoveragePercent;
  final double confidenceScore;
  final bool isExperimentalModel;
  final Map<String, double> timingsMs;
  final TongueCoatingColor? coatingColorEstimate;

  const TongueSegmentationModelOutput({
    this.contourPoints = const <NormalizedPoint>[],
    this.svgPath = '',
    this.boundingBox = const RectFNormalized(),
    this.regions = const <TongueRegionWTCI>[],
    this.dividerPolylines = const <List<NormalizedPoint>>[],
    this.gridFrame = const [],
    this.regionCentroids = const <String, NormalizedPoint>{},
    this.regionOutlines = const {},
    this.totalScoreWTCI = 0,
    this.totalCoveragePercent,
    this.posteriorCoveragePercent,
    this.confidenceScore = 0.95,
    this.isExperimentalModel = false,
    this.timingsMs = const <String, double>{},
    this.coatingColorEstimate,
  });
}

/// Hướng dẫn chải lưỡi cá thể hóa (chống buồn nôn, thuận tay trái/phải)
class TongueBrushingGuide {
  final bool isLeftHanded;
  final String antiGagTechnique;
  final String angleGuide;
  final List<String> stepGuide;

  const TongueBrushingGuide({
    this.isLeftHanded = false,
    this.antiGagTechnique = "Thở đều bằng mũi, phát âm nhẹ chữ 'A' để vòm hầu nâng lên, bắt đầu cạo từ giữa lưỡi rồi mới lùi dần về cuống.",
    this.angleGuide =
        'Đặt bàn chải hoặc dụng cụ cạo lưỡi nghiêng 45 độ so với bề mặt lưỡi.',
    this.stepGuide = const <String>[
      'Thả lỏng cơ hàm và đưa lưỡi ra tự nhiên, không gồng cứng.',
      'Đặt dụng cụ cạo nhẹ nhàng từ 1/3 giữa lưỡi kéo về phía trước.',
      'Lặp lại 3-4 lần, súc miệng sạch với nước ấm sau mỗi lần kéo.',
      'Tiến sâu hơn về phía cuống lưỡi khi đã quen phản xạ, tránh ấn quá mạnh.',
    ],
  });
}

/// Kết quả đánh giá tổng hợp hơi thở
class FullAssessmentResult {
  final String id;
  final int severityLevel;
  final String severityTitle;
  final CameraQualityAssessment qualityCheck;
  final List<TongueRegionWTCI> tongueRegions;
  final TongueSegmentationModelOutput? tongueSegmentation;
  final List<CauseContribution> causeAnalysis;
  final String aiExplanation;
  final String personalizedRecommendation;
  final TongueBrushingGuide tongueBrushingGuide;
  final bool isPseudoHalitosis;
  final bool hasRedFlag;
  final String recommendedSpecialty;
  final String coatingColor;
  final double oralRiskScore;
  final double extraOralRiskScore;
  final double? imageRiskScore;
  final bool usesWeightedQuestionnaire;
  final String consultationIntro;
  final String consultationBranch;
  final String? previousAssessmentId;
  final double? baselinePosteriorCoverage;
  bool get isFollowUp => previousAssessmentId != null;
  int? get weightedTotal => isFollowUp || imageRiskScore == null
      ? null
      : (imageRiskScore! + oralRiskScore + extraOralRiskScore).round();
  final int nextRecheckDays;
  final List<String> treatmentAdviceSteps;

  FullAssessmentResult({
    String? id,
    this.severityLevel = 1,
    this.severityTitle = 'Mức độ nhẹ (Hôi 1)',
    this.qualityCheck = const CameraQualityAssessment(),
    this.tongueRegions = const <TongueRegionWTCI>[],
    this.tongueSegmentation,
    this.causeAnalysis = const <CauseContribution>[],
    this.aiExplanation = '',
    this.personalizedRecommendation = '',
    this.tongueBrushingGuide = const TongueBrushingGuide(),
    this.isPseudoHalitosis = false,
    this.hasRedFlag = false,
    this.recommendedSpecialty = 'SELF_CARE',
    this.coatingColor = 'white',
    this.oralRiskScore = 0.0,
    this.extraOralRiskScore = 0.0,
    this.imageRiskScore,
    this.usesWeightedQuestionnaire = false,
    this.consultationIntro = '',
    this.consultationBranch = '',
    this.previousAssessmentId,
    this.baselinePosteriorCoverage,
    this.nextRecheckDays = 7,
    this.treatmentAdviceSteps = const <String>[],
  }) : id = id ?? 'BC-${DateTime.now().millisecondsSinceEpoch % 100000}';

  FullAssessmentResult copyWith({
    String? id,
    int? severityLevel,
    String? severityTitle,
    CameraQualityAssessment? qualityCheck,
    List<TongueRegionWTCI>? tongueRegions,
    TongueSegmentationModelOutput? tongueSegmentation,
    List<CauseContribution>? causeAnalysis,
    String? aiExplanation,
    String? personalizedRecommendation,
    TongueBrushingGuide? tongueBrushingGuide,
    bool? isPseudoHalitosis,
    bool? hasRedFlag,
    String? recommendedSpecialty,
    String? coatingColor,
    double? oralRiskScore,
    double? extraOralRiskScore,
    double? imageRiskScore,
    bool? usesWeightedQuestionnaire,
    String? consultationIntro,
    String? consultationBranch,
    String? previousAssessmentId,
    double? baselinePosteriorCoverage,
    int? nextRecheckDays,
    List<String>? treatmentAdviceSteps,
  }) {
    return FullAssessmentResult(
      id: id ?? this.id,
      severityLevel: severityLevel ?? this.severityLevel,
      severityTitle: severityTitle ?? this.severityTitle,
      qualityCheck: qualityCheck ?? this.qualityCheck,
      tongueRegions: tongueRegions ?? this.tongueRegions,
      tongueSegmentation: tongueSegmentation ?? this.tongueSegmentation,
      causeAnalysis: causeAnalysis ?? this.causeAnalysis,
      aiExplanation: aiExplanation ?? this.aiExplanation,
      personalizedRecommendation:
          personalizedRecommendation ?? this.personalizedRecommendation,
      tongueBrushingGuide: tongueBrushingGuide ?? this.tongueBrushingGuide,
      isPseudoHalitosis: isPseudoHalitosis ?? this.isPseudoHalitosis,
      hasRedFlag: hasRedFlag ?? this.hasRedFlag,
      recommendedSpecialty: recommendedSpecialty ?? this.recommendedSpecialty,
      coatingColor: coatingColor ?? this.coatingColor,
      oralRiskScore: oralRiskScore ?? this.oralRiskScore,
      extraOralRiskScore: extraOralRiskScore ?? this.extraOralRiskScore,
      imageRiskScore: imageRiskScore ?? this.imageRiskScore,
      usesWeightedQuestionnaire:
          usesWeightedQuestionnaire ?? this.usesWeightedQuestionnaire,
      consultationIntro: consultationIntro ?? this.consultationIntro,
      consultationBranch: consultationBranch ?? this.consultationBranch,
      previousAssessmentId: previousAssessmentId ?? this.previousAssessmentId,
      baselinePosteriorCoverage:
          baselinePosteriorCoverage ?? this.baselinePosteriorCoverage,
      nextRecheckDays: nextRecheckDays ?? this.nextRecheckDays,
      treatmentAdviceSteps: treatmentAdviceSteps ?? this.treatmentAdviceSteps,
    );
  }
}
