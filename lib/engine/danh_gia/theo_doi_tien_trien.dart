part of '../tinh_diem_va_tu_van.dart';

extension _FollowUpAssessment on _Visit {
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
}
