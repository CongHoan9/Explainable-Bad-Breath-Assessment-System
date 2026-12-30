import '../../model/du_lieu_bang_hoi.dart';

abstract final class QuestionnaireBranching {
  // Các điều kiện cố định trong một lượt, lấy từ đúng người và đúng chu kỳ.
  static List<Question> forPerson({
    required List<Question> form,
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
      for (final q in form)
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
}
