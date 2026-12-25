import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../l10n/ngon_ngu.dart';
import '../data/database/kho_lich_cham_soc.dart';
import '../data/database/du_lieu_cham_soc.dart';
import '../model/du_lieu_bang_hoi.dart';
import '../model/nguoi_duoc_danh_gia.dart';
import '../model/hien_thi_do_phu_reu.dart';
import 'components/noi_dung_hien_thi_danh_gia.dart';
import 'components/hieu_ung_mo_man_hinh.dart';
import 'components/lop_phu_phan_tich_luoi.dart';
import 'bieu_tuong.dart';
import 'theme/giao_dien_chung.dart';

/// Màn hình kết quả đánh giá.
class BreathCareResultScreen extends StatefulWidget {
  final FullAssessmentResult result;
  final String? assessedPersonLabel;
  final AssessmentPerson? assessedPerson;
  final bool historyEntry;
  final ui.Image? capturedImage;
  final ui.Image? overlayImage;
  final ui.Image? coatingOnlyOverlayImage;
  final VoidCallback onBackToHome;
  final VoidCallback onStartNewAssessment;
  final VoidCallback onShowVisitGuidance;
  final VoidCallback? onOpenCareSchedule;
  final VoidCallback? onOpenConsultation;

  const BreathCareResultScreen({
    super.key,
    required this.result,
    this.assessedPersonLabel,
    this.assessedPerson,
    this.historyEntry = false,
    this.capturedImage,
    this.overlayImage,
    this.coatingOnlyOverlayImage,
    required this.onBackToHome,
    required this.onStartNewAssessment,
    required this.onShowVisitGuidance,
    this.onOpenCareSchedule,
    this.onOpenConsultation,
  });

  @override
  State<BreathCareResultScreen> createState() => _BreathCareResultScreenState();
}

class _BreathCareResultScreenState extends State<BreathCareResultScreen> {
  void _openConsultation() {
    final navigator = Navigator.of(context);
    final openCareSchedule = widget.onOpenCareSchedule;
    navigator.push<void>(
      MaterialPageRoute(
        builder: (routeContext) => BreathCareConsultationPage(
          result: widget.result,
          person: widget.assessedPerson,
          onShowVisitGuidance: widget.onShowVisitGuidance,
          onOpenCareSchedule: openCareSchedule == null
              ? null
              : () {
                  Navigator.of(routeContext).pop();
                  openCareSchedule();
                },
        ),
      ),
    );
  }

