import '../model/du_lieu_bang_hoi.dart';

/// Bảng hỏi ban đầu và theo dõi, bản ngày 24/12/2026.
abstract final class WeightedQuestionnaire {
  static const _health = QuestionSection.systemic;
  static const _care = QuestionSection.hygiene;
  static const _odor = QuestionSection.odor;
  static const _mouth = QuestionSection.oralSigns;

  static AnswerOption _o(String id, String label, [String tag = '']) =>
      AnswerOption(
        id: id,
        noidung: label,
        clinicalTag: tag,
        isExclusiveNone: id == 'none',
        requiresDetail: id == 'other' || id == 'allergy',
        detailPlaceholder: id == 'allergy'
            ? 'Ghi rõ tác nhân gây dị ứng'
            : 'Vui lòng ghi rõ',
      );

  static Question _q(
    String id,
    QuestionSection group,
    String prompt,
    List<AnswerOption> options, {
    bool multi = false,
    double max = 0,
    bool brush = false,
  }) => Question(
    id: 'BC_$id',
    cauhoi: prompt,
    nhom: group,
    trongso: max,
    luachon: List.unmodifiable(options),
    isBrushingOnly: brush,
    soCauToiDa: multi ? options.where((o) => !o.isExclusiveNone).length : 1,
  );

  static final _none = _o('none', 'Không có');
  static final _other = _o('other', 'Khác, ghi rõ');
  static final _brush = [
    _o('less', 'Dưới 2 lần/ngày', 'LOW_BRUSH'),
    _o('twice', '2 lần/ngày'),
    _o('more', 'Trên 2 lần/ngày'),
    _o('none', 'Không sử dụng bàn chải', 'NO_BRUSH'),
  ];
  static final _time = [
    _o('before', 'Buổi sáng ngay khi ngủ dậy'),
    _o('night', 'Buổi tối trước khi đi ngủ'),
    _o('meals', 'Sau mỗi bữa ăn'),
    _o('after', 'Sau khi ăn sáng'),
    _o('flexible', 'Thời điểm linh hoạt'),
  ];
  static final _signs = [
    _o('gum', 'Nướu sưng đỏ, chảy máu khi đánh răng', 'GINGIVITIS'),
    _o('calculus', 'Răng lung lay hoặc có cao răng', 'PERIODONTITIS'),
    _o('cavity', 'Răng sâu chưa chữa', 'CARIES'),
    _o('wisdom', 'Răng khôn đau nhức'),
    _o(
      'device',
      'Niềng răng, hàm giả, implant, mão răng, răng sứ hoặc veneer',
      'DENTAL_APPLIANCE',
    ),
    _o('lesion', 'Vết loét, tổn thương hoại tử hoặc khối nhô bất thường'),
    _o(
      'dry',
      'Khô rát miệng, thiếu nước bọt hoặc khó nuốt thức ăn',
      'XEROSTOMIA',
    ),
    _o('none', 'Không có vấn đề nào'),
  ];
  static final _med = _o(
    'dryMed',
    'Thuốc hạ huyết áp, an thần hoặc lợi tiểu',
    'MEDICATION_DRY_MOUTH',
  );
  static final _change = [
    _o('better', 'Giảm rõ rệt'),
    _o('slight', 'Giảm nhẹ'),
    _o('same', 'Không thay đổi'),
    _o('worse', 'Nặng hơn so với trước'),
  ];

