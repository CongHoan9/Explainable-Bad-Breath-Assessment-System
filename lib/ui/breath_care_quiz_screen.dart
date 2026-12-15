import 'package:material_ui/material_ui.dart';

import '../data/weighted_questionnaire.dart';
import '../data/history/assessment_history_models.dart';
import '../model/questionnaire_models.dart';
import 'components/screen_entrance.dart';
import 'theme/breath_care_theme.dart';

/// Sau 14 ngày ưu tiên theo dõi. Người dùng vẫn có thể khai lại toàn bộ.
Future<bool?> chooseQuestionnaire(
  BuildContext context,
  AssessmentHistorySummary previous,
) {
  final days = DateTime.now()
      .difference(DateTime.fromMillisecondsSinceEpoch(previous.timestamp))
      .inDays;
  final due = days >= 14;
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Đánh giá cho ${previous.person!.name}'),
      content: SingleChildScrollView(
        child: Text(
          [
            'Lần gần nhất lúc ${previous.formattedDate}.',
            due
                ? 'Đã đến mốc theo dõi. Bảng hỏi quay lại giúp so sánh ảnh và ghi nhận những thay đổi.'
                : 'Mốc theo dõi là sau 14 ngày. Bạn có thể cập nhật sớm hoặc làm lại bảng hỏi đầy đủ.',
            'Chọn bảng đầy đủ nếu muốn tính lại điểm nguy cơ trên thang 100.',
          ].join('\n\n'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, !due),
          child: Text(due ? 'Làm lại bảng đầy đủ' : 'Theo dõi sớm'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, due),
          child: Text(due ? 'Bảng hỏi quay lại' : 'Bảng hỏi đầy đủ'),
        ),
      ],
    ),
  );
}

/// Logic chọn / bỏ chọn đáp án tuân thủ luật độc quyền và số câu tối đa
Set<String> toggleSelection({
  required Question question,
  required Set<String> currentSelections,
  required AnswerOption toggledOption,
}) {
  final result = Set<String>.from(currentSelections);

  if (question.soCauToiDa == 1) {
    return <String>{toggledOption.id};
  }

  if (toggledOption.isExclusiveNone) {
    if (result.contains(toggledOption.id)) {
      return <String>{};
    }
    return <String>{toggledOption.id};
  }

  for (final opt in question.luachon) {
    if (opt.isExclusiveNone) {
      result.remove(opt.id);
    }
  }

  if (result.contains(toggledOption.id)) {
    result.remove(toggledOption.id);
  } else if (result.length < question.soCauToiDa) {
    result.add(toggledOption.id);
  }

  return result;
}

/// Màn hình Bảng câu hỏi đánh giá yếu tố nguy cơ lâm sàng (BreathCare Quiz Screen)
/// Cải tiến theo kết quả thảo luận:
/// 1. Cho phép nhấn "Câu tiếp theo" tự do (không chặn khi tạm bỏ qua câu hỏi).
/// 2. Thanh danh sách trên Header hiển thị rõ câu đã chọn / câu chưa chọn và cho phép nhảy câu.
/// 3. Bảng tổng hợp toàn bộ câu hỏi & đáp án đã chọn khi qua câu hỏi cuối cùng.
/// 4. Bắt buộc chọn đủ tất cả câu hỏi hợp lệ — nếu thiếu, nút Gửi (Submit) bị vô hiệu hóa.
class BreathCareQuizScreen extends StatefulWidget {
  final List<Question>? questions;
  final VoidCallback onBack;
  final bool isAnalyzingCoating;
  final bool isSaving;
  final String? assessedPersonLabel;
  final VoidCallback? onRetryCoating;
  final String? retakePhotoReason;
  final VoidCallback? onRetakePhoto;
  final ValueChanged<Map<String, Set<String>>> onCompleteQuiz;
  final void Function(
    Map<String, Set<String>> answers,
    Map<String, String> details,
  )?
  onCompleteQuizWithDetails;

  const BreathCareQuizScreen({
    super.key,
    this.questions,
    required this.onBack,
    this.isAnalyzingCoating = false,
    this.isSaving = false,
    this.assessedPersonLabel,
    this.onRetryCoating,
    this.retakePhotoReason,
    this.onRetakePhoto,
    required this.onCompleteQuiz,
    this.onCompleteQuizWithDetails,
  });

