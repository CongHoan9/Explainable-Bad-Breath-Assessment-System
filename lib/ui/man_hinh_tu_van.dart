import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/ngon_ngu.dart';
import '../data/history/du_lieu_lich_su.dart';
import '../data/history/kho_lich_su.dart';
import '../model/du_lieu_bang_hoi.dart';
import 'components/noi_dung_hien_thi_danh_gia.dart';
import 'theme/giao_dien_chung.dart';

enum _ConsultationTopic {
  result('Kết quả gần nhất'),
  visit('Hướng dẫn đi khám'),
  calendar('Lịch tư vấn'),
  doctor('Soạn tin cho bác sĩ');

  const _ConsultationTopic(this.label);
  final String label;

  static _ConsultationTopic? fromMessage(String message) => switch (message
      .toLowerCase()
      .replaceFirst(RegExp(r'[?.!]+$'), '')
      .trim()) {
    '结果' ||
    '评估结果' ||
    '最新结果' ||
    '結果' ||
    '最新の結果' ||
    '결과' ||
    '최근 결과' ||
    '查看结果' ||
    '結果を見る' ||
    '결과 보기' ||
    'results' ||
    'latest results' ||
    'view results' ||
    'kết quả' ||
    'kết quả gần nhất' ||
    'xem kết quả' => result,
    '就诊指南' ||
    '受診ガイド' ||
    '진료 안내' ||
    '就医' ||
    '受診' ||
    '진료받기' ||
    'see a doctor' ||
    'visit guide' ||
    'đi khám' ||
    'hướng dẫn đi khám' => visit,
    '咨询日历' ||
    '相談カレンダー' ||
    '상담 일정' ||
    '预约' ||
    '予約' ||
    '예약' ||
    'consultation calendar' ||
    '护理日历' ||
    'ケアカレンダー' ||
    '관리 일정' ||
    'care calendar' ||
    'appointment' ||
    'lịch tư vấn' ||
    'lịch chăm sóc' ||
    'lịch hẹn' => calendar,
    '联系医生' ||
    '医師に相談' ||
    '의사에게 문의' ||
    '起草消息' ||
    'メッセージの下書き' ||
    '메시지 초안' ||
    '给医生留言' ||
    '医師にメッセージ' ||
    '의사에게 메시지 보내기' ||
    'draft message' ||
    'message a doctor' ||
    'contact a doctor' ||
    'soạn tin' ||
    'soạn tin cho bác sĩ' ||
    'nhắn bác sĩ' => doctor,
    _ => null,
  };
}

/// Giữ các lượt trò chuyện và kết quả đã chọn trong phiên hiện tại.
class ConsultationConversation {
  final _exchanges =
      <
        ({
          String text,
          bool isTopic,
          _ConsultationTopic? topic,
          _SharedAssessment? assessment,
        })
      >[];

  void attachResult(FullAssessmentResult result, {String? personLabel}) {
    final assessment = _SharedAssessment(result);
    _exchanges
      ..removeWhere((exchange) => exchange.assessment?.id == assessment.id)
      ..add((
        text: personLabel ?? '',
        isTopic: false,
        topic: null,
        assessment: assessment,
      ));
  }
}

// Dùng cùng một kết quả cho nhận xét tự động và bản nháp gửi bác sĩ.
class _SharedAssessment {
  _SharedAssessment(FullAssessmentResult result)
    : id = result.id,
      summary = _summary(result),
      comments = _comments(result);

  final String id;
  final String summary;
  final String comments;

  String get doctorDraft =>
      'Chào bác sĩ, tôi muốn trao đổi về kết quả sàng lọc hơi thở trên BreathCare.\n\n'
      '$summary\n\nMong bác sĩ tư vấn giúp tôi.';

  static String _summary(FullAssessmentResult result) {
    final total = result.weightedTotal;
    final imageScore = result.imageRiskScore;
    return [
      if (result.severityTitle.isNotEmpty) result.severityTitle,
      if (result.usesWeightedQuestionnaire) ...[
        if (total != null) '$total / 100 điểm sàng lọc',
        'Ảnh lưỡi · ${imageScore == null ? 'Chưa có điểm' : '${_score(imageScore)} / 35'}',
        if (!result.isFollowUp)
          'Khoang miệng · ${_score(result.oralRiskScore)} / 45',
        if (!result.isFollowUp)
          'Ngoài miệng và thói quen · ${_score(result.extraOralRiskScore)} / 20',
      ],
      if (result.tongueSegmentation?.posteriorCoveragePercent
          case final coverage? when coverage.isFinite)
        'Độ phủ rêu phần sau lưỡi · ${coverage.toStringAsFixed(1).replaceAll('.', ',')}%',
    ].join('\n');
  }