  /// Giữ mã câu cũ để lịch sử và quy tắc tính điểm vẫn khớp.
  static final List<Question> questions = List.unmodifiable([
    _q(
      'Q1',
      _health,
      'Bạn đang hoặc đã từng gặp vấn đề tiêu hóa nào?',
      [
        _o('reflux', 'Trào ngược hoặc ợ chua', 'GERD'),
        _o('gastritis', 'Viêm dạ dày hoặc nhiễm H. pylori', 'HP'),
        _o('ibd', 'Viêm ruột (IBD)'),
        _o('indigestion', 'Khó tiêu, chậm tiêu'),
        _none,
        _other,
      ],
      multi: true,
      max: 3,
    ),
    _q(
      'Q2',
      _health,
      'Bạn đang hoặc đã từng gặp vấn đề tai mũi họng hay hô hấp nào?',
      [
        _o(
          'sinus',
          'Viêm xoang, viêm mũi dị ứng hoặc chảy dịch mũi sau',
          'SINUS',
        ),
        _o('tonsil', 'Viêm hoặc sỏi amidan', 'TONSIL'),
        _o('nose', 'Bệnh lý mũi'),
        _o('lung', 'Bệnh lý phổi hoặc phế quản'),
        _none,
        _other,
      ],
      multi: true,
      max: 6.5,
    ),
    _q(
      'Q3',
      _health,
      'Bạn đang hoặc đã từng gặp vấn đề chuyển hóa hoặc nội tiết nào?',
      [
        _o('diabetes', 'Đái tháo đường, kể cả khi dùng insulin'),
        _o('renal', 'Suy thận, urê huyết hoặc hội chứng mùi cá'),
        _o('liver', 'Bệnh lý gan'),
        _none,
        _other,
      ],
      multi: true,
      max: 1.5,
    ),
    _q(
      'Q4',
      _health,
      'Bạn đang sử dụng những thuốc nào?',
      [
        _med,
        _o(
          'otherMed',
          'Kháng sinh, thuốc kháng axit dạ dày hoặc thuốc chứa lưu huỳnh',
        ),
        _o('none', 'Không dùng'),
        _other,
      ],
      multi: true,
      max: 2,
    ),
    _q(
      'Q5',
      _health,
      'Những yếu tố nào phù hợp với bạn hiện nay?',
      [
        _o('food', 'Thường ăn thực phẩm nồng mùi như hành, tỏi, gia vị mạnh'),
        _o('smoke', 'Sử dụng thuốc lá hoặc uống rượu bia'),
        _o('fast', 'Nhịn ăn kéo dài, bỏ bữa hoặc ăn kiêng nghiêm ngặt gần đây'),
        _o(
          'stress',
          'Căng thẳng, thức khuya hoặc có vấn đề về sức khỏe tâm thần',
        ),
        _o('allergy', 'Dị ứng, ghi rõ'),
        _o('none', 'Không có vấn đề nào'),
        _other,
      ],
      multi: true,
      max: 4.5,
    ),
    _q('Q6', _care, 'Bạn đi khám răng, lấy cao răng với tần suất nào?', [
      _o('regular', 'Từ 2 lần/năm'),
      _o('rare', 'Dưới 2 lần/năm'),
      _o('symptoms', 'Chỉ khi có bất thường hoặc bệnh nặng'),
      _o('never', 'Không bao giờ'),
    ], max: 2.5),
    _q('Q7', _care, 'Bạn chải răng bao nhiêu lần mỗi ngày?', _brush, max: 7),
    _q(
      'Q8',
      _care,
      'Bạn thường chải răng vào lúc nào?',
      _time,
      multi: true,
      max: 1.5,
      brush: true,
    ),
    _q('Q9', _care, 'Bạn sử dụng loại kem đánh răng nào?', [
      _o('fresh', 'Giúp hơi thở thơm mát hoặc kem thảo dược'),
      _o('gum', 'Bảo vệ nướu hoặc dành cho lợi viêm'),
      _o('sensitive', 'Chống ê buốt'),
      _o('white', 'Làm trắng răng'),
      _o('cavity', 'Ngừa sâu răng'),
      _o('unknown', 'Loại khác hoặc không rõ công dụng'),
    ], brush: true),
    _q('Q10', _care, 'Bạn thay bàn chải khi nào?', [
      _o('early', 'Dưới 3 tháng'),
      _o('regular', '3 tháng'),
      _o('late', 'Trên 3 đến 6 tháng'),
      _o('over', 'Trên 6 tháng hoặc chỉ khi lông bàn chải bị tòe, hư'),
    ], brush: true),
    _q(
      'Q11',
      _care,
      'Bạn dùng dụng cụ nào khác để vệ sinh răng miệng hằng ngày?',
      [
        _o('tongue', 'Cạo hoặc chải lưỡi', 'TONGUE_CLEAN'),
        _o('floss', 'Chỉ nha khoa hoặc bàn chải kẽ', 'FLOSS'),
        _o('rinse', 'Nước súc miệng'),
        _o('water', 'Tăm nước', 'WATER_FLOSS'),
        _o('none', 'Không sử dụng', 'NO_EXTRA_TOOLS'),
      ],
      multi: true,
      max: 10,
    ),
    _q('Q12', _odor, 'Lần đầu bạn nhận thấy mùi hơi thở là cách đây bao lâu?', [
      _o('weeks', 'Vài tuần'),
      _o('months', 'Vài tháng'),
      _o('years', 'Hơn 1 năm'),
      _o('never', 'Chưa từng có mùi hôi'),
    ]),
    _q('Q13', _odor, 'Bạn nhận biết mùi hơi thở qua đâu?', [
      _o('indirect', 'Cử chỉ của người khác như bịt mũi, quay mặt đi'),
      _o('self', 'Bản thân tự cảm nhận'),
      _o('told', 'Bạn bè, người thân hoặc bác sĩ nói trực tiếp'),
      _o('worried', 'Không cảm nhận được mùi nhưng vẫn lo lắng'),
    ]),
    _q('Q14', _odor, 'Bạn nhận thấy mùi rõ nhất khi nào?', [
      _o('morning', 'Sau khi thức dậy'),
      _o('hungry', 'Khi đói, khát nước hoặc mệt mỏi'),
      _o('always', 'Liên tục suốt cả ngày'),
      _o('talk', 'Khi nói chuyện với người khác'),
      _o('cycle', 'Trong kỳ kinh nguyệt hoặc khi mang thai'),
      _o('other', 'Thời điểm khác, ghi rõ'),
    ], multi: true),
    _q(
      'Q15',
      _mouth,
      'Hiện bạn gặp những vấn đề nào trong khoang miệng?',
      _signs,
      multi: true,
      max: 28,
    ),
    _q('Q16', _odor, 'Bạn tự đánh giá mức độ mùi hơi thở của mình thế nào?', [
      _o('none', 'Không có mùi'),
      _o('light', 'Nhẹ'),
      _o('medium', 'Trung bình'),
      _o('heavy', 'Nặng'),
    ]),
    _q(
      'Q17',
      _health,
      'Bố mẹ, anh chị em ruột của bạn có ai từng gặp những tình trạng nào sau đây?',
      [
        _o('odor', 'Hôi miệng kéo dài dù đã vệ sinh răng miệng kỹ'),
        _o('gum', 'Bệnh nha chu nặng hoặc rụng răng sớm'),
        _o(
          'genetic',
          'Bệnh chuyển hóa hoặc di truyền như hội chứng mùi cá (TMAU), đái tháo đường, bệnh gan hoặc thận',
        ),
        _o('none', 'Không có ai hoặc không rõ'),
      ],
      multi: true,
    ),
  ]);