  void _openGuide() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (page) => Scaffold(
          backgroundColor: BreathCareColors.background,
          body: Column(
            children: [
              _ResultTopBar(
                title: 'Hướng dẫn chải lưỡi',
                onBack: () => Navigator.of(page).pop(),
              ),
              Expanded(
                child: SafeArea(
                  top: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: BreathCareColors.maxContentWidth,
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: _TongueHygieneGuideTab(
                          guide: widget.result.tongueBrushingGuide,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    return ColoredBox(
      color: BreathCareColors.background,
      child: Column(
        children: [
          _ResultTopBar(onBack: widget.onBackToHome),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: BreathCareColors.maxContentWidth,
                ),
                child: ScreenEntrance(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                    child: _ResultReport(
                      key: ValueKey(result.id),
                      result: result,
                      personLabel: widget.assessedPersonLabel,
                      onGuide: _openGuide,
                      onCalendar: widget.onOpenCareSchedule,
                      photo: _AnalysisPhoto(
                        result: result,
                        history: widget.historyEntry,
                        image: widget.capturedImage,
                        overlay:
                            widget.coatingOnlyOverlayImage ??
                            widget.overlayImage,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          _ResultBottomFooter(
            onOpenConsultation: widget.onOpenConsultation ?? _openConsultation,
            onStartNewAssessment: widget.onStartNewAssessment,
          ),
        ],
      ),
    );
  }
}

class _ResultTopBar extends StatelessWidget {
  final VoidCallback onBack;
  final String title;

  const _ResultTopBar({required this.onBack, this.title = 'Kết quả đánh giá'});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: BreathCareColors.surface,
        border: Border(bottom: BorderSide(color: BreathCareColors.border)),
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: BreathCareColors.maxContentWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                children: [
                  IconButton.outlined(
                    tooltip: context.tr('Quay lại'),
                    onPressed: onBack,
                    color: BreathCareColors.primaryDark,
                    icon: const Icon(Icons.arrow_back, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      context.tr(title),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: BreathCareColors.textPrimary,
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

class _AnalysisPhoto extends StatefulWidget {
  const _AnalysisPhoto({
    required this.result,
    required this.history,
    this.image,
    this.overlay,
  });
  final FullAssessmentResult result;
  final bool history;
  final ui.Image? image;
  final ui.Image? overlay;
  @override
  State<_AnalysisPhoto> createState() => _AnalysisPhotoState();
}

class _AnalysisPhotoState extends State<_AnalysisPhoto> {
  bool _open = false;
  @override
  Widget build(BuildContext context) {
    final data = widget.result.tongueSegmentation;
    final regions = widget.result.tongueRegions;
    final available =
        widget.image != null ||
        regions.isNotEmpty ||
        data?.coatingColorEstimate != null ||
        data?.tongueExpert != null ||
        data?.totalCoveragePercent != null;
    final hint = !available
        ? 'Chưa có ảnh phân tích'
        : _open
        ? 'Thu gọn'
        : widget.image == null
        ? 'Xem dữ liệu đã lưu'
        : 'Nhấn để xem';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: available,
          expanded: available ? _open : null,
          child: Material(
            color: BreathCareColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: BreathCareColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: available ? () => setState(() => _open = !_open) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: BreathCareColors.primaryTint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Icon(
                          widget.image != null
                              ? Icons.image_outlined
                              : Icons.image_not_supported_outlined,
                          color: BreathCareColors.primary,
                          size: 22,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('Ảnh phân tích'),
                            style: _sectionStyle,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            context.tr(hint),
                            style: TextStyle(
                              fontWeight: FontWeight.w500,
                              fontSize: 13,
                              color: available
                                  ? BreathCareColors.primary
                                  : BreathCareColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (available)
                      Icon(
                        _open ? Icons.expand_less : Icons.expand_more_rounded,
                        color: BreathCareColors.primary,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_open && available) ...[
          const SizedBox(height: 12),
          if (widget.image == null ||
              (widget.history && data?.gridFrame.length != 4))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                context.tr(
                  widget.image == null
                      ? 'Lần đánh giá này chưa có ảnh phân tích được lưu.'
                      : 'Ảnh cũ thiếu khung định hướng. Hãy đánh giá lại để xác nhận cuống và đầu lưỡi.',
                ),
                style: _bodyStyle,
              ),
            ),
          _TongueWTCIAnalysisTab(
            regions: regions,
            modelOutput: data,
            capturedImage: widget.image,
            overlayImage: widget.overlay,
          ),
        ],
      ],
    );
  }
}

const _sectionStyle = TextStyle(
  fontSize: 16,
  height: 1.3,
  fontWeight: FontWeight.w700,
  color: BreathCareColors.textPrimary,
);
const _bodyStyle = TextStyle(
  fontSize: 14,
  height: 1.5,
  color: BreathCareColors.textSecondary,
);

class _ReportSection extends StatelessWidget {
  const _ReportSection(this.title, this.icon, this.children);
  final String title;
  final IconData icon;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: _ResultCard(
      padding: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: BreathCareColors.primary),
              const SizedBox(width: 9),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(context.tr(title), style: _sectionStyle),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );
}

class _SeverityPanel extends StatelessWidget {
  const _SeverityPanel(this.result, this.personLabel);
  final FullAssessmentResult result;
  final String? personLabel;

  @override
  Widget build(BuildContext context) {
    final incomplete =
        result.usesWeightedQuestionnaire &&
        !result.isFollowUp &&
        result.imageRiskScore == null;
    final color = incomplete
        ? BreathCareColors.textSecondary
        : result.isFollowUp
        ? BreathCareColors.primary
        : const [
            Color(0xFF176A50),
            Color(0xFF785B0C),
            Color(0xFF9C3D12),
            Color(0xFFAC3029),
          ][result.severityLevel.clamp(0, 3)];
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: .20)),
        gradient: LinearGradient(
          colors: [
            Color.alphaBlend(color.withValues(alpha: .095), Colors.white),
            Colors.white,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (personLabel?.trim().isNotEmpty == true) ...[
            Text(
              personLabel!,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: BreathCareColors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: color.withValues(alpha: .10),
                child: Icon(
                  incomplete
                      ? Icons.info_outline
                      : result.isFollowUp
                      ? Icons.timeline
                      : Icons.health_and_safety_outlined,
                  color: color,
                  size: 25,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(
                        result.isFollowUp ? 'Tiến triển tự đánh giá' : 'Mức độ',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: BreathCareColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Semantics(
                      header: true,
                      child: Text(
                        context.tr(result.severityTitle),
                        style: TextStyle(
                          color: color,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (result.hasRedFlag) ...[
            const Divider(height: 24),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 19,
                  color: BreathCareColors.alertText,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr(
                      'Kết quả ghi nhận dấu hiệu cần được bác sĩ kiểm tra.',
                    ),
                    style: _bodyStyle.copyWith(
                      color: BreathCareColors.alertText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ResultReport extends StatefulWidget {
  const _ResultReport({
    super.key,
    required this.result,
    this.personLabel,
    this.photo,
    this.onGuide,
    this.onCalendar,
    this.onVisit,
  });
  final FullAssessmentResult result;
  final String? personLabel;
  final Widget? photo;
  final VoidCallback? onGuide;
  final VoidCallback? onCalendar;
  final VoidCallback? onVisit;

  @override
  State<_ResultReport> createState() => _ResultReportState();
}

class _ResultReportState extends State<_ResultReport> {
  bool _showAll = false;
  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final analysis = r.usesWeightedQuestionnaire
        ? assessmentDisplayText(r.aiExplanation.trim())
        : '';
    final meaning = r.consultationIntro.trim().isNotEmpty
        ? r.consultationIntro.trim()
        : r.usesWeightedQuestionnaire
        ? ''
        : assessmentOverview(r);
    final recommendation = assessmentDisplayText(
      r.personalizedRecommendation.trim(),
    );
    final steps = r.treatmentAdviceSteps
        .map((s) => assessmentDisplayText(s.trim()))
        .where((s) => s.isNotEmpty && s != recommendation)
        .toSet();
    final details = r.tongueSegmentation?.posteriorCoveragePercent;
    const limit = 3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SeverityPanel(r, widget.personLabel),
        if (widget.photo != null) ...[
          const SizedBox(height: 12),
          widget.photo!,
        ],
        _ReportSection('Phân tích kết quả', Icons.assignment_outlined, [
          if (analysis.isNotEmpty)
            Text(context.tr(analysis), style: _bodyStyle)
          else if (details != null && details.isFinite)
            Text(
              context.tr(
                'Độ phủ rêu phần sau lưỡi · ${details.toStringAsFixed(1).replaceAll('.', ',')}%',
              ),
              style: _bodyStyle,
            )
          else if (r.causeAnalysis.isEmpty)
            Text(
              context.tr('Chưa đủ dữ liệu để phân tích chi tiết.'),
              style: _bodyStyle,
            ),
          for (final cause in r.causeAnalysis) ...[
            if (cause != r.causeAnalysis.first ||
                analysis.isNotEmpty ||
                details != null)
              const SizedBox(height: 10),
            Text(
              context.tr(assessmentDisplayText(cause.causeName)),
              style: _bodyStyle.copyWith(
                color: BreathCareColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              context.tr(assessmentDisplayText(cause.description)),
              style: _bodyStyle,
            ),
          ],
        ]),
        _ReportSection('Kết quả này có ý nghĩa gì?', Icons.info_outline, [
          if (meaning.isNotEmpty) ...[
            Text(context.tr(assessmentDisplayText(meaning)), style: _bodyStyle),
            const SizedBox(height: 8),
          ],
          Text(
            context.tr(
              r.isFollowUp
                  ? 'Kết quả theo dõi cho biết thay đổi so với lần đánh giá trước.'
                  : 'Kết quả dựa trên ảnh và câu trả lời của bạn. Đây là thông tin tham khảo.',
            ),
            style: meaning.isEmpty
                ? _bodyStyle
                : _bodyStyle.copyWith(
                    fontSize: 12.5,
                    color: BreathCareColors.textMuted,
                  ),
          ),
        ]),
        _ReportSection('Gợi ý dành cho bạn', Icons.volunteer_activism, [
          if (recommendation.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                context.tr(recommendation),
                style: _bodyStyle.copyWith(
                  fontWeight: FontWeight.w600,
                  color: BreathCareColors.textPrimary,
                ),
              ),
            ),
          for (final step in steps.take(_showAll ? steps.length : limit))
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 7, right: 10),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: BreathCareColors.primary,
                      ),
                      child: SizedBox.square(dimension: 6),
                    ),
                  ),
                  Expanded(child: Text(context.tr(step), style: _bodyStyle)),
                ],
              ),
            ),
          if (steps.length > limit)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _showAll = !_showAll),
                icon: Icon(
                  _showAll ? Icons.expand_less : Icons.expand_more_rounded,
                ),
                label: Text(
                  context.tr(
                    _showAll ? 'Thu gọn' : 'Xem thêm (${steps.length - limit})',
                  ),
                ),
              ),
            ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: BreathCareColors.primaryTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 18,
                  color: BreathCareColors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.tr('Đánh giá lại sau ${r.nextRecheckDays} ngày'),
                    style: _bodyStyle.copyWith(
                      fontWeight: FontWeight.w600,
                      color: BreathCareColors.primaryDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (widget.onGuide != null ||
              widget.onVisit != null ||
              widget.onCalendar != null) ...[
            const SizedBox(height: 8),
            for (final (title, callback) in [
              ('Hướng dẫn chải lưỡi', widget.onGuide),
              ('Hướng dẫn đi khám', widget.onVisit),
              ('Lịch chăm sóc', widget.onCalendar),
            ])
              if (callback != null)
                TextButton(
                  onPressed: callback,
                  child: Row(
                    children: [
                      Expanded(child: Text(context.tr(title))),
                      const Icon(Icons.chevron_right, size: 20),
                    ],
                  ),
                ),
          ],
        ]),
      ],
    );
  }
}

class _TongueWTCIAnalysisTab extends StatelessWidget {
  final List<TongueRegionWTCI> regions;
  final TongueSegmentationModelOutput? modelOutput;
  final ui.Image? capturedImage;
  final ui.Image? overlayImage;

  const _TongueWTCIAnalysisTab({
    required this.regions,
    required this.modelOutput,
    required this.capturedImage,
    required this.overlayImage,
  });

  @override
  Widget build(BuildContext context) {
    final totalCov = modelOutput?.totalCoveragePercent;
    final coatingColor = modelOutput?.coatingColorEstimate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (capturedImage != null) ...[
          TongueAnalyzedCanvasOverlay(
            image: capturedImage!,
            modelOutput:
                modelOutput ?? TongueSegmentationModelOutput(regions: regions),
            overlay: overlayImage,
            showBoundingBox: true,
            zoomToTongue: true,
            enableLayerSettings: true,
          ),
          const SizedBox(height: 16),
        ],
        if (coatingColor != null || modelOutput?.tongueExpert != null) ...[
          _ResultCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (coatingColor != null) ...[
                  Text(
                    context.tr('Màu rêu lưỡi (ước tính)'),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: BreathCareColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    coatingColor.displayLabel
                        .split(', ')
                        .map(context.tr)
                        .join(', '),
                    key: const ValueKey('coating-color-result'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: BreathCareColors.primaryDark,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    context.tr(
                      coatingColor.status == CoatingColorStatus.estimated
                          ? 'Ước tính màu trên toàn lưỡi. Kết quả đang thử nghiệm và có thể chưa chính xác.'
                          : coatingColor.status == CoatingColorStatus.uncertain
                          ? 'Ảnh chưa cho kết quả màu rõ. Bạn có thể chụp lại với ánh sáng đều.'
                          : 'Chưa phân tích được màu trên ảnh này. Các kết quả khác vẫn được lưu.',
                    ),
                    style: const TextStyle(fontSize: 12, height: 1.5),
                  ),
                ],
                if (modelOutput?.tongueExpert case final expert?) ...[
                  if (coatingColor != null) const Divider(height: 24),
                  Text(
                    context.tr('TonguExpert · Ước tính tham khảo'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${context.tr(expert.displayLabel)} · '
                    '${context.tr('Độ phủ rêu')} ${expert.coverage.toStringAsFixed(1)}%',
                    key: const ValueKey('tonguexpert-result'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: BreathCareColors.primaryDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr(
                      'Ước tính thử nghiệm trên toàn lưỡi có thể khác kết quả đo theo vùng.',
                    ),
                    style: const TextStyle(fontSize: 12, height: 1.5),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (regions.isNotEmpty || totalCov != null)
          _ResultCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Text(
                      context.tr('Rêu lưỡi theo từng vùng'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: BreathCareColors.textPrimary,
                      ),
                    ),
                    if (totalCov != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: BreathCareColors.primaryTint,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: BreathCareColors.primaryContainer,
                          ),
                        ),
                        child: Text(
                          context.tr(
                            'Toàn lưỡi ${totalCov.toStringAsFixed(1)}%',
                          ),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: BreathCareColors.primaryDark,
                          ),
                        ),
                      ),
                  ],
                ),
                if (regions.isNotEmpty) const SizedBox(height: 12),
                if (regions.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: BreathCareColors.background,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 20,
                          child: Text(
                            context.tr('Vùng trên lưỡi'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: BreathCareColors.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 13,
                          child: Text(
                            context.tr('Độ phủ'),
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: BreathCareColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final region in regions) ...[
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Color(
                          CoatingCoverageDisplay.color(
                            region.coatingCoveragePercentage,
                          ),
                        ),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 20,
                          child: Text(
                            context.tr(
                              assessmentDisplayText(region.regionName),
                            ),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: BreathCareColors.textPrimary,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 13,
                          child: Text(
                            context.tr(
                              CoatingCoverageDisplay.percent(
                                region.coatingCoveragePercentage,
                              ),
                            ),
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: BreathCareColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: BreathCareColors.border),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _TongueHygieneGuideTab extends StatefulWidget {
  final TongueBrushingGuide guide;

  const _TongueHygieneGuideTab({required this.guide});

  @override
  State<_TongueHygieneGuideTab> createState() => _TongueHygieneGuideTabState();
}

class _TongueHygieneGuideTabState extends State<_TongueHygieneGuideTab> {
  bool _showAfterCleanComparison = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 2. Hoạt họa chải lưỡi 60 FPS
        _AnimatedTongueBrushingView(isLeftHanded: widget.guide.isLeftHanded),
        const SizedBox(height: 16),

        // 3. Bí quyết chống buồn nôn
        _ResultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BreathCareIcon(
                    BreathCareIconType.tongueScraper,
                    size: 18,
                    color: BreathCareColors.primary,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('Cách giảm buồn nôn khi chải lưỡi'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: BreathCareColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: BreathCareColors.accentTint,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: BreathCareColors.accent),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info,
                      size: 16,
                      color: BreathCareColors.accentDark,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr(widget.guide.antiGagTechnique),
                        style: const TextStyle(
                          fontSize: 12,
                          color: BreathCareColors.accentDark,
                          fontWeight: FontWeight.w500,
                          height: 1.42,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              for (var idx = 0; idx < widget.guide.stepGuide.length; idx++) ...[
                if (idx > 0) const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: const BoxDecoration(
                        color: BreathCareColors.primaryTint,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${idx + 1}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: BreathCareColors.primaryDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        context.tr(widget.guide.stepGuide[idx]),
                        style: const TextStyle(
                          fontSize: 13,
                          color: BreathCareColors.textPrimary,
                          height: 1.38,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 4. So sánh Trước / Sau khi chải
        _ResultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Text(
                    context.tr('Minh họa trước và sau khi chải'),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: BreathCareColors.textPrimary,
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(
                      () => _showAfterCleanComparison =
                          !_showAfterCleanComparison,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _showAfterCleanComparison
                            ? BreathCareColors.primary
                            : BreathCareColors.primaryTint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        context.tr(
                          _showAfterCleanComparison
                              ? 'Sau khi chải'
                              : 'Trước khi chải',
                        ),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: _showAfterCleanComparison
                              ? Colors.white
                              : BreathCareColors.primaryDark,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 1.2,
                  child: Container(
                    color: const Color(0xFFE8DFD8),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.compare,
                          size: 36,
                          color: BreathCareColors.primary,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          context.tr(
                            _showAfterCleanComparison
                                ? 'Ảnh minh họa sau khi chải lưỡi.'
                                : 'Ảnh minh họa rêu ở gốc lưỡi trước khi chải.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: BreathCareColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AnimatedTongueBrushingView extends StatefulWidget {
  final bool isLeftHanded;

  const _AnimatedTongueBrushingView({required this.isLeftHanded});

  @override
  State<_AnimatedTongueBrushingView> createState() =>
      _AnimatedTongueBrushingViewState();
}

class _AnimatedTongueBrushingViewState
    extends State<_AnimatedTongueBrushingView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ResultCard(
      padding: 16,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final sweepProgress = _controller.value * 3.0;
          final currentWave = sweepProgress.floor().clamp(0, 2);
          final strokeFraction = (sweepProgress - currentWave).clamp(0.0, 1.0);
          final waveText = switch (currentWave) {
            0 => 'Đợt 1: Đang chải dải bên trái từ cuống ra đầu lưỡi',
            1 => 'Đợt 2: Đang chải dải ở giữa từ cuống ra đầu lưỡi',
            _ => 'Đợt 3: Đang chải dải bên phải từ cuống ra đầu lưỡi',
          };

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  BreathCareIcon(
                    BreathCareIconType.tongueScraper,
                    size: 18,
                    color: BreathCareColors.primary,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('Xem cách cạo lưỡi'),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                            color: BreathCareColors.textPrimary,
                          ),
                        ),
                        Text(
                          context.tr(
                            'Thao tác kéo nhẹ từ trong ra ngoài · Bắt đầu từng đợt từ trái sang phải',
                          ),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: BreathCareColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 230,
                  child: Container(
                    color: BreathCareColors.primaryDark,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(
                          painter: _TongueBrushingPainter(
                            currentWave: currentWave,
                            strokeFraction: strokeFraction,
                            isLeftHanded: widget.isLeftHanded,
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                context.tr('Cuống lưỡi · Bắt đầu chải từ đây'),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                  color: BreathCareColors.primaryContainer,
                                ),
                              ),
                              Text(
                                context.tr(
                                  'Đầu lưỡi · Kéo bàn chải ra ngoài kết thúc đợt',
                                ),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                  color: BreathCareColors.primaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: BreathCareColors.primaryTint,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: BreathCareColors.primaryContainer),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle,
                      size: 16,
                      color: BreathCareColors.primaryDark,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr(waveText),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: BreathCareColors.primaryDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: BreathCareColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Quy tắc chải sạch và êm ái:'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: BreathCareColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      context.tr(
                        '1. Lực chải nhẹ nhàng: Đặt bàn chải tiếp xúc êm trên bề mặt, tuyệt đối không ấn mạnh hay cạo rát gây tổn thương nhú lưỡi.',
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: BreathCareColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      context.tr(
                        '2. Thao tác một chiều từ trong ra ngoài: Kéo đều từ cuống lưỡi ra trước đầu lưỡi, không chải giật ngược vào trong họng.',
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: BreathCareColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      context.tr(
                        '3. Thứ tự 3 đợt: Quét lần lượt dải bên trái, sau đó chuyển sang dải giữa, rồi kết thúc ở dải bên phải; mỗi đợt lặp lại 3 đến 4 lần.',
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: BreathCareColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      context.tr('4. Súc miệng nhẹ nhàng sau khi chải lưỡi.'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: BreathCareColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TongueBrushingPainter extends CustomPainter {
  final int currentWave;
  final double strokeFraction;
  final bool isLeftHanded;

  // Pre-allocated Paints (Zero-Allocation 60 FPS per Gemini.md)
  static final Paint _fillPaint = Paint()..color = const Color(0xFFF7BDC7);
  static final Paint _borderPaint = Paint()
    ..color = const Color(0xFFE594A3)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5;
  static final Paint _lanePaint = Paint()
    ..color = const Color(0x73E594A3)
    ..strokeWidth = 1.2;
  static final Paint _trailPaint = Paint()
    ..color = BreathCareColors.primary.withValues(alpha: 0.24);
  static final Paint _headPaint = Paint()
    ..color = BreathCareColors.primary
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0;
  static final Paint _handlePaint = Paint()
    ..color = BreathCareColors.primary
    ..strokeWidth = 6.0
    ..strokeCap = StrokeCap.round;
  static final Paint _arrowPaint = Paint()
    ..color = BreathCareColors.primaryDark
    ..strokeWidth = 2.0
    ..strokeCap = StrokeCap.round;

  static const List<double> _waveOffsets = <double>[0.18, 0.50, 0.82];

  const _TongueBrushingPainter({
    required this.currentWave,
    required this.strokeFraction,
    required this.isLeftHanded,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final tongueTop = h * 0.10;
    final tongueBottom = h * 0.90;
    final tongueHeight = tongueBottom - tongueTop;
    final tongueLeft = w * 0.22;
    final tongueRight = w * 0.78;
    final tongueWidth = tongueRight - tongueLeft;

    final tonguePath = Path()
      ..moveTo(w * 0.5, tongueTop)
      ..cubicTo(
        w * 0.36,
        tongueTop - h * 0.03,
        tongueLeft + w * 0.04,
        tongueTop + h * 0.02,
        tongueLeft,
        tongueTop + tongueHeight * 0.22,
      )
      ..cubicTo(
        tongueLeft - w * 0.02,
        tongueTop + tongueHeight * 0.45,
        tongueLeft + w * 0.02,
        tongueTop + tongueHeight * 0.75,
        w * 0.32,
        tongueBottom - h * 0.03,
      )
      ..cubicTo(
        w * 0.42,
        tongueBottom,
        w * 0.58,
        tongueBottom,
        w * 0.68,
        tongueBottom - h * 0.03,
      )
      ..cubicTo(
        tongueRight - w * 0.02,
        tongueTop + tongueHeight * 0.75,
        tongueRight + w * 0.02,
        tongueTop + tongueHeight * 0.45,
        tongueRight,
        tongueTop + tongueHeight * 0.22,
      )
      ..cubicTo(
        tongueRight - w * 0.04,
        tongueTop + h * 0.02,
        w * 0.64,
        tongueTop - h * 0.03,
        w * 0.5,
        tongueTop,
      )
      ..close();

    canvas.drawPath(tonguePath, _fillPaint);
    canvas.drawPath(tonguePath, _borderPaint);

    final col1X = tongueLeft + tongueWidth / 3.0;
    final col2X = tongueLeft + (tongueWidth * 2.0) / 3.0;
    canvas.drawLine(
      Offset(col1X, tongueTop + h * 0.04),
      Offset(col1X, tongueBottom - h * 0.06),
      _lanePaint,
    );
    canvas.drawLine(
      Offset(col2X, tongueTop + h * 0.04),
      Offset(col2X, tongueBottom - h * 0.06),
      _lanePaint,
    );

    final brushCenterX = tongueLeft + tongueWidth * _waveOffsets[currentWave];
    final startY = tongueTop + h * 0.08;
    final endY = tongueBottom - h * 0.08;
    final brushCenterY = startY + (endY - startY) * strokeFraction;

    final trailHeight = brushCenterY - startY;
    if (trailHeight > 4.0) {
      final trailWidth = tongueWidth * 0.28;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            brushCenterX - trailWidth * 0.5,
            startY,
            trailWidth,
            trailHeight,
          ),
          const Radius.circular(8),
        ),
        _trailPaint,
      );
    }

    const headW = 28.0;
    const headH = 19.0;
    final handleAngleOffset = isLeftHanded ? -12.0 : 12.0;
    canvas.drawLine(
      Offset(brushCenterX, brushCenterY - headH / 2),
      Offset(brushCenterX + handleAngleOffset, brushCenterY - 51),
      _handlePaint,
    );
    // A hollow loop forms the scraping edge of a tongue scraper.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(brushCenterX, brushCenterY),
        width: headW,
        height: headH,
      ),
      _headPaint,
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(brushCenterX, brushCenterY + 1),
        width: headW - 7,
        height: headH - 7,
      ),
      0,
      3.141592653589793,
      false,
      _headPaint,
    );

    final arrowY = (brushCenterY + 12.0).clamp(0.0, tongueBottom - 6.0);
    canvas.drawLine(
      Offset(brushCenterX, arrowY),
      Offset(brushCenterX, arrowY + 8.0),
      _arrowPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _TongueBrushingPainter oldDelegate) =>
      oldDelegate.currentWave != currentWave ||
      oldDelegate.strokeFraction != strokeFraction ||
      oldDelegate.isLeftHanded != isLeftHanded;
}

class _ResultBottomFooter extends StatelessWidget {
  final VoidCallback onOpenConsultation;
  final VoidCallback onStartNewAssessment;

  const _ResultBottomFooter({
    required this.onOpenConsultation,
    required this.onStartNewAssessment,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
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
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact =
                      constraints.maxWidth <
                      MediaQuery.textScalerOf(context).scale(14) * 20;
                  Widget action(
                    String label,
                    IconData icon,
                    VoidCallback callback, {
                    required bool primary,
                  }) {
                    final color = primary
                        ? BreathCareColors.primary
                        : BreathCareColors.surface;
                    final ink = primary
                        ? Colors.white
                        : BreathCareColors.primaryDark;
                    return Expanded(
                      flex: compact ? (primary ? 11 : 10) : (primary ? 13 : 10),
                      child: Material(
                        color: color,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                          side: BorderSide(
                            color: primary
                                ? color
                                : BreathCareColors.borderStrong,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: callback,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: compact ? 6 : 9,
                                vertical: 10,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (!compact) ...[
                                    Icon(icon, size: 18, color: ink),
                                    const SizedBox(width: 7),
                                  ],
                                  Flexible(
                                    child: Text(
                                      context.tr(label),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: ink,
                                        fontSize: 14,
                                        height: 1.25,
                                        fontWeight: FontWeight.w600,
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

                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        action(
                          'Đánh giá lại',
                          Icons.refresh,
                          onStartNewAssessment,
                          primary: false,
                        ),
                        const SizedBox(width: 10),
                        action(
                          'Liên hệ bác sĩ',
                          Icons.medical_services,
                          onOpenConsultation,
                          primary: true,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BreathCareConsultationPage extends StatelessWidget {
  const BreathCareConsultationPage({
    super.key,
    required this.result,
    required this.person,
    required this.onShowVisitGuidance,
    this.onOpenCareSchedule,
  });

  final FullAssessmentResult result;
  final AssessmentPerson? person;
  final VoidCallback onShowVisitGuidance;
  final VoidCallback? onOpenCareSchedule;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BreathCareColors.background,
      body: Column(
        children: [
          _ResultTopBar(
            title: 'Tư vấn',
            onBack: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: BreathCareColors.maxContentWidth,
                ),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: result.usesWeightedQuestionnaire
                        ? _ResultReport(
                            result: result,
                            personLabel: person == null
                                ? context.tr('Tư vấn sau đánh giá')
                                : context.tr('Chào ${person!.name}'),
                            onVisit: onShowVisitGuidance,
                            onCalendar: onOpenCareSchedule,
                          )
                        : _TreatmentConsultation(
                            result: result,
                            onContactDoctor: onShowVisitGuidance,
                            onOpenCareSchedule: onOpenCareSchedule,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TreatmentConsultation extends StatelessWidget {
  final FullAssessmentResult result;
  final VoidCallback onContactDoctor;
  final VoidCallback? onOpenCareSchedule;

  const _TreatmentConsultation({
    required this.result,
    required this.onContactDoctor,
    this.onOpenCareSchedule,
  });

  @override
  Widget build(BuildContext context) {
    final specialty = RecommendedSpecialty.fromCode(
      result.recommendedSpecialty,
    );
    final isUrgent =
        result.hasRedFlag || specialty == RecommendedSpecialty.generalUrgent;
    final isPseudo =
        result.isPseudoHalitosis ||
        specialty == RecommendedSpecialty.pseudoHalitosisReassurance;

    final badgeColor = isUrgent
        ? BreathCareColors.alertText
        : (isPseudo
              ? const Color(0xFF0277BD)
              : (result.severityLevel >= 2
                    ? BreathCareColors.level2
                    : BreathCareColors.primaryDark));
    final badgeBg = isUrgent
        ? BreathCareColors.alertBg
        : (isPseudo
              ? const Color(0xFFE1F5FE)
              : (result.severityLevel >= 2
                    ? const Color(0xFFFFF3E0)
                    : BreathCareColors.primaryTint));

    final steps = result.treatmentAdviceSteps.isNotEmpty
        ? result.treatmentAdviceSteps
        : <String>[
            result.personalizedRecommendation,
            'Chải răng đủ 2–3 phút (2 lần/ngày sáng và tối) kết hợp chải lưỡi 3 đợt từ cuống ra đầu lưỡi.',
            'Đánh giá lại trên ứng dụng sau ${result.nextRecheckDays} ngày để theo dõi tiến triển.',
          ];

    final activeReminders = CareScheduleRepository.instance.cachedReminders
        .where((r) => r.isEnabled)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Định hướng chuyên khoa & Mức độ ưu tiên điều trị
        _ResultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    isUrgent
                        ? Icons.warning_amber_rounded
                        : Icons.local_hospital_outlined,
                    size: 18,
                    color: badgeColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('Bạn nên làm gì tiếp theo?'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: BreathCareColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: badgeColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.tr(specialty.displayName),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: badgeColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      context.tr(
                        assessmentDisplayText(
                          result.personalizedRecommendation,
                        ),
                      ),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: BreathCareColors.textPrimary,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _ConsultMetricChip(
                      label: 'Đánh giá lại',
                      value: 'Sau ${result.nextRecheckDays} ngày',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ConsultMetricChip(
                      label: 'Thời gian chải răng',
                      value:
                          CareScheduleRepository
                              .instance
                              .cachedProfile
                              ?.formattedBrushDuration ??
                          '2–3 phút',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. Phác đồ chăm sóc & điều trị cá thể hóa từng bước
        _ResultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.assignment_turned_in_outlined,
                    size: 18,
                    color: BreathCareColors.primary,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('Các bước chăm sóc'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: BreathCareColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (var idx = 0; idx < steps.length; idx++) ...[
                if (idx > 0) const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: const BoxDecoration(
                        color: BreathCareColors.primaryTint,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${idx + 1}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: BreathCareColors.primaryDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        context.tr(assessmentDisplayText(steps[idx])),
                        style: const TextStyle(
                          fontSize: 13,
                          color: BreathCareColors.textPrimary,
                          height: 1.42,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3. Lịch nhắc nhở tự động đã đồng bộ vào SQLite
        _ResultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.alarm_on,
                    size: 18,
                    color: BreathCareColors.primary,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('Lịch nhắc chăm sóc'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: BreathCareColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                context.tr(
                  activeReminders.isEmpty
                      ? 'Chưa có lịch nhắc đang bật. Bạn có thể đặt giờ nhắc chăm sóc.'
                      : 'Bạn có ${activeReminders.length} lịch nhắc đang bật.',
                ),
                style: const TextStyle(
                  fontSize: 12,
                  color: BreathCareColors.textSecondary,
                  height: 1.4,
                ),
              ),
              if (activeReminders.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (var i = 0; i < activeReminders.length && i < 4; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: BreathCareColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: BreathCareColors.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.notifications_active_outlined,
                          size: 16,
                          color: BreathCareColors.primaryDark,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                activeReminders[i].hasSystemTitle
                                    ? context.tr(activeReminders[i].title)
                                    : activeReminders[i].title,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: BreathCareColors.textPrimary,
                                ),
                              ),
                              Text(
                                context.tr(activeReminders[i].scheduleSummary),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: BreathCareColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
              if (onOpenCareSchedule != null) ...[
                const SizedBox(height: 12),
                InkWell(
                  onTap: onOpenCareSchedule,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: BreathCareColors.primaryTint,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: BreathCareColors.primaryContainer,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      context.tr('Mở trang chăm sóc'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: BreathCareColors.primaryDark,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 4. Kênh chuyển khám phối hợp & Lưu ý pháp lý
        _ResultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 18,
                    color: BreathCareColors.primaryDark,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('Thông tin liên hệ'),
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: BreathCareColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: BreathCareColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(
                        '• Răng – Hàm – Mặt: Bệnh viện Đại học Phenikaa và Phòng khám chuyên khoa Răng Hàm Mặt.',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: BreathCareColors.textPrimary,
                        height: 1.4,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      context.tr(
                        '• Thông tin về các chuyên khoa khác có trong mục gợi ý ở trên.',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: BreathCareColors.textPrimary,
                        height: 1.4,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      context.tr(
                        'Hãy trao đổi với nha sĩ hoặc bác sĩ nếu bạn còn lo lắng về hơi thở.',
                      ),
                      style: TextStyle(
                        fontSize: 11,
                        color: BreathCareColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onContactDoctor,
                  icon: const Icon(
                    Icons.support_agent,
                    size: 16,
                    color: BreathCareColors.primaryDark,
                  ),
                  label: Text(
                    context.tr('Xem thông tin liên hệ bác sĩ'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: BreathCareColors.primaryDark,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ConsultMetricChip extends StatelessWidget {
  final String label;
  final String value;

  const _ConsultMetricChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: BreathCareColors.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: BreathCareColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr(label),
            style: const TextStyle(
              fontSize: 10.5,
              color: BreathCareColors.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            context.tr(value),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: BreathCareColors.primaryDark,
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final Widget child;
  final double padding;

  const _ResultCard({required this.child, this.padding = 18});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: BreathCareColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BreathCareColors.border),
      ),
      child: child,
    );
  }
}