  static String _comments(FullAssessmentResult result) {
    final explanation = assessmentDisplayText(result.aiExplanation.trim());
    final recommendation = assessmentDisplayText(
      result.personalizedRecommendation.trim(),
    );
    final incomplete =
        !result.isFollowUp &&
        result.usesWeightedQuestionnaire &&
        result.imageRiskScore == null;
    return [
      'Nhận xét tự động',
      if (result.consultationIntro.isNotEmpty) result.consultationIntro,
      if (result.hasRedFlag)
        'Kết quả ghi nhận dấu hiệu cần được bác sĩ kiểm tra.',
      if (incomplete)
        'Phần ảnh lưỡi chưa đủ dữ liệu để xếp mức. Có thể dùng các điểm bảng hỏi khi trao đổi với bác sĩ.'
      else if (result.usesWeightedQuestionnaire && explanation.isNotEmpty)
        explanation
      else
        'Bạn có thể dùng bản tóm tắt này để trao đổi về kết quả đánh giá.',
      if (result.consultationBranch.isNotEmpty)
        for (final step in result.treatmentAdviceSteps) '• $step',
      if (recommendation.isNotEmpty && recommendation != explanation)
        recommendation,
      'Kết quả sàng lọc mang tính tham khảo.',
    ].join('\n\n');
  }

  static String _score(double value) => value
      .toStringAsFixed(3)
      .replaceFirst(RegExp(r'\.?0+$'), '')
      .replaceAll('.', ',');
}

class BreathCareConsultationScreen extends StatefulWidget {
  const BreathCareConsultationScreen({
    super.key,
    required this.conversation,
    required this.signedIn,
    required this.onSignIn,
    required this.onStartAssessment,
    required this.onOpenResult,
    required this.onShowVisitGuidance,
    required this.onOpenCalendar,
  });

  final ConsultationConversation conversation;
  final bool signedIn;
  final VoidCallback onSignIn;
  final VoidCallback onStartAssessment;
  final ValueChanged<AssessmentHistorySummary> onOpenResult;
  final VoidCallback onShowVisitGuidance;
  final VoidCallback onOpenCalendar;

  @override
  State<BreathCareConsultationScreen> createState() =>
      _BreathCareConsultationScreenState();
}