  static final List<Question> followUpQuestions = List.unmodifiable([
    _q('R1', _odor, 'Đã bao lâu kể từ lần đánh giá gần nhất?', [
      _o('short', 'Dưới 1 tháng'),
      _o('mid', 'Từ 1 đến 3 tháng'),
      _o('long', 'Trên 3 tháng'),
    ]),
    _q('R2', _odor, 'Bạn đã thực hiện các gợi ý của ứng dụng đến đâu?', [
      _o('all', 'Đã thực hiện tốt tất cả khuyến nghị'),
      _o('maintained', 'Đã thực hiện và duy trì một vài khuyến nghị'),
      _o('some', 'Đã thực hiện nhưng không đều đặn'),
      _o('none', 'Chưa thực hiện khuyến nghị nào'),
    ]),
    _q('R3', _odor, 'Bạn tự đánh giá mức độ mùi hơi thở hiện tại thế nào?', [
      _o('none', 'Không có mùi'),
      _o('light', 'Nhẹ, chỉ nhận biết khi ghé sát'),
      _o('medium', 'Trung bình, nhận biết ở khoảng cách trò chuyện'),
      _o('heavy', 'Nặng, mùi nồng lan tỏa rộng'),
    ]),
    _q(
      'R4',
      _odor,
      'So với lần trước, bạn cảm nhận hơi thở thay đổi thế nào?',
      [..._change, _o('unknown', 'Không tự cảm nhận được')],
    ),
    _q('R5', _odor, 'Người xung quanh phản hồi thế nào?', [
      _o('none', 'Không còn ai phàn nàn hoặc bịt mũi'),
      _o('sometimes', 'Thỉnh thoảng vẫn có người nhắc nhở'),
      _o('often', 'Vẫn có phản hồi thường xuyên như trước'),
      _o('unknown', 'Không có phản hồi hoặc không rõ'),
    ]),
    _q(
      'R6',
      _odor,
      'Nếu được xác nhận hơi thở không còn mùi, bạn có còn lo lắng hoặc né tránh giao tiếp không?',
      [
        _o('no', 'Không còn lo lắng'),
        _o('unsure', 'Vẫn còn phân vân'),
        _o('yes', 'Vẫn thường xuyên lo lắng'),
      ],
    ),
    _q(
      'R7',
      _mouth,
      'Hiện bạn còn gặp những vấn đề nào trong khoang miệng?',
      _signs,
      multi: true,
    ),
    _q(
      'R8',
      _care,
      'Bạn làm sạch kẽ răng bằng chỉ nha khoa, tăm nước hoặc bàn chải kẽ bao lâu một lần?',
      [
        _o('daily', 'Hằng ngày', 'FLOSS'),
        _o('sometimes', 'Thỉnh thoảng'),
        _o('rare', 'Hiếm khi'),
        _o('none', 'Không sử dụng'),
      ],
    ),
    _q('R9', _care, 'Bạn chải răng bao nhiêu lần mỗi ngày?', _brush),
    _q(
      'R10',
      _care,
      'Bạn thường chải răng vào lúc nào?',
      _time,
      multi: true,
      brush: true,
    ),
    _q('R11', _health, 'Bạn đang duy trì hoặc mới dùng thuốc nào?', [
      _med,
      _o('otherMed', 'Kháng sinh, omeprazole hoặc thuốc chứa lưu huỳnh'),
      _o('none', 'Không dùng thêm thuốc mới'),
      _o('other', 'Thuốc khác, ghi rõ'),
    ], multi: true),
    _q('R12', _health, 'Những thay đổi nào phù hợp với bạn từ lần trước?', [
      _o('food', 'Đã giảm hoặc ngừng ăn thực phẩm nồng mùi'),
      _o('smoke', 'Đã giảm hoặc ngừng thuốc lá, rượu bia'),
      _o('fast', 'Đã giảm hoặc ngừng nhịn ăn, bỏ bữa, ăn kiêng nghiêm ngặt'),
      _o('stress', 'Đã giảm căng thẳng hoặc thức khuya'),
      _o('cycle', 'Đã qua kỳ kinh nguyệt hoặc thai kỳ'),
      _o('none', 'Không có thay đổi'),
    ], multi: true),
    _q(
      'R13',
      _health,
      'So với lần kiểm tra trước, tình trạng bệnh toàn thân của bạn thế nào?',
      [
        _o('better', 'Cải thiện rõ rệt'),
        _o('slight', 'Cải thiện nhẹ'),
        ..._change.skip(2),
        _o('unknown', 'Không rõ hoặc chưa kiểm tra lại'),
      ],
    ),
  ]);

