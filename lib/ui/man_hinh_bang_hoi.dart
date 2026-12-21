import 'package:material_ui/material_ui.dart';

import '../l10n/ngon_ngu.dart';
import '../data/bang_hoi_va_trong_so.dart';
import '../model/du_lieu_bang_hoi.dart';
import 'components/hieu_ung_mo_man_hinh.dart';
import 'theme/giao_dien_chung.dart';

/// Xử lý chọn một, chọn nhiều và đáp án loại trừ như “Không có”.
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

/// Cho xem lại từng câu và chuyển nhanh đến câu còn thiếu.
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
    // Câu bị ẩn không được tính vào tiến độ hoặc lưu vào lịch sử.
    final visibleIds = _questions.map((q) => q.id).toSet();
    _answersState.removeWhere((id, _) => !visibleIds.contains(id));
    _detailInputs.removeWhere((id, _) => !visibleIds.contains(id));
    _detailsState.removeWhere((id, _) => !visibleIds.contains(id));
  }

  // Mỗi lựa chọn yêu cầu ghi rõ phải có nội dung riêng.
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
    _questions = WeightedQuestionnaire.visible(_form, _answersState);
  }

  bool _isQuestionAnswered(Question q) {
    final selections = _answersState[q.id] ?? const <String>{};
    return q.isComplete(selections, _detailsState[q.id]);
  }

  bool get _allQuestionsAnswered =>
      _questions.isNotEmpty && _questions.every(_isQuestionAnswered);

  void _openQuestion(int index) {
    FocusScope.of(context).unfocus();
    setState(() {
      _isReviewMode = false;
      _currentIndex = index;
    });
  }

  void _openSummary() {
    FocusScope.of(context).unfocus();
    setState(() => _isReviewMode = true);
  }

  // Tìm vòng từ câu kế tiếp, bỏ qua chính câu đang xem.
  int? _nextMissing(List<bool> answered) {
    final start = _isReviewMode ? 0 : _currentIndex + 1;
    final count = _isReviewMode ? answered.length : answered.length - 1;
    for (var offset = 0; offset < count; offset++) {
      final index = (start + offset) % answered.length;
      if (!answered[index]) return index;
    }
    return null;
  }

  // Chỉ cho gửi khi đủ câu trả lời và ảnh đã phân tích xong.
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
    final nextMissing = _nextMissing(answeredFlags);
    final answeredCount = answeredFlags.where((done) => done).length;
    final completionProgress = _questions.isEmpty
        ? 0.0
        : answeredCount / _questions.length;

    return Container(
      color: BreathCareColors.background,
      child: Column(
        children: [
          if (_isReviewMode)
            Material(
              color: BreathCareColors.surface,
              child: SafeArea(
                bottom: false,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: context.tr('Quay lại'),
                      onPressed: () => _openQuestion(safeIndex),
                      icon: const Icon(
                        Icons.arrow_back,
                        color: BreathCareColors.primary,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        context.tr('Bảng tổng hợp câu trả lời'),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
              ),
            )
          else
            _QuizTopBar(
              formTitle: 'BẢNG CÂU HỎI',
              questionIndex: safeIndex,
              totalQuestions: _questions.length,
              answeredCount: answeredCount,
              answeredFlags: answeredFlags,
              progress: completionProgress,
              onBack: () {
                if (safeIndex > 0) {
                  _openQuestion(safeIndex - 1);
                } else {
                  widget.onBack();
                }
              },
              onSelectQuestionIndex: _openQuestion,
              onOpenSummary: _openSummary,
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
                        ? _QuizSummaryGrid(
                            answered: answeredFlags,
                            answeredCount: answeredCount,
                            onJumpToQuestion: _openQuestion,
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
          if (widget.assessedPersonLabel != null &&
              MediaQuery.viewInsetsOf(context).bottom == 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Tooltip(
                message: widget.assessedPersonLabel!,
                child: Text(
                  widget.assessedPersonLabel!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: BreathCareColors.textSecondary,
                  ),
                ),
              ),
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
                        context.tr(
                          widget.isAnalyzingCoating
                              ? 'Đang phân tích rêu lưỡi…'
                              : widget.retakePhotoReason ??
                                    'Chưa phân tích được rêu lưỡi.',
                        ),
                      ),
                    ),
                    if (widget.retakePhotoReason != null)
                      TextButton(
                        onPressed: widget.onRetakePhoto,
                        child: Text(context.tr('Chụp lại')),
                      )
                    else if (widget.onRetryCoating != null)
                      TextButton(
                        onPressed: widget.onRetryCoating,
                        child: Text(context.tr('Thử lại')),
                      ),
                  ],
                ),
              ),
            ),
          _QuizBottomActions(
            isReviewMode: _isReviewMode,
            canGoPrevious: safeIndex > 0,
            nextMissing: nextMissing,
            canSubmitAll: _canSubmit,
            onPrevious: () => _openQuestion(safeIndex - 1),
            onNextOrReview: () {
              if (nextMissing != null) {
                _openQuestion(nextMissing);
              } else if (!_isReviewMode) {
                _openSummary();
              } else {
                _submitQuiz();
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
                        children: [
                          IconButton(
                            tooltip: context.tr('Quay lại'),
                            onPressed: onBack,
                            icon: const Icon(
                              Icons.arrow_back,
                              color: BreathCareColors.primary,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    context.tr(formTitle),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: BreathCareColors.primary,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    context.tr(
                                      'Câu hỏi ${questionIndex + 1} / $totalQuestions',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: BreathCareColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 116),
                            child: _SummaryHeaderChip(
                              isComplete: unansweredCount == 0,
                              onTap: onOpenSummary,
                            ),
                          ),
                        ],
                      ),
                      if (MediaQuery.viewInsetsOf(context).bottom == 0) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: _StatusLegendDot(
                                  color: BreathCareColors.primary,
                                  label: 'Đã chọn ($answeredCount)',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: _StatusLegendDot(
                                  color: BreathCareColors.level2,
                                  label: 'Chưa chọn ($unansweredCount)',
                                ),
                              ),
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
                                  isCurrent: i == questionIndex,
                                  onTap: () => onSelectQuestionIndex(i),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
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
            context.tr(label),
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
  final bool isComplete;
  final VoidCallback onTap;

  const _SummaryHeaderChip({required this.isComplete, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: const ValueKey<String>('quiz_header_summary'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isComplete
              ? BreathCareColors.primaryTint
              : BreathCareColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: BreathCareColors.primary),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.grid_view_rounded,
                size: 13,
                color: BreathCareColors.primaryDark,
              ),
              const SizedBox(width: 4),
              Text(
                context.tr('Tổng hợp'),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: BreathCareColors.primaryDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuizSummaryGrid extends StatelessWidget {
  const _QuizSummaryGrid({
    required this.answered,
    required this.answeredCount,
    required this.onJumpToQuestion,
  });

  final List<bool> answered;
  final int answeredCount;
  final ValueChanged<int> onJumpToQuestion;

  @override
  Widget build(BuildContext context) {
    final missing = answered.length - answeredCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.tr(
            missing == 0
                ? 'Đã trả lời đủ $answeredCount/${answered.length} câu'
                : 'Còn $missing câu chưa hoàn tất',
          ),
          style: const TextStyle(
            color: BreathCareColors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            _StatusLegendDot(
              color: BreathCareColors.primary,
              label: 'Đã trả lời ($answeredCount)',
            ),
            _StatusLegendDot(
              color: BreathCareColors.accent,
              label: 'Còn thiếu ($missing)',
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 8.0;
            final columns = ((constraints.maxWidth + spacing) / (48 + spacing))
                .floor()
                .clamp(1, 7);
            final side =
                (constraints.maxWidth - (columns - 1) * spacing) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (var i = 0; i < answered.length; i++)
                  SizedBox.square(
                    dimension: side,
                    child: _SummaryTile(
                      number: i + 1,
                      done: answered[i],
                      onTap: () => onJumpToQuestion(i),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        Text(
          context.tr('Chạm vào số câu để xem hoặc sửa câu trả lời.'),
          style: TextStyle(fontSize: 13, color: BreathCareColors.textSecondary),
        ),
      ],
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.number,
    required this.done,
    required this.onTap,
  });

  final int number;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = done ? Colors.white : BreathCareColors.accentDark;
    return Semantics(
      button: true,
      label: context.tr(
        'Câu $number, ${done ? "đã trả lời" : "chưa hoàn tất"}',
      ),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: done ? BreathCareColors.primary : BreathCareColors.accentTint,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: done ? BreathCareColors.primary : BreathCareColors.accent,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('quiz_summary_q_$number'),
          onTap: onTap,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$number',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: ink,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 3,
                right: 3,
                child: Icon(
                  done ? Icons.check_rounded : Icons.priority_high_rounded,
                  size: 13,
                  color: ink,
                ),
              ),
            ],
          ),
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
                Text(
                  context.tr('Chủ đề'),
                  style: TextStyle(
                    fontSize: 11,
                    color: BreathCareColors.primaryDark,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  context.tr(section.title),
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
            context.tr(question.cauhoi),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: BreathCareColors.textPrimary,
              height: 1.38,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(question.selectionNoticeText),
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
                    hintText: context.trOptional(
                      question.luachon[i].detailPlaceholder,
                    ),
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
                  context.tr(option.noidung),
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
              context.tr(message),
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
  final int? nextMissing;
  final bool canSubmitAll;
  final VoidCallback onPrevious;
  final VoidCallback onNextOrReview;

  const _QuizBottomActions({
    required this.isReviewMode,
    required this.canGoPrevious,
    required this.nextMissing,
    required this.canSubmitAll,
    required this.onPrevious,
    required this.onNextOrReview,
  });

  @override
  Widget build(BuildContext context) {
    final submit = isReviewMode && nextMissing == null;
    final primaryEnabled = !submit || canSubmitAll;
    final primaryLabel = submit
        ? 'Hoàn tất & Xem kết quả'
        : isReviewMode
        ? 'Trả lời câu ${nextMissing! + 1}'
        : nextMissing == null
        ? 'Xem bảng tổng hợp'
        : 'Câu tiếp theo';
    final primaryIcon = submit
        ? (canSubmitAll ? Icons.check_circle : Icons.lock_outline)
        : nextMissing == null
        ? Icons.grid_view_rounded
        : Icons.arrow_forward;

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
                  if (!isReviewMode) ...[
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
                              border: Border.all(
                                color: BreathCareColors.border,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                context.tr('Câu trước'),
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
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 18,
                    child: Material(
                      color: primaryEnabled
                          ? BreathCareColors.primary
                          : BreathCareColors.borderStrong,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        key: ValueKey<String>(
                          submit ? 'quiz_submit_btn' : 'quiz_next_btn',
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
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    context.tr(primaryLabel),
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