  @override
  State<BreathCareQuizScreen> createState() => _BreathCareQuizScreenState();
}

class _BreathCareQuizScreenState extends State<BreathCareQuizScreen> {
  late final List<Question> _form;
  late List<Question> _questions;
  final _detailInputs = <String, Map<String, String>>{};

  void _select(Question question, AnswerOption option) {
    final selected = toggleSelection(
      question: question,
      currentSelections: _answersState[question.id] ?? {},
      toggledOption: option,
    );
    _answersState[question.id] = selected;
    _detailInputs[question.id]?.removeWhere(
      (key, value) => !selected.contains(key),
    );
    _updateDetail(question);
    _questions = WeightedQuestionnaire.visible(_form, _answersState);
    for (final hidden in _form.where((q) => !_questions.contains(q))) {
      _answersState.remove(hidden.id);
      _detailInputs.remove(hidden.id);
      _detailsState.remove(hidden.id);
    }
  }

  void _updateDetail(Question q) {
    final inputs = _detailInputs[q.id] ?? {};
    final selected = _answersState[q.id] ?? {};
    final needed = q.luachon.where(
      (o) => o.requiresDetail && selected.contains(o.id),
    );
    if (needed.isEmpty ||
        needed.any((o) => (inputs[o.id] ?? '').trim().isEmpty)) {
      _detailsState.remove(q.id);
    } else {
      _detailsState[q.id] = needed
          .map((o) => '${o.noidung} — ${inputs[o.id]!.trim()}')
          .join('\n');
    }
  }

  int _currentIndex = 0;
  bool _isReviewMode = false;
  final Map<String, Set<String>> _answersState = <String, Set<String>>{};
  final Map<String, String> _detailsState = <String, String>{};

  @override
  void initState() {
    super.initState();
    _form = widget.questions ?? WeightedQuestionnaire.questions;
    _questions = _form;
  }

  bool _isQuestionAnswered(Question q) {
    final selections = _answersState[q.id] ?? const <String>{};
    return q.isComplete(selections, _detailsState[q.id]);
  }

  int get _answeredCount {
    var count = 0;
    for (final q in _questions) {
      if (_isQuestionAnswered(q)) count++;
    }
    return count;
  }

  bool get _allQuestionsAnswered =>
      _questions.isNotEmpty && _answeredCount == _questions.length;

  int? get _firstUnansweredIndex {
    for (var i = 0; i < _questions.length; i++) {
      if (!_isQuestionAnswered(_questions[i])) return i;
    }
    return null;
  }

  bool get _canSubmit =>
      _allQuestionsAnswered &&
      !widget.isSaving &&
      !widget.isAnalyzingCoating &&
      widget.onRetryCoating == null &&
      widget.retakePhotoReason == null;