class _BreathCareConsultationScreenState
    extends State<BreathCareConsultationScreen> {
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  late Future<List<AssessmentHistorySummary>> _history =
      AssessmentHistoryRepository.instance.loadSummaries();

  @override
  void dispose() {
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // Ghép nội dung người dùng nhập với các chủ đề có sẵn.
  void _send(String value, {_ConsultationTopic? topic}) {
    final text = value.trim();
    if (text.isEmpty) return;
    setState(
      () => widget.conversation._exchanges.add((
        text: text,
        isTopic: topic != null,
        topic: topic ?? _ConsultationTopic.fromMessage(text),
        assessment: null,
      )),
    );
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  void _sendTyped() {
    final text = _composer.text.trim();
    if (text.isEmpty) return;
    _composer.clear();
    _send(text);
  }

  // Người dùng sửa và sao chép bản nháp để tự gửi qua kênh khác.
  Future<void> _composeDoctorNote([String initialText = '']) async {
    var draft = initialText;
    var copying = false;
    var copyFailed = false;
    final copied = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: Text(context.tr('Soạn tin cho bác sĩ')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr('Sao chép tin rồi gửi qua kênh liên hệ của bác sĩ.'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: initialText,
                decoration: InputDecoration(
                  labelText: context.tr('Nội dung tin'),
                  border: const OutlineInputBorder(),
                  errorText: context.trOptional(
                    copyFailed ? 'Chưa sao chép được tin nhắn.' : null,
                  ),
                ),
                minLines: 3,
                maxLines: 5,
                maxLength: 1000,
                enabled: !copying,
                onChanged: (value) => update(() {
                  draft = value.trim();
                  copyFailed = false;
                }),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.tr('Đóng')),
            ),
            FilledButton(
              onPressed: draft.isEmpty || copying
                  ? null
                  : () async {
                      update(() => copying = true);
                      try {
                        await Clipboard.setData(ClipboardData(text: draft));
                        if (dialogContext.mounted &&
                            ModalRoute.of(dialogContext)?.isCurrent == true) {
                          Navigator.of(dialogContext).pop(true);
                        }
                      } catch (_) {
                        if (dialogContext.mounted) {
                          update(() {
                            copying = false;
                            copyFailed = true;
                          });
                        }
                      }
                    },
              child: Text(context.tr('Sao chép')),
            ),
          ],
        ),
      ),
    );
    if (copied != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr('Đã sao chép tin nhắn.'))),
    );
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: BreathCareColors.maxContentWidth,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final exchanges = widget.conversation._exchanges;
          final bubbleWidth = constraints.maxWidth * .82;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AssistantHeader(onComposeNote: _composeDoctorNote),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ListView.builder(
                    controller: _scroll,
                    reverse: true,
                    shrinkWrap: true,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    itemCount: exchanges.length + 1,
                    itemBuilder: (context, index) {
                      if (index == exchanges.length) {
                        return _MessageBubble(
                          width: bubbleWidth,
                          text: 'Chào bạn! Bạn muốn xem kết quả, chuẩn bị đi khám hay quản lý lịch chăm sóc?',
                        );
                      }
                      final exchange = exchanges[exchanges.length - 1 - index];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _MessageBubble(
                            width: bubbleWidth,
                            text: exchange.assessment != null
                                ? [
                                    context.tr('Kết quả phân tích'),
                                    if (exchange.text.isNotEmpty) exchange.text,
                                    context.tr(exchange.assessment!.summary),
                                  ].join('\n')
                                : exchange.isTopic
                                ? context.tr(exchange.text)
                                : exchange.text,
                            fromUser: true,
                          ),
                          if (exchange.assessment case final assessment?)
                            _MessageBubble(
                              width: bubbleWidth,
                              text: assessment.comments,
                              actionLabel: 'Soạn tin kèm kết quả',
                              onAction: () => _composeDoctorNote(
                                context.tr(assessment.doctorDraft),
                              ),
                            )
                          else
                            _reply(exchange.topic, bubbleWidth),
                        ],
                      );
                    },
                  ),
                ),
              ),
              _buildComposer(),
            ],
          );
        },
      ),
    ),
  );

  Widget _buildComposer() => Material(
    color: BreathCareColors.surface,
    child: SafeArea(
      top: false,
      bottom: MediaQuery.viewInsetsOf(context).bottom > 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 1, thickness: 1),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
            child: Row(
              children: [
                for (final topic in _ConsultationTopic.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(context.tr(topic.label)),
                      labelStyle: const TextStyle(
                        color: BreathCareColors.primaryDark,
                        fontSize: 11,
                      ),
                      backgroundColor: BreathCareColors.primaryTint,
                      side: const BorderSide(color: BreathCareColors.border),
                      onPressed: () => _send(topic.label, topic: topic),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _composer,
                    minLines: 1,
                    maxLines: 2,
                    maxLength: 500,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendTyped(),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: context.tr('Nhập tin nhắn'),
                      hintMaxLines: 1,
                      counterText: '',
                      filled: true,
                      fillColor: BreathCareColors.background,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: const BorderSide(
                          color: BreathCareColors.border,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: const BorderSide(
                          color: BreathCareColors.border,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ValueListenableBuilder(
                  valueListenable: _composer,
                  builder: (context, value, _) => IconButton.filled(
                    tooltip: context.tr('Gửi tin nhắn'),
                    onPressed: value.text.trim().isEmpty ? null : _sendTyped,
                    icon: const Icon(Icons.send_rounded),
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(48),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _reply(_ConsultationTopic? topic, double width) => switch (topic) {
    _ConsultationTopic.result => _resultReply(width),
    _ConsultationTopic.visit => _MessageBubble(
      width: width,
      text: 'Bạn có thể xem hướng dẫn chuẩn bị trước khi đi khám.',
      actionLabel: 'Mở hướng dẫn',
      onAction: widget.onShowVisitGuidance,
    ),
    _ConsultationTopic.calendar => _MessageBubble(
      width: width,
      text: 'Bạn có thể đánh dấu ngày giờ và đặt nhắc nhở trong lịch cá nhân.',
      actionLabel: 'Mở lịch',
      onAction: widget.onOpenCalendar,
    ),
    _ConsultationTopic.doctor => _MessageBubble(
      width: width,
      text: 'Soạn lời nhắn rồi sao chép để gửi qua kênh liên hệ của bác sĩ.',
      actionLabel: 'Soạn nội dung',
      onAction: _composeDoctorNote,
    ),
    null => _MessageBubble(
      width: width,
      text:
          'Mình hỗ trợ theo các chủ đề có sẵn. Bạn hãy chọn một mục bên dưới.',
    ),
  };

  Widget _resultReply(double width) {
    if (!widget.signedIn) {
      return _MessageBubble(
        width: width,
        text: 'Đăng nhập để xem tư vấn theo kết quả đã lưu.',
        actionLabel: 'Đăng nhập',
        onAction: widget.onSignIn,
      );
    }
    return FutureBuilder(
      future: _history,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _MessageBubble(width: width, text: 'Đang tải kết quả đã lưu…');
        }
        if (snapshot.hasError) {
          return _MessageBubble(
            width: width,
            text: 'Chưa tải được kết quả đánh giá.',
            actionLabel: 'Tải lại',
            onAction: () => setState(() {
              _history = AssessmentHistoryRepository.instance.loadSummaries();
            }),
          );
        }
        final latest = snapshot.data?.firstOrNull;
        if (latest == null) {
          return _MessageBubble(
            width: width,
            text: 'Chưa có kết quả đánh giá.',
            actionLabel: 'Bắt đầu đánh giá',
            onAction: widget.onStartAssessment,
          );
        }
        return _MessageBubble(
          width: width,
          localized: true,
          text: [
            context.tr(latest.severityTitle),
            if (latest.person case final person?) person.displayLabel,
            latest.formattedDate,
          ].join('\n'),
          actionLabel: 'Xem tư vấn',
          onAction: () => widget.onOpenResult(latest),
        );
      },
    );
  }
}

class _AssistantHeader extends StatelessWidget {
  const _AssistantHeader({required this.onComposeNote});

  final VoidCallback onComposeNote;

  @override
  Widget build(BuildContext context) => Material(
    color: BreathCareColors.surface,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Row(
        children: [
          const CircleAvatar(
            backgroundColor: BreathCareColors.primaryContainer,
            foregroundColor: BreathCareColors.primaryDark,
            child: Icon(Icons.support_agent_outlined),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Trợ lý BreathCare'),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                Text(
                  context.tr('Hỗ trợ theo chủ đề'),
                  style: TextStyle(
                    fontSize: 10,
                    color: BreathCareColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filledTonal(
            tooltip: context.tr('Soạn tin cho bác sĩ'),
            onPressed: onComposeNote,
            icon: const Icon(Icons.edit_note_rounded),
          ),
        ],
      ),
    ),
  );
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.width,
    required this.text,
    this.localized = false,
    this.fromUser = false,
    this.actionLabel,
    this.onAction,
  });

  final double width;
  final String text;
  final bool localized;
  final bool fromUser;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Align(
    alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      constraints: BoxConstraints(maxWidth: width),
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: fromUser ? BreathCareColors.primary : BreathCareColors.surface,
        border: fromUser ? null : Border.all(color: BreathCareColors.border),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(fromUser ? 16 : 4),
          bottomRight: Radius.circular(fromUser ? 4 : 16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: context.tr(fromUser ? 'Bạn' : 'Trợ lý BreathCare'),
            child: Text(
              fromUser || localized ? text : context.tr(text),
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: fromUser
                    ? BreathCareColors.onPrimary
                    : BreathCareColors.textPrimary,
              ),
            ),
          ),
          if (actionLabel case final label?) ...[
            const SizedBox(height: 4),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 44),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              ),
              child: Text(
                context.tr(label),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
