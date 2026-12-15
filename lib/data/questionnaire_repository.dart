import '../model/questionnaire_models.dart';
import 'question_pack_loader.dart';

/// =========================================================================
/// KHO DỮ LIỆU CUNG CẤP BỘ CÂU HỎI NẠP ĐỘNG TỪ JSON (DYNAMIC PACK INGESTION)
/// =========================================================================
class QuestionnaireRepository {
  const QuestionnaireRepository._();

  static const String defaultPackJson = '''
[
  {
    "id": "Q_GI",
    "cauhoi": "Anh/chị có đang/đã từng gặp vấn đề về tiêu hóa nào?",
    "nhom": "SYSTEMIC",
    "trongso": 1.5,
    "so_cau_toi_da": 4,
    "luachon": [
      {"id": "GI_1", "noidung": "Trào ngược dạ dày / ợ chua", "trongso": 2.5, "tag": "GERD"},
      {"id": "GI_2", "noidung": "Viêm dạ dày / Nhiễm H. pylori", "trongso": 2.0, "tag": "HP"},
      {"id": "GI_3", "noidung": "Viêm ruột, chậm tiêu", "trongso": 1.2, "tag": "DIGESTION"},
      {"id": "GI_4", "noidung": "Không có", "trongso": 0.0, "tag": "NONE", "doc_quyen": true},
      {"id": "GI_5", "noidung": "Khác, nêu rõ", "trongso": 1.0, "tag": "OTHER", "nhap_chi_tiet": true}
    ]
  },
  {
    "id": "Q_ENT",
    "cauhoi": "Anh/chị có đang/đã từng gặp vấn đề về tai mũi họng hay hô hấp nào không?",
    "nhom": "SYSTEMIC",
    "trongso": 1.6,
    "so_cau_toi_da": 4,
    "luachon": [
      {"id": "ENT_1", "noidung": "Viêm xoang mạn tính", "trongso": 2.2, "tag": "SINUS"},
      {"id": "ENT_2", "noidung": "Viêm / Sỏi Amidan hốc mủ", "trongso": 2.8, "tag": "TONSIL"},
      {"id": "ENT_3", "noidung": "Chảy dịch sau mũi", "trongso": 2.0, "tag": "POST_NASAL"},
      {"id": "ENT_4", "noidung": "Bệnh lý phổi / phế quản", "trongso": 1.8, "tag": "LUNG"},
      {"id": "ENT_5", "noidung": "Không có", "trongso": 0.0, "tag": "NONE", "doc_quyen": true},
      {"id": "ENT_6", "noidung": "Khác, nêu rõ", "trongso": 1.0, "tag": "OTHER", "nhap_chi_tiet": true}
    ]
  },
  {
    "id": "Q_METABOLIC",
    "cauhoi": "Anh/chị có đang/đã từng gặp vấn đề về chuyển hóa hoặc nội tiết nào?",
    "nhom": "SYSTEMIC",
    "trongso": 2.0,
    "so_cau_toi_da": 3,
    "luachon": [
      {"id": "MET_1", "noidung": "Đái tháo đường, hơi thở mùi trái cây", "trongso": 3.0, "tag": "DIABETES_KETOSIS"},
      {"id": "MET_2", "noidung": "Suy thận, hơi thở mùi khai urê", "trongso": 3.5, "tag": "KIDNEY_UREMIA"},
      {"id": "MET_3", "noidung": "Bệnh lý gan mật, vàng da", "trongso": 3.0, "tag": "LIVER_FOETOR"},
      {"id": "MET_4", "noidung": "Không có", "trongso": 0.0, "tag": "NONE", "doc_quyen": true},
      {"id": "MET_5", "noidung": "Khác, nêu rõ", "trongso": 1.0, "tag": "OTHER", "nhap_chi_tiet": true}
    ]
  },
  {
    "id": "Q_DIET_ODOR",
    "cauhoi": "Anh/chị có thường xuyên sử dụng thực phẩm nồng mùi hoặc chất kích thích?",
    "nhom": "SYSTEMIC",
    "trongso": 1.8,
    "so_cau_toi_da": 3,
    "luachon": [
      {"id": "DO_1", "noidung": "Hành, tỏi, gia vị nồng thường xuyên", "trongso": 2.0, "tag": "FOOD_ODOR"},
      {"id": "DO_2", "noidung": "Rượu bia", "trongso": 1.8, "tag": "ALCOHOL"},
      {"id": "DO_3", "noidung": "Hút thuốc lá / thuốc lào", "trongso": 3.0, "tag": "TOBACCO"},
      {"id": "DO_4", "noidung": "Không sử dụng", "trongso": 0.0, "tag": "NONE", "doc_quyen": true}
    ]
  },
  {
    "id": "Q_BRUSH_FREQ",
    "cauhoi": "Tần suất chải răng hằng ngày của anh/chị?",
    "nhom": "HYGIENE",
    "trongso": 2.2,
    "so_cau_toi_da": 1,
    "luachon": [
      {"id": "BF_1", "noidung": "Dưới 2 lần/ngày", "trongso": 2.5, "tag": "LOW_BRUSH"},
      {"id": "BF_2", "noidung": "2 lần/ngày", "trongso": 0.2, "tag": "STANDARD_BRUSH"},
      {"id": "BF_3", "noidung": "Trên 2 lần/ngày", "trongso": 0.0, "tag": "HIGH_BRUSH"},
      {"id": "BF_4", "noidung": "Không sử dụng bàn chải", "trongso": 4.5, "tag": "NO_BRUSH"}
    ]
  },
  {
    "id": "Q_EXTRA_TOOLS",
    "cauhoi": "Ngoài bàn chải, anh/chị có sử dụng dụng cụ hỗ trợ nào khác?",
    "nhom": "HYGIENE",
    "trongso": 1.8,
    "so_cau_toi_da": 4,
    "luachon": [
      {"id": "ET_1", "noidung": "Cạo hoặc chải lưỡi chuyên dụng", "trongso": -1.5, "tag": "TONGUE_CLEAN"},
      {"id": "ET_2", "noidung": "Chỉ nha khoa hoặc bàn chải kẽ răng", "trongso": -1.0, "tag": "FLOSS"},
      {"id": "ET_3", "noidung": "Nước súc miệng kháng khuẩn", "trongso": -0.5, "tag": "MOUTHWASH"},
      {"id": "ET_4", "noidung": "Tăm nước", "trongso": -0.8, "tag": "WATER_FLOSS"},
      {"id": "ET_5", "noidung": "Không sử dụng dụng cụ nào khác", "trongso": 2.5, "tag": "NO_EXTRA_TOOLS", "doc_quyen": true}
    ]
  },
  {
    "id": "Q_ODOR_TIME",
    "cauhoi": "Anh/chị cảm thấy hơi thở nặng mùi nhất vào thời điểm nào?",
    "nhom": "ODOR",
    "trongso": 1.3,
    "so_cau_toi_da": 1,
    "luachon": [
      {"id": "OT_1", "noidung": "Mới ngủ dậy buổi sáng", "trongso": 0.5, "tag": "MORNING_ODOR"},
      {"id": "OT_2", "noidung": "Lúc nào thử cũng thấy có mùi khó chịu", "trongso": 3.0, "tag": "CHRONIC_ODOR"},
      {"id": "OT_3", "noidung": "Không để ý hoặc không chắc chắn", "trongso": 1.0, "tag": "UNKNOWN_ODOR"}
    ]
  },
  {
    "id": "Q_GUM_CONDITION",
    "cauhoi": "Nướu răng của anh/chị có biểu hiện nào sau đây?",
    "nhom": "ORAL_SIGNS",
    "trongso": 2.5,
    "so_cau_toi_da": 2,
    "luachon": [
      {"id": "GC_1", "noidung": "Sưng đỏ hoặc chảy máu khi đánh răng", "trongso": 3.0, "tag": "GINGIVITIS"},
      {"id": "GC_2", "noidung": "Răng lung lay / Tụt lợi / Nhiều mảng bám cao răng", "trongso": 3.5, "tag": "PERIODONTITIS"},
      {"id": "GC_3", "noidung": "Nướu hồng hào, hoàn toàn khỏe mạnh", "trongso": 0.0, "tag": "HEALTHY_GUM", "doc_quyen": true}
    ]
  },
  {
    "id": "Q_DRY_MOUTH",
    "cauhoi": "Anh/chị có thường cảm thấy khô rát khoang miệng, thiếu nước bọt, khó nuốt?",
    "nhom": "ORAL_SIGNS",
    "trongso": 2.2,
    "so_cau_toi_da": 1,
    "luachon": [
      {"id": "DM_YES", "noidung": "Có thường xuyên khô miệng", "trongso": 3.0, "tag": "XEROSTOMIA"},
      {"id": "DM_NO", "noidung": "Không, khoang miệng tiết nước bọt bình thường", "trongso": 0.0, "tag": "NORMAL_SALIVA"}
    ]
  },
  {
    "id": "Q_SELF_RATE",
    "cauhoi": "Anh/chị tự đánh giá mức độ mùi hơi thở của mình thế nào?",
    "nhom": "ODOR",
    "trongso": 1.0,
    "so_cau_toi_da": 1,
    "luachon": [
      {"id": "SR_0", "noidung": "Bình thường", "trongso": 0.0, "tag": "LEVEL_0"},
      {"id": "SR_1", "noidung": "Hôi nhẹ", "trongso": 1.0, "tag": "LEVEL_1"},
      {"id": "SR_2", "noidung": "Hôi trung bình", "trongso": 2.0, "tag": "LEVEL_2"},
      {"id": "SR_3", "noidung": "Hôi nặng", "trongso": 3.0, "tag": "LEVEL_3"}
    ]
  }
]
''';