  void _submitQuiz() {
    if (!_canSubmit) return;
    final answersCopy = <String, Set<String>>{
      for (final entry in _answersState.entries)
        entry.key: Set<String>.from(entry.value),
    };
    final detailsCopy = Map<String, String>.from(_detailsState);
    if (widget.onCompleteQuizWithDetails != null) {
      widget.onCompleteQuizWithDetails!(answersCopy, detailsCopy);
    } else {
      widget.onCompleteQuiz(answersCopy);
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeIndex = _currentIndex.clamp(0, _questions.length - 1);
    final currentQuestion = _questions[safeIndex];
    final currentSelections =
        _answersState[currentQuestion.id] ?? const <String>{};
    final currentDetail =
        _detailInputs[currentQuestion.id] ?? const <String, String>{};
    final answeredFlags = _questions
        .map(_isQuestionAnswered)
        .toList(growable: false);
    final answeredCount = _answeredCount;
    final completionProgress = _questions.isEmpty
        ? 0.0
        : answeredCount / _questions.length;

    return Container(
      color: BreathCareColors.background,
      child: Column(
        children: [
          _QuizTopBar(
            formTitle: _form.first.id.startsWith('BC_R')
                ? 'BẢNG HỎI QUAY LẠI'
                : _form.first.id.startsWith('BC_Q')
                ? 'BẢNG HỎI LẦN ĐẦU'
                : 'BẢNG CÂU HỎI',
            questionIndex: safeIndex,
            totalQuestions: _questions.length,
            isReviewMode: _isReviewMode,
            answeredCount: answeredCount,
            answeredFlags: answeredFlags,
            progress: completionProgress,
            onBack: () {
              if (_isReviewMode) {
                setState(() => _isReviewMode = false);
              } else if (_currentIndex > 0) {
                setState(() => _currentIndex--);
              } else {
                widget.onBack();
              }
            },
            onSelectQuestionIndex: (idx) {
              setState(() {
                _isReviewMode = false;
                _currentIndex = idx;
              });
            },
            onOpenSummary: () {
              setState(() => _isReviewMode = true);
            },
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: BreathCareColors.maxContentWidth,
                ),
                child: ScreenEntrance(
                  key: ValueKey(_isReviewMode ? 'summary' : currentQuestion.id),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    child: _isReviewMode
                        ? _QuizSummaryTableView(
                            questions: _questions,
                            answersState: _answersState,
                            detailsState: _detailsState,
                            answeredCount: answeredCount,
                            allQuestionsAnswered: _allQuestionsAnswered,
                            onJumpToQuestion: (idx) {
                              setState(() {
                                _isReviewMode = false;
                                _currentIndex = idx;
                              });
                            },
                            onJumpToFirstUnanswered: () {
                              final idx = _firstUnansweredIndex;
                              if (idx != null) {
                                setState(() {
                                  _isReviewMode = false;
                                  _currentIndex = idx;
                                });
                              }
                            },
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _ProcessSectionHeader(
                                section: currentQuestion.nhom,
                              ),
                              const SizedBox(height: 16),
                              _QuestionCard(
                                question: currentQuestion,
                                selectedOptionIds: currentSelections,
                                details: currentDetail,
                                onOptionSelected: (option) => setState(
                                  () => _select(currentQuestion, option),
                                ),
                                onDetailChanged: (id, text) {
                                  setState(() {
                                    (_detailInputs[currentQuestion.id] ??=
                                            {})[id] =
                                        text;
                                    _updateDetail(currentQuestion);
                                  });
                                },
                              ),
                              if (currentSelections.length >
                                  currentQuestion.soCauToiDa) ...[
                                const SizedBox(height: 12),
                                _SelectionWarningBanner(
                                  message:
                                      'Bạn có thể chọn tối đa ${currentQuestion.soCauToiDa} đáp án. Hãy bỏ bớt lựa chọn.',
                                ),
                              ],
                              const SizedBox(height: 10),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.assessedPersonLabel != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('Đang đánh giá cho ${widget.assessedPersonLabel!}'),
            ),
          if (widget.isSaving) const LinearProgressIndicator(),
          if (widget.isAnalyzingCoating ||
              widget.onRetryCoating != null ||
              widget.retakePhotoReason != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.isAnalyzingCoating
                          ? Icons.hourglass_top
                          : Icons.info_outline,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.isAnalyzingCoating
                            ? 'Đang phân tích rêu lưỡi…'
                            : widget.retakePhotoReason ??
                                  'Chưa phân tích được rêu lưỡi.',
                      ),
                    ),
                    if (widget.retakePhotoReason != null)
                      TextButton(
                        onPressed: widget.onRetakePhoto,
                        child: const Text('Chụp lại'),
                      )
                    else if (widget.onRetryCoating != null)
                      TextButton(
                        onPressed: widget.onRetryCoating,
                        child: const Text('Thử lại'),
                      ),
                  ],
                ),
              ),
            ),
          _QuizBottomActions(
            isReviewMode: _isReviewMode,
            canGoPrevious: _isReviewMode || safeIndex > 0,
            isLastQuestion: safeIndex == _questions.length - 1,
            canSubmitAll: _canSubmit,
            missingCount: _questions.length - answeredCount,
            onPrevious: () {
              if (_isReviewMode) {
                setState(() {
                  _isReviewMode = false;
                  _currentIndex =
                      _firstUnansweredIndex ?? (_questions.length - 1);
                });
              } else if (_currentIndex > 0) {
                setState(() => _currentIndex--);
              }
            },
            onNextOrReview: () {
              if (_isReviewMode) {
                _submitQuiz();
              } else if (_currentIndex < _questions.length - 1) {
                setState(() => _currentIndex++);
              } else {
                setState(() => _isReviewMode = true);
              }
            },
          ),
        ],
      ),
    );
  }
}

