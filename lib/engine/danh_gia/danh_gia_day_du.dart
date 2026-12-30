part of '../tinh_diem_va_tu_van.dart';

extension _FullAssessment on _Visit {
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
}