  // Các điều kiện cố định trong một lượt, lấy từ đúng người và đúng chu kỳ.
  static List<Question> forPerson({
    required bool followUp,
    required String gender,
    Map<String, Set<String>> baseline = const {},
  }) {
    final hasIllness = const [
      'BC_Q1',
      'BC_Q2',
      'BC_Q3',
    ].any((id) => baseline[id]?.any((value) => value != 'none') == true);
    final showCycle =
        gender == 'female' &&
        (!followUp || baseline['BC_Q14']?.contains('cycle') == true);
    return [
      for (final q in followUp ? followUpQuestions : questions)
        if (q.id != 'BC_R13' || hasIllness)
          if (!showCycle && (q.id == 'BC_Q14' || q.id == 'BC_R12'))
            _withoutCycle(q)
          else
            q,
    ];
  }

  static Question _withoutCycle(Question question) {
    final options = question.luachon.where((o) => o.id != 'cycle').toList();
    return Question(
      id: question.id,
      nhom: question.nhom,
      cauhoi: question.cauhoi,
      trongso: question.trongso,
      luachon: List.unmodifiable(options),
      soCauToiDa: options.where((o) => !o.isExclusiveNone).length,
    );
  }

  // Câu phụ luôn nằm sau câu quyết định có cần hỏi hay không.
  static List<Question> visible(
    List<Question> form,
    Map<String, Set<String>> answers,
  ) {
    bool has(String id, String value) => answers[id]?.contains(value) == true;
    return form
        .where(
          (q) => switch (q.id) {
            'BC_Q8' || 'BC_Q9' || 'BC_Q10' => !has('BC_Q7', 'none'),
            'BC_Q13' || 'BC_Q14' => !has('BC_Q12', 'never'),
            'BC_R6' => has('BC_R5', 'none'),
            'BC_R10' => !has('BC_R9', 'none'),
            _ => true,
          },
        )
        .toList(growable: false);
  }