class _QuizTopBar extends StatelessWidget {
  final String formTitle;
  final int questionIndex;
  final int totalQuestions;
  final bool isReviewMode;
  final int answeredCount;
  final List<bool> answeredFlags;
  final double progress;
  final VoidCallback onBack;
  final ValueChanged<int> onSelectQuestionIndex;
  final VoidCallback onOpenSummary;

  const _QuizTopBar({
    required this.formTitle,
    required this.questionIndex,
    required this.totalQuestions,
    required this.isReviewMode,
    required this.answeredCount,
    required this.answeredFlags,
    required this.progress,
    required this.onBack,
    required this.onSelectQuestionIndex,
    required this.onOpenSummary,
  });

  @override
  Widget build(BuildContext context) {
    final unansweredCount = totalQuestions - answeredCount;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: BreathCareColors.surface,
        border: Border(bottom: BorderSide(color: BreathCareColors.border)),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: BreathCareColors.maxContentWidth,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          InkWell(
                            onTap: onBack,
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              constraints: const BoxConstraints(
                                minWidth: 38,
                                minHeight: 38,
                              ),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: BreathCareColors.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: BreathCareColors.border,
                                ),
                              ),
                              child: const Icon(
                                Icons.arrow_back,
                                color: BreathCareColors.primary,
                                size: 18,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  formTitle,
                                  maxLines: 2,
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: BreathCareColors.primary,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                Text(
                                  isReviewMode
                                      ? 'Bảng tổng hợp câu trả lời'
                                      : 'Câu hỏi ${questionIndex + 1} / $totalQuestions',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: BreathCareColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: unansweredCount == 0
                                    ? BreathCareColors.primaryTint
                                    : const Color(0xFFFFF3E0),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$answeredCount/$totalQuestions đã chọn',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: unansweredCount == 0
                                      ? BreathCareColors.primaryDark
                                      : BreathCareColors.level2,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Dòng chú thích trạng thái câu đã chọn / chưa chọn + nút Tổng hợp luôn hiện trên Header
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 10,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _StatusLegendDot(
                                  color: BreathCareColors.primary,
                                  label: 'Đã chọn ($answeredCount)',
                                ),
                                _StatusLegendDot(
                                  color: BreathCareColors.level2,
                                  label: 'Chưa chọn ($unansweredCount)',
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _SummaryHeaderChip(
                            isSelected: isReviewMode,
                            isComplete: unansweredCount == 0,
                            onTap: onOpenSummary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Danh sách ngang các câu hỏi (đã chọn / chưa chọn)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (var i = 0; i < totalQuestions; i++) ...[
                              if (i > 0) const SizedBox(width: 6),
                              _QuestionIndexChip(
                                index: i,
                                isAnswered: answeredFlags[i],
                                isCurrent: !isReviewMode && i == questionIndex,
                                onTap: () => onSelectQuestionIndex(i),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            LinearProgressIndicator(
              value: progress,
              minHeight: 3,
              color: BreathCareColors.primary,
              backgroundColor: BreathCareColors.border,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusLegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _StatusLegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: BreathCareColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _QuestionIndexChip extends StatelessWidget {
  final int index;
  final bool isAnswered;
  final bool isCurrent;
  final VoidCallback onTap;

  const _QuestionIndexChip({
    required this.index,
    required this.isAnswered,
    required this.isCurrent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isAnswered
        ? (isCurrent
              ? BreathCareColors.primaryDark
              : BreathCareColors.primaryTint)
        : (isCurrent
              ? const Color(0xFFFFF3E0)
              : BreathCareColors.surfaceVariant);
    final borderColor = isCurrent
        ? (isAnswered ? BreathCareColors.primaryDark : BreathCareColors.level2)
        : (isAnswered
              ? BreathCareColors.primary
              : BreathCareColors.level2.withValues(alpha: 0.45));
    final textColor = isAnswered
        ? (isCurrent ? Colors.white : BreathCareColors.primaryDark)
        : (isCurrent
              ? BreathCareColors.level2
              : BreathCareColors.textSecondary);

    return InkWell(
      key: ValueKey<String>('quiz_header_q_${index + 1}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        constraints: const BoxConstraints(minWidth: 36, minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: isCurrent ? 1.8 : 1.0),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${index + 1}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            if (isAnswered) ...[
              const SizedBox(width: 3),
              Icon(Icons.check, size: 12, color: textColor),
            ],
          ],
        ),
      ),
    );
  }
}

class _SummaryHeaderChip extends StatelessWidget {
  final bool isSelected;
  final bool isComplete;
  final VoidCallback onTap;

  const _SummaryHeaderChip({
    required this.isSelected,
    required this.isComplete,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: const ValueKey<String>('quiz_header_summary'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? BreathCareColors.primaryDark
              : (isComplete
                    ? BreathCareColors.primaryTint
                    : BreathCareColors.surface),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? BreathCareColors.primaryDark
                : BreathCareColors.primary,
            width: isSelected ? 1.8 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.checklist_rtl,
              size: 13,
              color: isSelected ? Colors.white : BreathCareColors.primaryDark,
            ),
            const SizedBox(width: 4),
            Text(
              'Tổng hợp',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : BreathCareColors.primaryDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuizSummaryTableView extends StatelessWidget {
  final List<Question> questions;
  final Map<String, Set<String>> answersState;
  final Map<String, String> detailsState;
  final int answeredCount;
  final bool allQuestionsAnswered;
  final ValueChanged<int> onJumpToQuestion;
  final VoidCallback onJumpToFirstUnanswered;

  const _QuizSummaryTableView({
    required this.questions,
    required this.answersState,
    required this.detailsState,
    required this.answeredCount,
    required this.allQuestionsAnswered,
    required this.onJumpToQuestion,
    required this.onJumpToFirstUnanswered,
  });

  @override
  Widget build(BuildContext context) {
    final missingCount = questions.length - answeredCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Trạng thái hoàn thành
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: allQuestionsAnswered
                ? BreathCareColors.primaryTint
                : BreathCareColors.alertBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: allQuestionsAnswered
                  ? BreathCareColors.primary
                  : BreathCareColors.alertBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    allQuestionsAnswered
                        ? Icons.check_circle
                        : Icons.warning_amber_rounded,
                    size: 18,
                    color: allQuestionsAnswered
                        ? BreathCareColors.primaryDark
                        : BreathCareColors.alertText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      allQuestionsAnswered
                          ? 'Đã chọn đầy đủ $answeredCount/${questions.length} câu hỏi'
                          : 'Còn $missingCount câu hỏi chưa được chọn',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: allQuestionsAnswered
                            ? BreathCareColors.primaryDark
                            : BreathCareColors.alertText,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                allQuestionsAnswered
                    ? 'Bạn có thể xem lại và sửa câu trả lời trước khi xem kết quả.'
                    : 'Chạm vào câu còn trống để trả lời trước khi xem kết quả.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: allQuestionsAnswered
                      ? BreathCareColors.primaryDark
                      : BreathCareColors.textPrimary,
                ),
              ),
              if (!allQuestionsAnswered) ...[
                const SizedBox(height: 10),
                InkWell(
                  onTap: onJumpToFirstUnanswered,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: BreathCareColors.alertText,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.edit_note, size: 15, color: Colors.white),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Đi tới câu chưa chọn đầu tiên',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Bảng tổng hợp các câu đã chọn
        Container(
          decoration: BoxDecoration(
            color: BreathCareColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: BreathCareColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: const BoxDecoration(
                  color: BreathCareColors.surfaceVariant,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                  border: Border(
                    bottom: BorderSide(color: BreathCareColors.border),
                  ),
                ),
                child: const Row(
                  children: [
                    SizedBox(
                      width: 34,
                      child: Text(
                        'Câu',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: BreathCareColors.textSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'Nội dung câu hỏi & Đáp án đã chọn',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: BreathCareColors.textSecondary,
                        ),
                      ),
                    ),
                    Text(
                      'Thao tác',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: BreathCareColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              for (var i = 0; i < questions.length; i++) ...[
                if (i > 0)
                  const Divider(height: 1, color: BreathCareColors.border),
                _SummaryQuestionRow(
                  index: i,
                  question: questions[i],
                  selectedIds:
                      answersState[questions[i].id] ?? const <String>{},
                  detailText: detailsState[questions[i].id] ?? '',
                  onTap: () => onJumpToQuestion(i),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryQuestionRow extends StatelessWidget {
  final int index;
  final Question question;
  final Set<String> selectedIds;
  final String detailText;
  final VoidCallback onTap;

  const _SummaryQuestionRow({
    required this.index,
    required this.question,
    required this.selectedIds,
    required this.detailText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isAnswered = question.isComplete(selectedIds, detailText);
    final selectedLabels = <String>[];
    for (final opt in question.luachon) {
      if (selectedIds.contains(opt.id)) {
        selectedLabels.add(opt.noidung);
      }
    }

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: isAnswered
                    ? BreathCareColors.primaryTint
                    : BreathCareColors.alertBg,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isAnswered
                      ? BreathCareColors.primary
                      : BreathCareColors.alertText.withValues(alpha: 0.4),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                '${index + 1}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: isAnswered
                      ? BreathCareColors.primaryDark
                      : BreathCareColors.alertText,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    question.cauhoi,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: BreathCareColors.textPrimary,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (isAnswered) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: selectedLabels
                          .map(
                            (lbl) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: BreathCareColors.primaryTint,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                lbl,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: BreathCareColors.primaryDark,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    if (detailText.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Ghi chú: ${detailText.trim()}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                          color: BreathCareColors.textSecondary,
                        ),
                      ),
                    ],
                  ] else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: BreathCareColors.alertBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Chưa chọn đáp án',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: BreathCareColors.alertText,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: isAnswered
                    ? BreathCareColors.surfaceVariant
                    : BreathCareColors.alertBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isAnswered
                      ? BreathCareColors.border
                      : BreathCareColors.alertBorder,
                ),
              ),
              child: Text(
                isAnswered ? 'Sửa' : 'Chọn',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isAnswered
                      ? BreathCareColors.primaryDark
                      : BreathCareColors.alertText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProcessSectionHeader extends StatelessWidget {
  final QuestionSection section;

  const _ProcessSectionHeader({required this.section});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: BreathCareColors.primaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: BreathCareColors.primaryContainer),
      ),
      child: Row(
        children: [
          Container(
            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(
              color: BreathCareColors.primary,
              shape: BoxShape.circle,
            ),
            child: Text(
              '${section.stepNumber}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Chủ đề',
                  style: TextStyle(
                    fontSize: 11,
                    color: BreathCareColors.primaryDark,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  section.title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: BreathCareColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  final Question question;
  final Set<String> selectedOptionIds;
  final Map<String, String> details;
  final ValueChanged<AnswerOption> onOptionSelected;
  final void Function(String, String) onDetailChanged;

  const _QuestionCard({
    required this.question,
    required this.selectedOptionIds,
    required this.details,
    required this.onOptionSelected,
    required this.onDetailChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: BreathCareColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BreathCareColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            question.cauhoi,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: BreathCareColors.textPrimary,
              height: 1.38,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            question.selectionNoticeText,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.normal,
              color: BreathCareColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < question.luachon.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _QuizOptionItem(
              option: question.luachon[i],
              isSelected: selectedOptionIds.contains(question.luachon[i].id),
              isMultipleChoice: question.isMultipleChoice,
              onTap: () => onOptionSelected(question.luachon[i]),
            ),
            if (question.luachon[i].requiresDetail &&
                selectedOptionIds.contains(question.luachon[i].id)) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 12, right: 4),
                child: TextFormField(
                  key: ValueKey<String>(
                    '${question.id}_${question.luachon[i].id}',
                  ),
                  initialValue: details[question.luachon[i].id] ?? '',
                  maxLength: 250,
                  onChanged: (value) =>
                      onDetailChanged(question.luachon[i].id, value),
                  decoration: InputDecoration(
                    hintText: question.luachon[i].detailPlaceholder,
                    hintStyle: const TextStyle(fontSize: 13),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: BreathCareColors.borderStrong,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: BreathCareColors.primary,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _QuizOptionItem extends StatelessWidget {
  final AnswerOption option;
  final bool isSelected;
  final bool isMultipleChoice;
  final VoidCallback onTap;

  const _QuizOptionItem({
    required this.option,
    required this.isSelected,
    required this.isMultipleChoice,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected
          ? BreathCareColors.primaryTint
          : BreathCareColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              width: isSelected ? 1.5 : 1.0,
              color: isSelected
                  ? BreathCareColors.primary
                  : BreathCareColors.border,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: isSelected
                      ? BreathCareColors.primary
                      : Colors.transparent,
                  shape: isMultipleChoice
                      ? BoxShape.rectangle
                      : BoxShape.circle,
                  borderRadius: isMultipleChoice
                      ? BorderRadius.circular(5)
                      : null,
                  border: Border.all(
                    width: 1.5,
                    color: isSelected
                        ? BreathCareColors.primary
                        : BreathCareColors.borderStrong,
                  ),
                ),
                alignment: Alignment.center,
                child: isSelected
                    ? const Icon(Icons.check, size: 12, color: Colors.white)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  option.noidung,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected
                        ? FontWeight.w600
                        : FontWeight.normal,
                    color: isSelected
                        ? BreathCareColors.primaryDark
                        : BreathCareColors.textPrimary,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionWarningBanner extends StatelessWidget {
  final String message;

  const _SelectionWarningBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: BreathCareColors.alertBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: BreathCareColors.alertText.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.info, size: 16, color: BreathCareColors.alertText),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12,
                color: BreathCareColors.alertText,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuizBottomActions extends StatelessWidget {
  final bool isReviewMode;
  final bool canGoPrevious;
  final bool isLastQuestion;
  final bool canSubmitAll;
  final int missingCount;
  final VoidCallback onPrevious;
  final VoidCallback onNextOrReview;

  const _QuizBottomActions({
    required this.isReviewMode,
    required this.canGoPrevious,
    required this.isLastQuestion,
    required this.canSubmitAll,
    required this.missingCount,
    required this.onPrevious,
    required this.onNextOrReview,
  });

  @override
  Widget build(BuildContext context) {
    // Ở chế độ câu hỏi: luôn cho phép bấm "Câu tiếp theo" / "Xem bảng tổng hợp".
    // Ở chế độ Bảng tổng hợp: nút Submit bị DISABLE nếu chưa chọn đủ tất cả câu!
    final primaryEnabled = isReviewMode ? canSubmitAll : true;
    final primaryLabel = isReviewMode
        ? (missingCount == 0
              ? 'Hoàn tất & Xem kết quả'
              : 'Còn thiếu $missingCount câu')
        : (isLastQuestion ? 'Xem bảng tổng hợp' : 'Câu tiếp theo');
    final primaryIcon = isReviewMode
        ? (canSubmitAll ? Icons.check_circle : Icons.lock_outline)
        : (isLastQuestion ? Icons.fact_check_outlined : Icons.arrow_forward);

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: BreathCareColors.surface,
        border: Border(top: BorderSide(color: BreathCareColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: BreathCareColors.maxContentWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    flex: 10,
                    child: Material(
                      color: BreathCareColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: canGoPrevious ? onPrevious : null,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 46),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: BreathCareColors.border),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            isReviewMode ? 'Chọn tiếp' : 'Câu trước',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: canGoPrevious
                                  ? BreathCareColors.textSecondary
                                  : BreathCareColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 18,
                    child: Material(
                      color: primaryEnabled
                          ? BreathCareColors.primary
                          : BreathCareColors.borderStrong,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        key: ValueKey<String>(
                          isReviewMode ? 'quiz_submit_btn' : 'quiz_next_btn',
                        ),
                        onTap: primaryEnabled ? onNextOrReview : null,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 46),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  primaryLabel,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: primaryEnabled
                                        ? Colors.white
                                        : BreathCareColors.textMuted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                primaryIcon,
                                size: 16,
                                color: primaryEnabled
                                    ? Colors.white
                                    : BreathCareColors.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
