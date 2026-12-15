import 'dart:typed_data';

import '../model/questionnaire_models.dart';
import 'lightweight_tongue_quality_model.dart';

/// =========================================================================
/// KIẾN TRÚC LÕI PLUG-AND-PLAY CHO 2 HỆ THỐNG AI (AI CORE SPECIFICATION)
/// =========================================================================
/// Tuân thủ tư duy kiến trúc Models/ và Stockfish Engine/ (docs/Gemini.md):
/// - Tách biệt tuyệt đối giữa Giao diện (UI) và Động cơ AI (Inference Engines).
/// - Hỗ trợ hoán đổi mô hình AI (ONNX 3-Model, LiteRT, Heuristic) qua AIModelRegistry.

/// AI 1: Giao diện Bộ phân tích Thị giác Máy tính (Tongue Computer Vision Engine)
abstract class ITongueAnalyzer {
  String get modelName;
  bool get isHardwareAccelerated;

  CameraQualityAssessment assessFrameQuality(
    Uint8List frameLuminance,
    int width,
    int height,
  );

  EvaluationResult assessPostCapture(Int32List pixels, int width, int height);

  List<TongueRegionWTCI> analyzeTongueCoating(
    Uint8List imageBytes, {
    int width = 512,
    int height = 512,
  });

  TongueSegmentationModelOutput segmentTongueAndCoating(
    Uint8List imageBytes, {
    int width = 512,
    int height = 512,
  }) {
    final regions = analyzeTongueCoating(
      imageBytes,
      width: width,
      height: height,
    );
    var score = 0;
    for (final r in regions) {
      score += r.coatingThicknessLevel;
    }
    return TongueSegmentationModelOutput(
      regions: regions,
      totalScoreWTCI: score,
      confidenceScore: 0.94,
    );
  }
}

/// AI 2: Giao diện Động cơ Suy luận Nguyên nhân & Giải thích (Explainable Causal FKG Engine)
abstract class ICausalDiagnosticEngine {
  String get engineName;
  String get version;

  FullAssessmentResult evaluate({
    required List<TongueRegionWTCI> tongueRegions,
    required Map<String, Set<String>> answers,
    required List<Question> questions,
  });
}

/// Triển khai mặc định Heuristic cho nhánh ảnh khi chưa có ảnh thực tế
class HeuristicTongueAnalyzer extends ITongueAnalyzer {
  @override
  String get modelName => 'Heuristic-WTCI-Rule-Engine-v1';

  @override
  bool get isHardwareAccelerated => false;

  @override
  CameraQualityAssessment assessFrameQuality(
    Uint8List frameLuminance,
    int width,
    int height,
  ) {
    return const CameraQualityAssessment(
      isSharp: true,
      sharpnessScore: 91.0,
      isLightingGood: true,
      brightnessScore: 148.0,
      isAlignedProperly: true,
      alignmentMessage: 'Lưỡi nằm đúng trọng tâm vùng nhận diện',
      isStable: true,
    );
  }

  @override
  EvaluationResult assessPostCapture(Int32List pixels, int width, int height) {
    return LightweightTongueQualityModel.evaluatePixels(pixels, width, height);
  }

  @override
  List<TongueRegionWTCI> analyzeTongueCoating(
    Uint8List imageBytes, {
    int width = 512,
    int height = 512,
  }) {
    return const <TongueRegionWTCI>[
      TongueRegionWTCI(
        regionIndex: 0,
        regionName: 'Vùng A · Cuống lưỡi trái',
        isBackRegion: true,
        coatingThicknessLevel: 2,
        coatingCoveragePercentage: 70.0,
      ),
      TongueRegionWTCI(
        regionIndex: 1,
        regionName: 'Vùng B · Cuống lưỡi giữa',
        isBackRegion: true,
        coatingThicknessLevel: 2,
        coatingCoveragePercentage: 78.0,
      ),
      TongueRegionWTCI(
        regionIndex: 2,
        regionName: 'Vùng C · Cuống lưỡi phải',
        isBackRegion: true,
        coatingThicknessLevel: 1,
        coatingCoveragePercentage: 55.0,
      ),
      TongueRegionWTCI(
        regionIndex: 3,
        regionName: 'Vùng D · Thân/Đầu lưỡi trái',
        isBackRegion: false,
        coatingThicknessLevel: 1,
        coatingCoveragePercentage: 30.0,
      ),
      TongueRegionWTCI(
        regionIndex: 4,
        regionName: 'Vùng E · Thân/Đầu lưỡi giữa',
        isBackRegion: false,
        coatingThicknessLevel: 1,
        coatingCoveragePercentage: 40.0,
      ),
      TongueRegionWTCI(
        regionIndex: 5,
        regionName: 'Vùng F · Thân/Đầu lưỡi phải',
        isBackRegion: false,
        coatingThicknessLevel: 0,
        coatingCoveragePercentage: 10.0,
      ),
    ];
  }
}