  static List<Question>? _cachedQuestions;

  static List<Question> get defaultQuestions =>
      _cachedQuestions ??= QuestionPackLoader.parse(defaultPackJson);

  static List<Question> loadQuestions() => defaultQuestions;

  static const List<String> _severityTitlesLut = <String>[
    'Không hôi (Hơi thở bình thường)',
    'Hôi 1 (Mức độ nhẹ)',
    'Hôi 2 (Mức độ trung bình)',
    'Hôi 3 (Mức độ cao - Cần khám)',
  ];

  static FullAssessmentResult createSampleResult({
    int level = 1,
    Set<String> selectedTags = const <String>{'GERD', 'TONGUE_CLEAN'},
  }) {
    final safeLevel = level.clamp(0, 3);
    final wtciRegions = <TongueRegionWTCI>[
      TongueRegionWTCI(
        regionIndex: 0,
        regionName: 'Vùng A · Cuống lưỡi trái',
        isBackRegion: true,
        coatingThicknessLevel: safeLevel >= 2 ? 3 : 2,
        coatingCoveragePercentage: 68.0,
      ),
      TongueRegionWTCI(
        regionIndex: 1,
        regionName: 'Vùng B · Cuống lưỡi giữa',
        isBackRegion: true,
        coatingThicknessLevel: safeLevel >= 2 ? 3 : 2,
        coatingCoveragePercentage: 75.0,
      ),
      TongueRegionWTCI(
        regionIndex: 2,
        regionName: 'Vùng C · Cuống lưỡi phải',
        isBackRegion: true,
        coatingThicknessLevel: safeLevel >= 2 ? 2 : 1,
        coatingCoveragePercentage: 60.0,
      ),
      const TongueRegionWTCI(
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
        coatingThicknessLevel: safeLevel >= 2 ? 2 : 1,
        coatingCoveragePercentage: 45.0,
      ),
      const TongueRegionWTCI(
        regionIndex: 5,
        regionName: 'Vùng F · Thân/Đầu lưỡi phải',
        isBackRegion: false,
        coatingThicknessLevel: 0,
        coatingCoveragePercentage: 10.0,
      ),
    ];

    const causes = <CauseContribution>[
      CauseContribution(
        causeName: 'Rêu vi khuẩn cuống lưỡi (WTCI)',
        category: 'Trong khoang miệng',
        contributionPercent: 65,
        description:
            'Lớp màng rêu sinh học tích tụ nhiều ở 1/3 sau lưỡi sản sinh khí lưu huỳnh VSC.',
      ),
      CauseContribution(
        causeName: 'Trào ngược & Giảm tiết nước bọt',
        category: 'Tiêu hóa & Chuyển hóa',
        contributionPercent: 20,
        description:
            'Dịch vị dạ dày và tình trạng khô khoang miệng tạo môi trường cho vi khuẩn kỵ khí phát triển.',
      ),
      CauseContribution(
        causeName: 'Thói quen vệ sinh kẽ răng',
        category: 'Thói quen chăm sóc',
        contributionPercent: 15,
        description:
            'Chưa kết hợp dụng cụ cạo lưỡi chuyên dụng và chỉ nha khoa thường xuyên.',
      ),
    ];

    final explanation = safeLevel == 0
        ? 'Kết quả phân tích từ AI cho thấy khoang miệng của bạn sạch sẽ, bề mặt lưỡi có màu hồng tự nhiên, các nhú lưỡi lộ rõ và không ghi nhận tình trạng ứ đọng rêu vi khuẩn. Duy trì thói quen vệ sinh hiện tại!'
        : 'Phân tích đa phương thức AI ghi nhận hơi thở có nguy cơ ở mức ${_severityTitlesLut[safeLevel]}. Vùng rêu lưỡi tập trung chủ yếu ở khu vực cuống lưỡi (Vùng A & B chiếm 75% diện tích). Kết hợp với biểu hiện khô rát khoang miệng và tiền sử trào ngược, vi khuẩn kỵ khí phân giải protein thành khí VSC bay hơi. Tình trạng này có thể cải thiện rõ rệt bằng quy trình vệ sinh lưỡi chuẩn y khoa kết hợp kiểm soát trào ngược.';

    final recommendation = safeLevel >= 2
        ? 'Bạn nên đặt lịch khám chuyên khoa Răng - Hàm - Mặt để lấy cao răng và kiểm tra nướu định kỳ, đồng thời điều trị dứt điểm tình trạng trào ngược dạ dày nếu có.'
        : 'Thực hiện cạo lưỡi 1 lần mỗi sáng sau khi ngủ dậy, uống đủ 2 lít nước mỗi ngày để giảm khô miệng, và hạn chế dùng thực phẩm nồng mùi.';

    return FullAssessmentResult(
      severityLevel: safeLevel,
      severityTitle: _severityTitlesLut[safeLevel],
      qualityCheck: const CameraQualityAssessment(
        isSharp: true,
        sharpnessScore: 92.0,
        isLightingGood: true,
        brightnessScore: 155.0,
        isAlignedProperly: true,
        alignmentMessage: 'Lưỡi nằm đúng trọng tâm vùng nhận diện chuẩn',
        isStable: true,
      ),
      tongueRegions: wtciRegions,
      causeAnalysis: causes,
      aiExplanation: explanation,
      personalizedRecommendation: recommendation,
      tongueBrushingGuide: const TongueBrushingGuide(),
      recommendedSpecialty: safeLevel >= 2 ? 'DENTAL_RHM' : 'SELF_CARE',
      nextRecheckDays: safeLevel >= 2 ? 5 : 7,
      treatmentAdviceSteps: <String>[
        if (safeLevel >= 2)
          'Đặt lịch khám chuyên khoa Răng – Hàm – Mặt để cạo vôi răng và kiểm tra nướu định kỳ.',
        'Tăng thời gian chải răng lên 2–3 phút mỗi lần (2 lần/ngày sáng và tối) kết hợp kem đánh răng chứa Fluoride.',
        'Chải lưỡi nhẹ nhàng 3 đợt từ cuống ra đầu lưỡi vào mỗi buổi sáng sau khi ngủ dậy.',
        'Uống đủ 2 lít nước mỗi ngày, dùng chỉ nha khoa buổi tối và đánh giá lại sau ${safeLevel >= 2 ? 5 : 7} ngày.',
      ],
    );
  }
}
