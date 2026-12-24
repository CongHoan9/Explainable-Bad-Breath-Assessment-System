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
  // Mở thẳng thẻ Phân tích khi xem lại một lượt có ảnh.
  late int _selectedTab = widget.historyEntry && widget.capturedImage != null
      ? 1
      : 0;

  static const List<String> _tabTitles = <String>[
    'Tổng quan',
    'Phân tích',
    'Hướng dẫn chải lưỡi',
  ];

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

  @override
  Widget build(BuildContext context) {
    return Container(
      color: BreathCareColors.background,
      child: Column(
        children: [
          _ResultTopBar(onBack: widget.onBackToHome),
          if (widget.assessedPersonLabel != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Text(
                widget.assessedPersonLabel!,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          _ResultTabHeader(
            tabTitles: _tabTitles,
            selectedTab: _selectedTab,
            onTabSelected: (idx) => setState(() => _selectedTab = idx),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: BreathCareColors.maxContentWidth,
                ),
                child: ScreenEntrance(
                  key: ValueKey(_selectedTab),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: _selectedTab == 1 ? 8 : 18,
                      vertical: 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_selectedTab == 1 &&
                            widget.historyEntry &&
                            widget.capturedImage == null)
                          Padding(
                            padding: EdgeInsets.only(bottom: 14),
                            child: Text(
                              context.tr(
                                'Lần đánh giá này chưa có ảnh phân tích được lưu.',
                              ),
                            ),
                          ),
                        if (_selectedTab == 1 &&
                            widget.historyEntry &&
                            widget.capturedImage != null &&
                            (widget
                                        .result
                                        .tongueSegmentation
                                        ?.gridFrame
                                        .length ??
                                    0) !=
                                4)
                          Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                              context.tr(
                                'Ảnh cũ thiếu khung định hướng. Hãy đánh giá lại để xác nhận cuống và đầu lưỡi.',
                              ),
                            ),
                          ),
                        if (_selectedTab == 0)
                          _OverviewAndSeverityTab(result: widget.result)
                        else if (_selectedTab == 1)
                          _TongueWTCIAnalysisTab(
                            regions: widget.result.tongueRegions,
                            modelOutput: widget.result.tongueSegmentation,
                            capturedImage: widget.capturedImage,
                            overlayImage: widget.overlayImage,
                            coatingOnlyOverlayImage:
                                widget.coatingOnlyOverlayImage,
                          )
                        else
                          _TongueHygieneGuideTab(
                            guide: widget.result.tongueBrushingGuide,
                          ),
                        const SizedBox(height: 8),
                      ],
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

class _ResultTabHeader extends StatelessWidget {
  final List<String> tabTitles;
  final int selectedTab;
  final ValueChanged<int> onTabSelected;

  const _ResultTabHeader({
    required this.tabTitles,
    required this.selectedTab,
    required this.onTabSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: BreathCareColors.surface,
        border: Border(bottom: BorderSide(color: BreathCareColors.border)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: BreathCareColors.maxContentWidth,
          ),
          child: Row(
            children: List<Widget>.generate(tabTitles.length, (index) {
              final isSelected = selectedTab == index;
              return Expanded(
                child: InkWell(
                  onTap: () => onTabSelected(index),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 46),
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 4,
                    ),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: isSelected
                              ? BreathCareColors.primary
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      context.tr(tabTitles[index]),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.2,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: isSelected
                            ? BreathCareColors.primaryDark
                            : BreathCareColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _OverviewAndSeverityTab extends StatelessWidget {
  final FullAssessmentResult result;

  const _OverviewAndSeverityTab({required this.result});

  @override
  Widget build(BuildContext context) {
    final levels = BreathCareColors.levelLut;
    final levelColor = levels[result.severityLevel.clamp(0, levels.length - 1)];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ResultCard(
          padding: 20,
          child: Column(
            children: [
              Text(
                context.tr(
                  result.isFollowUp
                      ? 'TIẾN TRIỂN TỰ ĐÁNH GIÁ'
                      : result.usesWeightedQuestionnaire
                      ? 'MỨC NGUY CƠ ƯỚC TÍNH'
                      : 'MỨC ĐỘ HÔI MIỆNG ƯỚC TÍNH',
                ),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: BreathCareColors.textSecondary,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: levelColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: levelColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: levelColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        context.tr(result.severityTitle),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: levelColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. Giải thích AI
        _ResultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.auto_awesome,
                    size: 18,
                    color: BreathCareColors.primary,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('Kết quả này có ý nghĩa gì?'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: BreathCareColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                context.tr(
                  [
                    if (result.consultationIntro.isNotEmpty)
                      result.consultationIntro,
                    assessmentOverview(result),
                  ].join('\n\n'),
                ),
                style: const TextStyle(
                  fontSize: 13,
                  color: BreathCareColors.textPrimary,
                  height: 1.54,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: BreathCareColors.background,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info,
                      size: 14,
                      color: BreathCareColors.textMuted,
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        context.tr(
                          'Kết quả dựa trên ảnh và câu trả lời của bạn. Đây là thông tin tham khảo.',
                        ),
                        style: TextStyle(
                          fontSize: 11,
                          color: BreathCareColors.textSecondary,
                          height: 1.36,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3. Yếu tố nên chú ý
        if (result.causeAnalysis.isNotEmpty)
          _ResultCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Yếu tố nên chú ý'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: BreathCareColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 14),
                for (var i = 0; i < result.causeAnalysis.length; i++) ...[
                  if (i > 0) const SizedBox(height: 14),
                  Text(
                    context.tr(
                      assessmentDisplayText(result.causeAnalysis[i].causeName),
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: BreathCareColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr(
                      assessmentDisplayText(
                        result.causeAnalysis[i].description,
                      ),
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      color: BreathCareColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (result.causeAnalysis.isNotEmpty) const SizedBox(height: 16),

        // 4. Khuyến nghị cá thể hóa
        _ResultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.volunteer_activism,
                    size: 18,
                    color: BreathCareColors.primary,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('Gợi ý dành cho bạn'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: BreathCareColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (result.consultationBranch.isNotEmpty) ...[
                for (final step in result.treatmentAdviceSteps)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('• $step'),
                  ),
                const Divider(),
                Text(
                  context.tr('Đánh giá lại sau ${result.nextRecheckDays} ngày'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                context.tr(
                  assessmentDisplayText(result.personalizedRecommendation),
                ),
                style: const TextStyle(
                  fontSize: 13,
                  color: BreathCareColors.textPrimary,
                  height: 1.48,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// Hiển thị màu ước tính và độ phủ rêu toàn lưỡi cùng sáu vùng.
class _TongueWTCIAnalysisTab extends StatelessWidget {
  final List<TongueRegionWTCI> regions;
  final TongueSegmentationModelOutput? modelOutput;
  final ui.Image? capturedImage;
  final ui.Image? overlayImage;
  final ui.Image? coatingOnlyOverlayImage;

  const _TongueWTCIAnalysisTab({
    required this.regions,
    required this.modelOutput,
    required this.capturedImage,
    required this.overlayImage,
    required this.coatingOnlyOverlayImage,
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
            overlay: coatingOnlyOverlayImage ?? overlayImage,
            showBoundingBox: true,
            zoomToTongue: true,
            enableLayerSettings: true,
          ),
          const SizedBox(height: 16),
        ],
        if (coatingColor != null) ...[
          _ResultCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                if (modelOutput?.tongueExpert case final expert?) ...[
                  const Divider(height: 24),
                  Text(
                    context.tr('TonguExpert · Ước tính tham khảo'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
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
                    context.tr('Mô hình thử nghiệm ước tính trên toàn lưỡi. Kết quả có thể khác phép đo theo vùng và không ảnh hưởng đến điểm nguy cơ.'),
                    style: const TextStyle(fontSize: 12, height: 1.5),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        _ResultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      context.tr('Rêu lưỡi theo từng vùng'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: BreathCareColors.textPrimary,
                      ),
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
                        context.tr('Toàn lưỡi ${totalCov.toStringAsFixed(1)}%'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: BreathCareColors.primaryDark,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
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
                          context.tr(assessmentDisplayText(region.regionName)),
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
                        onTap: onStartNewAssessment,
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
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.refresh,
                                size: 16,
                                color: BreathCareColors.textSecondary,
                              ),
                              SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  context.tr('Đánh giá lại'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                    color: BreathCareColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 18,
                    child: Material(
                      color: BreathCareColors.primary,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: onOpenConsultation,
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
                              Icon(
                                Icons.medical_services,
                                size: 16,
                                color: Colors.white,
                              ),
                              SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  context.tr('Liên hệ bác sĩ'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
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
                        ? _WeightedConsultation(
                            result: result,
                            person: person,
                            onContactDoctor: onShowVisitGuidance,
                            onOpenCareSchedule: onOpenCareSchedule,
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

// Chỉ lượt đầy đủ có đủ điểm thành phần mới hiện tổng trên 100.
class _WeightedConsultation extends StatelessWidget {
  const _WeightedConsultation({
    required this.result,
    required this.person,
    required this.onContactDoctor,
    this.onOpenCareSchedule,
  });

  final FullAssessmentResult result;
  final AssessmentPerson? person;
  final VoidCallback onContactDoctor;
  final VoidCallback? onOpenCareSchedule;

  String _format(double value) => value
      .toStringAsFixed(3)
      .replaceFirst(RegExp(r'\.?0+$'), '')
      .replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final name = person?.name;
    final occupation = person?.occupation ?? '';
    final total = result.weightedTotal;
    final title = Theme.of(context).textTheme.titleMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ResultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name == null
                    ? context.tr('Tư vấn sau đánh giá')
                    : context.tr('Chào $name'),
                style: title,
              ),
              if (occupation.isNotEmpty) Text(occupation),
              if (result.consultationIntro.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(context.tr(result.consultationIntro)),
              ],
              const SizedBox(height: 12),
              if (total != null)
                Text(
                  context.tr('$total / 100 điểm'),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              Text(context.tr(result.severityTitle), style: title),
              const SizedBox(height: 12),
              for (final (label, score, maximum) in [
                ('Ảnh lưỡi', result.imageRiskScore, 35),
                if (!result.isFollowUp)
                  ('Khoang miệng', result.oralRiskScore, 45),
                if (!result.isFollowUp)
                  ('Ngoài miệng và thói quen', result.extraOralRiskScore, 20),
              ]) ...[
                Row(
                  children: [
                    Expanded(child: Text(context.tr(label))),
                    Text(
                      context.tr(
                        score == null
                            ? 'Chưa có điểm'
                            : '${_format(score)} / $maximum',
                      ),
                    ),
                  ],
                ),
                if (score != null) ...[
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: (score / maximum).clamp(0.0, 1.0),
                  ),
                ],
                const SizedBox(height: 10),
              ],
              Text(
                context.tr(
                  result.isFollowUp
                      ? 'Kết quả theo dõi cho biết thay đổi so với lần đánh giá trước.'
                      : 'Điểm sàng lọc mang tính tham khảo.',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _ResultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(
                  result.isFollowUp
                      ? 'Thay đổi từ lần trước'
                      : 'Yếu tố cần chú ý',
                ),
                style: title,
              ),
              const SizedBox(height: 8),
              Text(context.tr(result.aiExplanation)),
              const SizedBox(height: 12),
              Text(context.tr('Việc nên làm'), style: title),
              for (final step in result.treatmentAdviceSteps)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('• $step'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _ResultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('Khám và theo dõi'), style: title),
              const SizedBox(height: 8),
              Text(context.tr(result.personalizedRecommendation)),
              const SizedBox(height: 8),
              Text(
                context.tr(
                  'Đánh giá lại sau ${result.nextRecheckDays} ngày để so sánh kết quả.',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: onContactDoctor,
                    child: Text(context.tr('Hướng dẫn đi khám')),
                  ),
                  if (onOpenCareSchedule != null)
                    TextButton(
                      onPressed: onOpenCareSchedule,
                      child: Text(context.tr('Lịch chăm sóc')),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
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