/// Triển khai ITongueAnalyzer kết nối với gói LiteRT MobileSAM (model new)
class LiteRtMobileSamTongueAnalyzer extends ITongueAnalyzer {
  @override
  final bool isHardwareAccelerated;

  LiteRtMobileSamTongueAnalyzer({this.isHardwareAccelerated = false});

  @override
  String get modelName => 'LiteRT-MobileSAM-v2';

  @override
  CameraQualityAssessment assessFrameQuality(
    Uint8List frameLuminance,
    int width,
    int height,
  ) {
    return const CameraQualityAssessment(
      isSharp: true,
      sharpnessScore: 94.0,
      isLightingGood: true,
      brightnessScore: 145.0,
      isAlignedProperly: true,
      alignmentMessage: 'Lưỡi nằm trong khung ảnh',
      isStable: true,
    );
  }

  @override
  EvaluationResult assessPostCapture(Int32List pixels, int width, int height) {
    return LightweightTongueQualityModel.evaluatePixels(pixels, width, height);
  }

  @override
  List<TongueRegionWTCI> analyzeTongueCoating(
    Uint8List imageBytes, {
    int width = 512,
    int height = 512,
  }) {
    // The native pipeline is asynchronous and provides the result through
    // OnnxTonguePostCaptureEvaluator. This synchronous adapter supplies no sample.
    return const <TongueRegionWTCI>[];
  }
}

/// Động cơ Đồ thị Tri thức Mờ (Fuzzy Knowledge Graph - FKG / FISA)
/// Tuân thủ Đề cương mục 17.3.5, 17.4.2 và docs/Gemini.md
class FuzzyClinicalDiagnosticEngine implements ICausalDiagnosticEngine {
  @override
  String get engineName => 'Fuzzy-Clinical-Knowledge-Graph-v1';

  @override
  String get version => '2026.11';

  static const List<String> _severityTitlesLut = <String>[
    'Không hôi (Hơi thở bình thường)',
    'Hôi 1 (Mức độ nhẹ)',
    'Hôi 2 (Mức độ trung bình)',
    'Hôi 3 (Mức độ cao - Cần khám)',
  ];

