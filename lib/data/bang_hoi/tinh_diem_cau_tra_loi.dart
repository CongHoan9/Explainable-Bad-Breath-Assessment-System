abstract final class QuestionnaireScoring {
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
