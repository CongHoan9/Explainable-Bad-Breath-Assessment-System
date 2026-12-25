import '../data/database/du_lieu_cham_soc.dart';
import '../data/history/du_lieu_lich_su.dart';
import '../data/bang_hoi_va_trong_so.dart';
import '../model/nguoi_duoc_danh_gia.dart';
import '../model/du_lieu_bang_hoi.dart';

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

  static const _lesion =
      'Ưu tiên khám Răng Hàm Mặt sớm để kiểm tra vết loét hoặc khối bất thường. Đừng chờ đến lần đánh giá tiếp theo.';
  static const _dry =
      'Nếu khô miệng, hãy nhấp nước thường xuyên. Trao đổi với bác sĩ nếu khó nuốt hoặc nghi thuốc gây khô miệng. Không tự ý ngừng thuốc.';
  static const _hygiene =
      'Chải răng khoảng 2 phút, ít nhất hai lần mỗi ngày, gồm buổi tối trước khi ngủ. Dùng kem có fluor và làm sạch kẽ răng hằng ngày.';
  static const _clean =
      'Làm sạch lưỡi nhẹ nhàng mỗi ngày, kéo dụng cụ từ sau ra trước trong giới hạn dễ chịu. Không ấn mạnh.';
  static const _maintain =
      'Duy trì làm sạch lưỡi nhẹ nhàng mỗi ngày, tránh chà xát mạnh.';
  static const _confirm =
      'Cử chỉ của người khác chưa đủ xác nhận hơi thở có mùi. Nếu còn lo, bạn có thể nhờ nha sĩ đánh giá trực tiếp hoặc hỏi về đo khí hơi thở.';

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

  FullAssessmentResult initial() {
    final scores = WeightedQuestionnaire.points(answers);
    // Nhóm khoang miệng tối đa 45 điểm, nhóm còn lại tối đa 20 điểm.
    final oral = [
      7,
      8,
      11,
      15,
    ].fold<double>(0, (sum, n) => sum + scores['BC_Q$n']!);
    final extra = [
      1,
      2,
      3,
      4,
      5,
      6,
    ].fold<double>(0, (sum, n) => sum + scores['BC_Q$n']!);
    // Thiếu điểm ảnh thì chưa xếp mức. Chỉ làm tròn sau khi cộng.
    final total = image == null ? null : (image! + oral + extra).round();
    final level = switch (total) {
      null || <= 20 => 0,
      <= 45 => 1,
      <= 70 => 2,
      _ => 3,
    };
    final title = total == null
        ? 'Chưa đủ dữ liệu ảnh để xếp mức'
        : const [
            'Nguy cơ thấp',
            'Nguy cơ trung bình',
            'Nguy cơ cao',
            'Nguy cơ rất cao',
          ][level];
    final intro = total == null
        ? 'Hãy chụp lại ảnh để hoàn tất đánh giá.'
        : const [
            'Cảm ơn bạn đã chủ động kiểm tra hơi thở. Hãy duy trì việc chăm sóc và lưu ý những dấu hiệu bạn đã khai.',
            'Bạn có thể bắt đầu từ những thay đổi nhỏ trong cách vệ sinh và thói quen hằng ngày.',
            'Có một số yếu tố đáng lưu ý. Bạn nên sắp xếp khám để tìm hiểu nguyên nhân.',
            'Nhiều yếu tố cùng xuất hiện. Bạn nên sớm trao đổi trực tiếp với bác sĩ để được kiểm tra.',
          ][level];
    final timing = answers['BC_Q14'] ?? const <String>{};
    final transient =
        timing.isNotEmpty && timing.every(const {'morning', 'hungry'}.contains);
    final worried = q(16, 'heavy') && q(13, 'indirect');
    final missingTongue = answers.containsKey('BC_Q11') && !q(11, 'tongue');
    final missingFloss = !q(11, 'floss') && !q(11, 'water');
    final lesion = q(15, 'lesion');
    final ent = q(2, 'sinus') || q(2, 'nose') || q(2, 'tonsil');
    final digestive = positive('BC_Q1');
    final referrals = [
      if (ent) 'Tai Mũi Họng',
      if (q(2, 'lung')) 'Hô hấp',
      if (digestive) 'Tiêu hóa',
      if (positive('BC_Q3')) 'Nội khoa hoặc Nội tiết',
    ];
    final dental =
        positive('BC_Q15') ||
        positive('BC_Q6') && !q(6, 'regular') ||
        q(12, 'months') ||
        q(12, 'years') ||
        oral >= 20;
    final factors = signs('BC_Q15');
    // Bảng điều kiện chi tiết dùng <20 cho L1. Như vậy không bị hở dải 18–19,9.
    // Xét theo thứ tự ưu tiên để chọn một lời giải thích chính.
    final (branch, reason) = switch (image) {
      null => ('Chưa đủ dữ liệu', photo),
      >= 18 when oral >= 20 => (
        'Hỗn hợp trong miệng',
        '$photo Cần chú ý cả rêu lưỡi và tình trạng răng, nướu.',
      ),
      >= 18 when missingTongue => (
        'Rêu lưỡi',
        '$photo Đây là yếu tố nổi bật trên ảnh.',
      ),
      < 18 when oral >= 20 && positive('BC_Q15') => (
        'Răng và nha chu',
        'Các dấu hiệu trong miệng và thói quen vệ sinh cần được ưu tiên kiểm tra.',
      ),
      < 12 when oral < 15 && extra >= 8 => (
        'Ngoài khoang miệng',
        'Hãy xem lại bệnh nền, thuốc và thói quen vì các yếu tố này có thể liên quan đến mùi hơi thở.',
      ),
      _ when total! <= 15 && (transient || worried) => (
        'Mùi theo thời điểm hoặc lo lắng',
        transient
            ? 'Bạn nhận thấy mùi rõ hơn lúc mới ngủ dậy hoặc khi đói, khát. Hãy theo dõi xem mùi có kéo dài không.'
            : 'Bạn tự cảm nhận mùi nặng dù mới chỉ dựa vào cử chỉ của người khác.',
      ),
      _ => (
        'Theo dõi thêm',
        '$photo Chưa đủ căn cứ để xác định một yếu tố nổi trội.',
      ),
    };
    final specialty = dental
        ? RecommendedSpecialty.dentalRhm
        : ent
        ? RecommendedSpecialty.ent
        : digestive
        ? RecommendedSpecialty.gastro
        : level >= 2
        ? RecommendedSpecialty.dentalRhm
        : RecommendedSpecialty.selfCare;
    final habits = [
      if (q(5, 'smoke')) 'giảm thuốc lá và rượu bia',
      if (q(5, 'food')) 'hạn chế thực phẩm nồng mùi',
      if (q(5, 'fast')) 'ăn đúng bữa',
      if (q(5, 'stress')) 'sắp xếp thời gian nghỉ ngơi',
    ];
    final onset = q(12, 'months')
        ? 'vài tháng'
        : q(12, 'years')
        ? 'hơn một năm'
        : q(12, 'weeks')
        ? 'vài tuần'
        : '';
    return _result(
      level: level,
      title: title,
      intro: intro,
      branch: branch,
      explanation: [
        if (!reason.contains(photo)) photo,
        reason,
        factors,
        if (onset.isNotEmpty) 'Bạn bắt đầu nhận thấy mùi cách đây $onset.',
        if (q(17, 'gum') || q(17, 'genetic')) 'Lưu ý khi đi khám vì gia đình có tiền sử nha chu hoặc bệnh chuyển hóa, di truyền.',
      ],
      steps: [
        level == 0 && total != null
            ? 'Bạn có thể theo dõi từng thay đổi nhỏ, không cần quá lo về một lần đo.'
            : 'Hãy bắt đầu từng bước. Bạn có thể trao đổi với nha sĩ về những điều còn băn khoăn.',
        if (worried) _confirm,
        if (q(13, 'worried'))
          'Nếu còn lo lắng, bạn có thể nhờ nha sĩ đánh giá hơi thở trực tiếp.',
        if (image != null || missingTongue)
          highCoating || missingTongue ? _clean : _maintain,
        if (dental && !lesion)
          'Hẹn nha sĩ kiểm tra răng, nướu và đánh giá nhu cầu lấy cao răng.',
        if (q(15, 'device'))
          'Hỏi nha sĩ cách làm sạch khí cụ hoặc phục hình đang dùng.',
        _hygiene,
        if (missingFloss)
          'Bạn có thể bắt đầu với chỉ nha khoa hoặc bàn chải kẽ.',
        if (q(9, 'sensitive') || q(9, 'gum') || q(15, 'gum'))
          'Hỏi nha sĩ về kem đánh răng phù hợp với tình trạng răng và nướu.',
        if (q(10, 'late') || q(10, 'over')) 'Kiểm tra và thay bàn chải sau khoảng 3 tháng hoặc sớm hơn khi lông bị tòe.',
        if (referrals.isNotEmpty)
          'Nếu triệu chứng vẫn còn, trao đổi với bác sĩ ${referrals.join(', ')} về tiền sử đã khai.',
        if (q(4, 'dryMed') || q(15, 'dry')) _dry,
        if (q(4, 'otherMed') || q(4, 'other'))
          'Mang danh sách thuốc đang dùng khi đi khám.',
        if (habits.isNotEmpty)
          'Trong 7 ngày tới, hãy thử ${habits.join(', ')}.'
        else if (transient || q(14, 'cycle'))
          'Uống nước đều, ăn đúng giờ và ghi lại thời điểm xuất hiện mùi.',
        if (positive('BC_Q17'))
          'Hãy cho nha sĩ biết về tiền sử gia đình khi đi khám.',
      ],
      recommendation: lesion
          ? _lesion
          : dental || level >= 2
          ? 'Bạn nên sắp xếp khám Răng Hàm Mặt để được kiểm tra trực tiếp.'
          : referrals.isNotEmpty
          ? 'Nếu còn triệu chứng, hãy trao đổi với bác sĩ ${referrals.join(', ')}.'
          : 'Duy trì khám nha khoa định kỳ. Nếu mùi kéo dài, hãy hẹn nha sĩ.',
      specialty: specialty,
      redFlag: lesion,
      oral: oral,
      extra: extra,
    );
  }

  // Lượt theo dõi so sánh tiến triển và không tạo tổng điểm mới.
  FullAssessmentResult followUp(
    AssessmentHistorySummary previous,
    int daysUntilFull,
  ) {
    // Khoảng thời gian tự khai chỉ dùng để phản hồi, không đổi chu kỳ.
    final interval = !answers.containsKey('BC_R1') || r(1, 'short')
        ? 'dưới một tháng'
        : r(1, 'mid')
        ? 'một đến ba tháng'
        : 'hơn ba tháng';
    final worried = r(5, 'none') && (r(6, 'yes') || r(6, 'unsure'));
    final noOdorWorried = r(3, 'none') && worried;
    final improved =
        r(4, 'better') &&
        (r(3, 'none') || r(3, 'light')) &&
        image != null &&
        !highCoating;
    final unchanged = r(4, 'same') || r(4, 'worse') || r(2, 'none');
    final some = r(2, 'maintained') || r(2, 'some');
    final (branch, title, intro) = switch (true) {
      _ when noOdorWorried => (
        'R4',
        'Hết mùi theo tự đánh giá, còn lo lắng',
        'Bạn và người xung quanh đều không còn ghi nhận mùi. Hãy dành thời gian để lấy lại sự tự tin khi giao tiếp.',
      ),
      _ when unchanged => (
        'R3',
        r(4, 'worse')
            ? 'Bạn nhận thấy mùi nặng hơn'
            : r(4, 'same')
            ? 'Bạn chưa thấy thay đổi'
            : 'Chưa bắt đầu kế hoạch',
        'Cảm ơn bạn đã chia sẻ. Hãy cùng xem lại những bước chăm sóc còn khó thực hiện và các dấu hiệu cần kiểm tra.',
      ),
      _ when improved => (
        'R1',
        'Bạn ghi nhận cải thiện rõ',
        'Bạn cảm thấy mùi đã giảm rõ rệt và điểm rêu lưỡi dưới ngưỡng lưu ý. Hãy duy trì những việc bạn đang làm tốt.',
      ),
      _ when r(4, 'slight') => (
        'R2',
        'Bạn ghi nhận cải thiện nhẹ',
        r(2, 'all') ? 'Bạn đã duy trì các gợi ý và bắt đầu thấy thay đổi.' : 'Bạn đã áp dụng một phần gợi ý và bắt đầu thấy thay đổi. Hãy chọn thêm một việc có thể duy trì hằng ngày.',
      ),
      _ => (
        'Theo dõi',
        r(4, 'unknown') ? 'Chưa rõ tiến triển' : 'Bạn ghi nhận mùi giảm',
        'Hãy đối chiếu cảm nhận của bạn với ảnh lưỡi và các phản hồi gần đây.',
      ),
    };
    // Giữ mốc của lần đầy đủ dù đã có nhiều lượt theo dõi.
    final baseline =
        previous.baselinePosteriorCoverage ??
        (previous.isFollowUp ? null : previous.posteriorCoverage);
    final lesion = r(7, 'lesion');
    final dental =
        positive('BC_R7') ||
        r(4, 'worse') ||
        r(5, 'often') ||
        r(3, 'heavy') ||
        r(4, 'same') && !r(3, 'none');
    final poorBrush = r(9, 'less') || r(9, 'none');
    final poorFloss = !r(8, 'daily');
    final bedtime = !r(10, 'night');
    final dry = r(11, 'dryMed') || r(7, 'dry');
    final systemic = r(13, 'same') || r(13, 'worse');
    final changes = [
      if (r(12, 'smoke')) 'thuốc lá hoặc rượu bia',
      if (r(12, 'food')) 'thực phẩm nồng mùi',
      if (r(12, 'fast')) 'bỏ bữa hoặc nhịn ăn',
      if (r(12, 'stress')) 'căng thẳng hoặc thức khuya',
    ];
    final selfRating = r(3, 'none')
        ? 'không có mùi'
        : r(3, 'light')
        ? 'nhẹ'
        : r(3, 'medium')
        ? 'trung bình'
        : 'nặng';
    return _result(
      previous: previous,
      baseline: baseline,
      // Mức tự báo cáo chỉ dùng cho ưu tiên chăm sóc, không so với thang nguy cơ.
      level: r(3, 'heavy')
          ? 3
          : r(3, 'medium')
          ? 2
          : r(3, 'light')
          ? 1
          : 0,
      title: title,
      intro: 'Cảm ơn bạn đã quay lại sau $interval. $intro',
      branch: 'Tái đánh giá · $branch',
      explanation: [
        'Mức mùi bạn tự đánh giá hiện tại là $selfRating.',
        if (r(5, 'sometimes'))
          'Thỉnh thoảng bạn vẫn nhận được góp ý về hơi thở.',
        if (r(5, 'often'))
          'Người xung quanh vẫn thường xuyên góp ý về hơi thở.',
        if (some || r(2, 'none'))
          'Một số bước chăm sóc chưa được thực hiện đầy đủ.',
        photo,
        if (baseline != null && coverage != null)
          'Lần đánh giá đầy đủ ghi nhận ${pct(baseline)}. Chênh lệch hiện tại là ${coverage! > baseline ? '+' : ''}${(coverage! - baseline).toStringAsFixed(1).replaceAll('.', ',')} điểm phần trăm.',
        if (previous.isFollowUp &&
            previous.posteriorCoverage != null &&
            coverage != null)
          'Lần theo dõi gần nhất ghi nhận ${pct(previous.posteriorCoverage!)}.',
        if (highCoating) 'Vùng sau lưỡi vẫn cần chú ý.',
        signs('BC_R7'),
        if (poorBrush) 'Bạn chưa chải răng đủ hai lần mỗi ngày.',
        if (poorFloss) 'Bạn chưa làm sạch kẽ răng hằng ngày.',
        if (r(11, 'dryMed')) 'Thuốc bạn khai có thể liên quan đến khô miệng.',
        if (systemic) 'Bạn cho biết bệnh toàn thân chưa cải thiện.',
        if (r(13, 'better') || r(13, 'slight'))
          'Bạn ghi nhận bệnh nền đã cải thiện.',
      ],
      steps: [
        worried
            ? 'Phản hồi tích cực từ người xung quanh có thể giúp bạn tự tin hơn. Nếu còn lo, hãy hỏi nha sĩ về đánh giá trực tiếp hoặc đo khí hơi thở.'
            : 'Bạn có thể tiến từng bước và nhờ người tin cậy phản hồi khi thấy cần thiết.',
        if (image != null) highCoating ? _clean : _maintain,
        if (dental && !lesion)
          'Đặt lịch khám Răng Hàm Mặt để kiểm tra những vấn đề còn tồn tại.',
        if (r(2, 'some') || r(2, 'none'))
          'Bạn có thể đặt lời nhắc hằng ngày trong Lịch chăm sóc.',
        if (poorFloss) 'Đặt chỉ nha khoa hoặc tăm nước cạnh bàn chải để dễ nhớ dùng mỗi tối.',
        if (poorBrush || poorFloss || bedtime) _hygiene else 'Duy trì chải răng và vệ sinh kẽ răng hằng ngày, tái khám định kỳ theo hẹn.',
        if (dry) _dry,
        if (r(11, 'otherMed') || r(11, 'other'))
          'Khi đi khám, hãy mang danh sách thuốc đang dùng hoặc mới dùng.',
        if (systemic)
          'Liên hệ bác sĩ đang theo dõi bệnh nền để được kiểm tra và tư vấn.',
        if (changes.isNotEmpty)
          'Bạn đã giảm ${changes.join(', ')}. Hãy tiếp tục duy trì thay đổi này.'
        else if (r(12, 'none'))
          'Nếu có thói quen ảnh hưởng đến hơi thở, hãy chọn một việc để thay đổi, như ăn đúng bữa hoặc giảm thuốc lá.',
      ],
      recommendation: lesion
          ? _lesion
          : dental
          ? 'Hãy hẹn nha sĩ để được kiểm tra trực tiếp.'
          : systemic
          ? 'Hãy trao đổi với bác sĩ đang theo dõi bạn.'
          : 'Tiếp tục ghi nhận thay đổi của hơi thở và duy trì lịch khám định kỳ.',
      specialty: dental || r(3, 'medium')
          ? RecommendedSpecialty.dentalRhm
          : RecommendedSpecialty.selfCare,
      redFlag: lesion,
      days: daysUntilFull.clamp(1, QuestionnaireCycle.lengthDays),
    );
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