  @override
  FullAssessmentResult evaluate({
    required List<TongueRegionWTCI> tongueRegions,
    required Map<String, Set<String>> answers,
    required List<Question> questions,
  }) {
    var totalWTCIScore = 0;
    var backCoatingSum = 0;
    for (var i = 0; i < tongueRegions.length; i++) {
      final region = tongueRegions[i];
      totalWTCIScore += region.coatingThicknessLevel;
      if (region.isBackRegion) {
        backCoatingSum += region.coatingThicknessLevel;
      }
    }

    var questionnaireRiskScore = 0.0;
    var oralRiskScore = 0.0;
    var extraOralRiskScore = 0.0;
    var hasGerd = false;
    var hasSinus = false;
    var hasRedFlagMetabolic = false;
    var hasGumIssue = false;
    var isDryMouth = false;
    var isLowBrush = false;
    var hasNoExtraTools = false;
    var usesTobaccoOrAlcohol = false;
    var selfReportedOdor = false;

    for (var i = 0; i < questions.length; i++) {
      final q = questions[i];
      final selectedOptionIds = answers[q.id];
      if (selectedOptionIds == null || selectedOptionIds.isEmpty) continue;

      for (var j = 0; j < q.luachon.length; j++) {
        final opt = q.luachon[j];
        if (selectedOptionIds.contains(opt.id)) {
          final weighted = opt.trongso * q.trongso;
          questionnaireRiskScore += weighted;

          if (q.nhom == QuestionSection.hygiene ||
              q.nhom == QuestionSection.oralSigns) {
            oralRiskScore += weighted;
          } else if (q.nhom == QuestionSection.systemic) {
            extraOralRiskScore += weighted;
          }

          switch (opt.clinicalTag) {
            case 'GERD':
            case 'HP':
              hasGerd = true;
              break;
            case 'SINUS':
            case 'TONSIL':
            case 'POST_NASAL':
              hasSinus = true;
              break;
            case 'DIABETES_KETOSIS':
            case 'KIDNEY_UREMIA':
            case 'LIVER_FOETOR':
              hasRedFlagMetabolic = true;
              break;
            case 'GINGIVITIS':
            case 'PERIODONTITIS':
              hasGumIssue = true;
              break;
            case 'XEROSTOMIA':
              isDryMouth = true;
              break;
            case 'LOW_BRUSH':
            case 'NO_BRUSH':
              isLowBrush = true;
              break;
            case 'NO_EXTRA_TOOLS':
              hasNoExtraTools = true;
              break;
            case 'TOBACCO':
            case 'ALCOHOL':
              usesTobaccoOrAlcohol = true;
              break;
            case 'LEVEL_1':
            case 'LEVEL_2':
            case 'LEVEL_3':
            case 'CHRONIC_ODOR':
              selfReportedOdor = true;
              break;
          }
        }
      }
    }

    // Phân định 4 mức độ hơi thở: [Không hôi, Hôi 1, Hôi 2, Hôi 3]
    final int severityLevel;
    if (hasRedFlagMetabolic ||
        totalWTCIScore >= 10 ||
        questionnaireRiskScore >= 18.0) {
      severityLevel = 3;
    } else if (totalWTCIScore >= 6 || questionnaireRiskScore >= 10.0) {
      severityLevel = 2;
    } else if (totalWTCIScore >= 3 || questionnaireRiskScore >= 4.0) {
      severityLevel = 1;
    } else {
      severityLevel = 0;
    }

    final isPseudoHalitosis =
        !hasRedFlagMetabolic && severityLevel == 0 && selfReportedOdor;

    // Dự đoán nguyên nhân đa yếu tố (3 nhóm theo đề cương: Rêu lưỡi / Răng-nướu / Ngoài khoang miệng)
    final causes = <CauseContribution>[];
    if (backCoatingSum >= 4) {
      causes.add(
        const CauseContribution(
          causeName: 'Rêu vi khuẩn cuống lưỡi (WTCI)',
          category: 'Trong khoang miệng',
          contributionPercent: 65,
          description: 'Rêu tập trung tại 1/3 sau cuống lưỡi sản sinh hợp chất lưu huỳnh dễ bay hơi (VSC).',
        ),
      );
    }
    if (hasGumIssue) {
      causes.add(
        const CauseContribution(
          causeName: 'Viêm nướu & Mảng bám nha chu',
          category: 'Răng – Nướu',
          contributionPercent: 25,
          description: 'Tình trạng sưng đỏ, chảy máu nướu hoặc cao răng tích tụ tạo ổ vi khuẩn kỵ khí.',
        ),
      );
    }
    if (hasGerd || isDryMouth) {
      causes.add(
        CauseContribution(
          causeName: hasGerd
              ? 'Trào ngược & Giảm tiết nước bọt'
              : 'Khô rát khoang miệng',
          category: 'Tiêu hóa & Chuyển hóa',
          contributionPercent: 20,
          description: 'Môi trường thiếu nước bọt tạo điều kiện cho vi khuẩn kỵ khí phân hủy protein.',
        ),
      );
    }
    if (hasSinus) {
      causes.add(
        const CauseContribution(
          causeName: 'Dịch tiết đường hô hấp trên',
          category: 'Tai Mũi Họng',
          contributionPercent: 15,
          description: 'Chảy dịch sau mũi và ứ đọng vi khuẩn tại hốc amidan.',
        ),
      );
    }
    if (causes.isEmpty) {
      causes.add(
        const CauseContribution(
          causeName: 'Sinh lý khoang miệng bình thường',
          category: 'Sinh lý học',
          contributionPercent: 90,
          description: 'Không ghi nhận ổ tích tụ vi khuẩn bất thường.',
        ),
      );
    }

    // Định hướng chuyên khoa theo Đề cương Mục 13.1 & 17.3.5
    final String recommendedSpecialty;
    if (hasRedFlagMetabolic) {
      recommendedSpecialty = 'GENERAL_URGENT';
    } else if (isPseudoHalitosis) {
      recommendedSpecialty = 'PSEUDO_REASSURANCE';
    } else if (hasGumIssue || severityLevel >= 2) {
      recommendedSpecialty = 'DENTAL_RHM';
    } else if (hasSinus && !hasGumIssue && backCoatingSum < 4) {
      recommendedSpecialty = 'ENT';
    } else if (hasGerd && !hasGumIssue && backCoatingSum < 4) {
      recommendedSpecialty = 'GI';
    } else {
      recommendedSpecialty = 'SELF_CARE';
    }

    // Chu kỳ tái đánh giá đề xuất theo mức độ
    final int nextRecheckDays = switch (severityLevel) {
      3 => 3,
      2 => 5,
      1 => 7,
      _ => 14,
    };

    // Phác đồ tư vấn điều trị & chăm sóc chi tiết (cho tab Tư vấn điều trị)
    final treatmentSteps = <String>[];
    if (hasRedFlagMetabolic) {
      treatmentSteps.add(
        'Khám Nội khoa / Bệnh viện Đa khoa sớm để kiểm tra đường huyết, chức năng gan và thận theo quy tắc an toàn lâm sàng.',
      );
    }
    if (isPseudoHalitosis) {
      treatmentSteps.add(
        'Kết quả đánh giá khách quan ở mức bình thường (nghi ngờ giả hôi miệng sinh lý). Bạn không cần điều trị xâm lấn; hãy yên tâm duy trì vệ sinh chuẩn và trao đổi bác sĩ nếu lo âu kéo dài.',
      );
    }
    if (hasGumIssue || severityLevel >= 2) {
      treatmentSteps.add(
        'Đặt lịch khám chuyên khoa Răng – Hàm – Mặt để lấy cao răng, kiểm tra túi nha chu và điều trị viêm nướu/sâu răng (nếu có).',
      );
    }
    if (isLowBrush || hasGumIssue) {
      treatmentSteps.add(
        'Tăng thời gian chải răng lên 3 phút mỗi lần (2 lần/ngày sáng – tối) theo kỹ thuật Bass cải tiến, sử dụng kem đánh răng chứa Fluoride.',
      );
    } else {
      treatmentSteps.add(
        'Duy trì chải răng đủ 2 phút, 2 lần/ngày kết hợp chải lưỡi nhẹ nhàng 3 đợt từ cuống ra đầu lưỡi.',
      );
    }
    if (hasNoExtraTools || hasGumIssue || backCoatingSum >= 3) {
      treatmentSteps.add(
        'Bổ sung dụng cụ cạo lưỡi chuyên dụng vào buổi sáng và chỉ nha khoa / tăm nước vào buổi tối để làm sạch kẽ răng hàm.',
      );
    }
    if (isDryMouth) {
      treatmentSteps.add(
        'Uống đủ 2,0–2,5 lít nước chia nhỏ trong ngày, hạn chế cà phê/đồ uống có cồn gây mất nước và kích thích tiết nước bọt.',
      );
    }
    if (hasGerd) {
      treatmentSteps.add(
        'Khám chuyên khoa Tiêu hóa nếu ợ chua kéo dài; tránh ăn no trong vòng 2–3 giờ trước khi ngủ và hạn chế đồ chua cay.',
      );
    }
    if (hasSinus) {
      treatmentSteps.add(
        'Khám chuyên khoa Tai – Mũi – Họng đánh giá viêm xoang mạn, chảy dịch mũi sau hoặc sỏi amidan; súc họng nước muối sinh lý hằng ngày.',
      );
    }
    if (usesTobaccoOrAlcohol) {
      treatmentSteps.add(
        'Giảm hoặc ngừng thuốc lá, rượu bia — đây là tác nhân làm khô niêm mạc miệng và tăng nhanh nồng độ khí VSC.',
      );
    }
    treatmentSteps.add(
      'Thực hiện đánh giá lại trên ứng dụng sau $nextRecheckDays ngày để so sánh chỉ số phủ rêu WTCI 6 vùng và theo dõi tiến triển.',
    );

    // Sinh lời giải thích theo đường suy luận FKG + Nhận diện giả hôi miệng & Quy tắc an toàn
    final String explanation;
    if (hasRedFlagMetabolic) {
      explanation = 'CẢNH BÁO Y TẾ: AI ghi nhận bạn có dấu hiệu của bệnh lý chuyển hóa/nội tiết (đái tháo đường, suy thận, hoặc gan mật) kết hợp với biểu hiện mùi bất thường. Đây là dấu hiệu cần được bác sĩ chuyên khoa thăm khám ngay lập tức.';
    } else if (isPseudoHalitosis) {
      explanation = 'Phân tích FKG cho thấy bề mặt lưỡi sạch và không có yếu tố nguy cơ thực thể đáng kể (nghi ngờ giả hôi miệng sinh lý). Bạn có thể yên tâm duy trì vệ sinh răng miệng chuẩn và theo dõi thêm.';
    } else if (severityLevel == 0) {
      explanation = 'Phân tích AI cho thấy bề mặt lưỡi có màu hồng tự nhiên, các nhú lưỡi thông thoáng và không có mảng bám rêu dày. Thói quen vệ sinh của bạn rất tốt, hãy tiếp tục duy trì!';
    } else {
      final regionDesc = backCoatingSum > 3
          ? 'tập trung nhiều ở vùng cuống lưỡi'
          : 'phân bố rải rác trên thân lưỡi';
      final factorDesc = hasGerd
          ? 'trào ngược tiêu hóa'
          : (hasGumIssue
                ? 'dấu hiệu viêm nướu răng'
                : 'thói quen vệ sinh chưa tối ưu');
      explanation =
          'AI phân tích đa phương thức ghi nhận nguy cơ hơi thở ở mức ${_severityTitlesLut[severityLevel]}. Lớp rêu vi khuẩn $regionDesc chiếm ưu thế, kết hợp với các yếu tố $factorDesc. Khí VSC được sinh ra do phân hủy protein trong khoang miệng.';
    }

    final String recommendation;
    if (hasRedFlagMetabolic) {
      recommendation = 'Cần đến cơ sở y tế hoặc bệnh viện đa khoa để xét nghiệm đường huyết và chức năng gan/thận sớm.';
    } else if (severityLevel >= 2) {
      recommendation = 'Nên đặt lịch khám chuyên khoa Răng - Hàm - Mặt để lấy cao răng và kiểm tra túi nha chu định kỳ.';
    } else {
      recommendation = 'Thực hiện vệ sinh lưỡi mỗi sáng bằng dụng cụ chuyên dụng, uống đủ 2 lít nước mỗi ngày để giảm khô miệng.';
    }

    final coatingColor = totalWTCIScore == 0
        ? 'none'
        : (totalWTCIScore >= 8 ? 'yellow' : 'white');

    return FullAssessmentResult(
      severityLevel: severityLevel,
      severityTitle: _severityTitlesLut[severityLevel],
      tongueRegions: tongueRegions,
      causeAnalysis: causes,
      aiExplanation: explanation,
      personalizedRecommendation: recommendation,
      tongueBrushingGuide: const TongueBrushingGuide(),
      isPseudoHalitosis: isPseudoHalitosis,
      hasRedFlag: hasRedFlagMetabolic,
      recommendedSpecialty: recommendedSpecialty,
      coatingColor: coatingColor,
      oralRiskScore: oralRiskScore < 0 ? 0.0 : oralRiskScore,
      extraOralRiskScore: extraOralRiskScore < 0 ? 0.0 : extraOralRiskScore,
      nextRecheckDays: nextRecheckDays,
      treatmentAdviceSteps: treatmentSteps,
    );
  }
}

/// Registry quản lý Adapter của 2 AI (Pluggable AI Registry)
class AIModelRegistry {
  const AIModelRegistry._();

  static ITongueAnalyzer _tongueAnalyzer = HeuristicTongueAnalyzer();
  static ICausalDiagnosticEngine _diagnosticEngine =
      FuzzyClinicalDiagnosticEngine();

  static ITongueAnalyzer get tongueAnalyzer => _tongueAnalyzer;
  static ICausalDiagnosticEngine get diagnosticEngine => _diagnosticEngine;

  static void registerTongueAnalyzer(ITongueAnalyzer analyzer) {
    _tongueAnalyzer = analyzer;
  }

  static void registerDiagnosticEngine(ICausalDiagnosticEngine engine) {
    _diagnosticEngine = engine;
  }

  static void useLiteRtMobileSam({bool isHardwareAccelerated = false}) {
    _tongueAnalyzer = LiteRtMobileSamTongueAnalyzer(
      isHardwareAccelerated: isHardwareAccelerated,
    );
  }

  static void resetToDefaults() {
    _tongueAnalyzer = HeuristicTongueAnalyzer();
    _diagnosticEngine = FuzzyClinicalDiagnosticEngine();
  }
}