  // Những mục chung một dòng điểm trong bảng chỉ được cộng một lần.
  static Map<String, double> points(Map<String, Set<String>> answers) {
    bool has(int n, String id) => answers['BC_Q$n']?.contains(id) == true;
    bool any(int n, List<String> ids) => ids.any((id) => has(n, id));
    double add(bool enabled, double points) => enabled ? points : 0;
    return {
      'BC_Q1':
          add(has(1, 'reflux'), 2) +
          add(any(1, ['gastritis', 'indigestion']), 1),
      'BC_Q2':
          add(has(2, 'tonsil'), 3.5) +
          add(any(2, ['sinus', 'nose']), 2) +
          add(has(2, 'lung'), 1),
      'BC_Q3': add(any(3, ['diabetes', 'renal', 'liver']), 1.5),
      'BC_Q4': add(has(4, 'dryMed'), 1.2) + add(has(4, 'otherMed'), .8),
      'BC_Q5':
          add(has(5, 'smoke'), 2) +
          add(has(5, 'fast'), 1) +
          add(has(5, 'food'), 1) +
          add(has(5, 'stress'), .5),
      'BC_Q6': has(6, 'never')
          ? 2.5
          : has(6, 'symptoms')
          ? 1.5
          : add(has(6, 'rare'), .5),
      'BC_Q7': has(7, 'none') ? 7 : add(has(7, 'less'), 4.5),
      'BC_Q8': add(
        any(7, ['twice', 'more']) &&
            has(8, 'before') &&
            !any(8, ['meals', 'after']),
        1.5,
      ),
      'BC_Q11': answers['BC_Q11']?.isNotEmpty == true
          ? add(!has(11, 'tongue'), 5) + add(!any(11, ['floss', 'water']), 5)
          : 0,
      'BC_Q15':
          add(has(15, 'gum'), 9) +
          add(has(15, 'calculus'), 8) +
          add(has(15, 'dry'), 6) +
          add(any(15, ['cavity', 'wisdom']), 2.5) +
          add(has(15, 'device'), 1.5) +
          add(has(15, 'lesion'), 1),
    };
  }
}
