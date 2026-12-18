import 'package:material_ui/material_ui.dart';

import '../l10n/language.dart';
import '../data/database/breath_care_database.dart';
import '../data/database/care_schedule_repository.dart';
import '../data/database/care_tracking_models.dart';
import 'breath_care_icons.dart';
import 'components/brushing_timer_dialog.dart';
import 'theme/breath_care_theme.dart';

/// Giao diện Trang chủ BreathCare tuân thủ Fluid Layout & Flexible Box Model:
/// - Ràng buộc maxWidth = 560 trên Tablet/Foldable.
/// - Touch target tối thiểu 44..48dp, không khóa cứng chiều cao nút.
class BreathCareHomeScreen extends StatefulWidget {
  final VoidCallback onStartAssessment;
  final VoidCallback onViewHistory;
  final VoidCallback onOpenCare;
  final VoidCallback onOpenConsultation;
  final VoidCallback onOpenSettings;
  final bool signedIn;
  final GlobalKey? assessmentGuideKey;
  final VoidCallback? onShowGuide;
  final bool showGuideOffer;

  const BreathCareHomeScreen({
    super.key,
    required this.onStartAssessment,
    required this.onViewHistory,
    required this.onOpenCare,
    required this.onOpenConsultation,
    required this.onOpenSettings,
    required this.signedIn,
    this.assessmentGuideKey,
    this.onShowGuide,
    this.showGuideOffer = false,
  });

  @override
  State<BreathCareHomeScreen> createState() => _BreathCareHomeScreenState();
}

class _BreathCareHomeScreenState extends State<BreathCareHomeScreen> {
  // Dùng mục tiêu trong hồ sơ và ghi thời gian chải thực tế khi lưu.
  Future<void> _launchQuickTimer() async {
    final targetSec =
        CareScheduleRepository.instance.cachedProfile?.targetBrushDurationSec ??
        120;
    final res = await BrushingTimerDialog.show(
      context,
      initialTargetSeconds: targetSec,
    );
    if (res != null && BreathCareDatabase.instance.isOpen) {
      await CareScheduleRepository.instance.logCareActivity(
        activityType: CareReminderType.brushTeeth,
        durationSec: res.elapsedSeconds,
        note: 'Hoàn thành bộ đếm giờ nhanh từ Trang chủ',
      );
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final care = CareScheduleRepository.instance;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: BreathCareColors.maxContentWidth,
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            18,
            14,
            18,
            14 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BreathCareHeroBanner(
                onStartAssessment: widget.onStartAssessment,
                assessmentGuideKey: widget.assessmentGuideKey,
              ),
              const SizedBox(height: 16),
              if (widget.showGuideOffer && widget.onShowGuide != null) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: BreathCareColors.primaryTint,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: BreathCareColors.borderStrong),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        context.tr('Bạn mới dùng BreathCare?'),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: BreathCareColors.primaryDark,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        context.tr('Xem vị trí các nút và cách bắt đầu.'),
                        style: TextStyle(fontSize: 12, height: 1.4),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: widget.onShowGuide,
                        icon: const Icon(Icons.touch_app_outlined),
                        label: Text(context.tr('Xem hướng dẫn')),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              _ConsultationHero(onTap: widget.onOpenConsultation),
              const SizedBox(height: 16),
              BreathCareProcessCard(onStepClick: widget.onStartAssessment),
              const SizedBox(height: 16),
              if (widget.signedIn) ...[
                _HomeDailyCareCard(
                  adherence: care.cachedAdherence,
                  brushDurationLabel:
                      care.cachedProfile?.formattedBrushDuration ?? '2 phút',
                  onStartTimer: _launchQuickTimer,
                  onManageReminders: widget.onOpenCare,
                ),
                const SizedBox(height: 16),
              ],
              BreathCareShortcutsRow(
                onViewHistory: widget.onViewHistory,
                onOpenSettings: widget.onOpenSettings,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeDailyCareCard extends StatelessWidget {
  final CareAdherenceSummary adherence;
  final String brushDurationLabel;
  final VoidCallback onStartTimer;
  final VoidCallback onManageReminders;

  const _HomeDailyCareCard({
    required this.adherence,
    required this.brushDurationLabel,
    required this.onStartTimer,
    required this.onManageReminders,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BreathCareColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  context.tr('Việc chăm sóc hôm nay'),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: BreathCareColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: BreathCareColors.primaryTint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  context.tr('Chuỗi ${adherence.currentStreakDays} ngày'),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: BreathCareColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              'Mục tiêu chải răng: $brushDurationLabel · Đã xong hôm nay: ${adherence.todayCompletedCount}/${adherence.todayTotalDailyReminders}',
            ),
            style: const TextStyle(
              fontSize: 11.5,
              color: BreathCareColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Material(
                  color: BreathCareColors.primary,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: onStartTimer,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 10,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.timer_outlined,
                            size: 15,
                            color: Colors.white,
                          ),
                          SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              context.tr('Bấm giờ chải răng'),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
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
              const SizedBox(width: 8),
              Expanded(
                child: Material(
                  color: BreathCareColors.primaryTint,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: onManageReminders,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 10,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.notifications_outlined,
                            size: 15,
                            color: BreathCareColors.primaryDark,
                          ),
                          SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              context.tr('Lịch nhắc nhở'),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: BreathCareColors.primaryDark,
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
        ],
      ),
    );
  }
}

class BreathCareTopBar extends StatelessWidget {
  final VoidCallback onNotificationClick;
  final VoidCallback onMenuClick;
  final String title;
  final VoidCallback? onBack;
  final int unreadCount;
  final GlobalKey? menuGuideKey;
  final VoidCallback? onShowGuide;

  const BreathCareTopBar({
    super.key,
    required this.onNotificationClick,
    required this.onMenuClick,
    required this.title,
    this.onBack,
    this.unreadCount = 0,
    this.menuGuideKey,
    this.onShowGuide,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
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
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Row(
                children: [
                  _TopIconButton(
                    key: menuGuideKey,
                    tooltip: context.tr(
                      onBack == null ? 'Mở menu' : 'Quay lại',
                    ),
                    icon: onBack == null ? Icons.menu : Icons.arrow_back,
                    onTap: onBack ?? onMenuClick,
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        const Text(
                          'BREATH CARE',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: BreathCareColors.primary,
                            letterSpacing: 1.7,
                          ),
                        ),
                        Text(
                          context.tr(title),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: BreathCareColors.primaryDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onShowGuide != null) ...[
                    _TopIconButton(
                      tooltip: context.tr('Hướng dẫn sử dụng'),
                      icon: Icons.help_outline,
                      onTap: onShowGuide!,
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (onBack == null)
                    Badge(
                      isLabelVisible: unreadCount > 0,
                      label: Text(
                        context.tr(unreadCount > 99 ? '99+' : '$unreadCount'),
                      ),
                      child: _TopIconButton(
                        tooltip: context.tr('Thông báo'),
                        icon: Icons.notifications_outlined,
                        onTap: onNotificationClick,
                      ),
                    )
                  else
                    const SizedBox(width: 48),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _TopIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.tr(tooltip),
    onPressed: onTap,
    style: IconButton.styleFrom(
      foregroundColor: BreathCareColors.primaryDark,
      side: const BorderSide(color: BreathCareColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    icon: Icon(icon, size: 22),
  );
}

class BreathCareHeroBanner extends StatelessWidget {
  final VoidCallback onStartAssessment;
  final GlobalKey? assessmentGuideKey;

  const BreathCareHeroBanner({
    super.key,
    required this.onStartAssessment,
    this.assessmentGuideKey,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: <Color>[
              BreathCareColors.primaryDark,
              BreathCareColors.primary,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -8,
              right: -8,
              child: Transform.rotate(
                angle: -0.26,
                child: BreathCareIcon(
                  BreathCareIconType.scanLine,
                  color: Colors.white.withValues(alpha: 0.08),
                  size: 140,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('Tự tin hơn trong\ntừng lời nói.'),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      height: 1.32,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    context.tr(
                      'Chụp ảnh lưỡi, trả lời vài câu hỏi và xem gợi ý chăm sóc.',
                    ),
                    style: TextStyle(
                      color: BreathCareColors.primaryContainer,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Material(
                    key: assessmentGuideKey,
                    color: BreathCareColors.accent,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: onStartAssessment,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 46),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 13,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                context.tr('Bắt đầu đánh giá'),
                                style: TextStyle(
                                  color: BreathCareColors.onAccent,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            SizedBox(width: 8),
                            BreathCareIcon(
                              BreathCareIconType.arrowRight,
                              color: BreathCareColors.onAccent,
                              size: 16,
                              strokeWidth: 2.2,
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
        ),
      ),
    );
  }
}

class BreathCareProcessCard extends StatelessWidget {
  final VoidCallback onStepClick;

  const BreathCareProcessCard({super.key, required this.onStepClick});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BreathCareColors.border),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  context.tr('Cách đánh giá'),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: BreathCareColors.textPrimary,
                  ),
                ),
              ),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  context.tr('3 bước'),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: BreathCareColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _StepItem(
                  stepNumber: '01',
                  label: 'Chụp ảnh lưỡi',
                  icon: BreathCareIconType.camera,
                  onTap: onStepClick,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StepItem(
                  stepNumber: '02',
                  label: 'Trả lời câu hỏi',
                  icon: BreathCareIconType.listChecks,
                  onTap: onStepClick,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StepItem(
                  stepNumber: '03',
                  label: 'Xem kết quả',
                  icon: BreathCareIconType.chartColumns,
                  onTap: onStepClick,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepItem extends StatelessWidget {
  final String stepNumber;
  final String label;
  final BreathCareIconType icon;
  final VoidCallback onTap;

  const _StepItem({
    required this.stepNumber,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: BreathCareColors.primaryTint,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: BreathCareIcon(
                    icon,
                    color: BreathCareColors.primary,
                    size: 19,
                  ),
                ),
                Text(
                  context.tr(stepNumber),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: BreathCareColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              context.tr(label),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: BreathCareColors.textSecondary,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BreathCareShortcutsRow extends StatelessWidget {
  final VoidCallback onViewHistory;
  final VoidCallback onOpenSettings;

  const BreathCareShortcutsRow({
    super.key,
    required this.onViewHistory,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ShortcutTile(
            label: 'Lịch sử',
            icon: Icons.history,
            onTap: onViewHistory,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ShortcutTile(
            label: 'Cài đặt',
            icon: Icons.settings_outlined,
            onTap: onOpenSettings,
          ),
        ),
      ],
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _ShortcutTile({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: BreathCareColors.border),
          ),
          child: Row(
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: BreathCareColors.primaryTint,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: BreathCareColors.primary, size: 16),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.tr(label),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: BreathCareColors.primaryDark,
                  ),
                ),
              ),
              const BreathCareIcon(
                BreathCareIconType.chevronRight,
                color: BreathCareColors.textSecondary,
                size: 12,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConsultationHero extends StatelessWidget {
  const _ConsultationHero({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: BreathCareColors.primaryTint,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: BreathCareColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final iconWidth = constraints.maxWidth * .32;
          return Stack(
            children: [
              Positioned(
                top: 0,
                right: 0,
                bottom: 0,
                width: iconWidth,
                child: const _ConsultationHeroArt(),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16, 16, iconWidth + 12, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Tư vấn'),
                      style: TextStyle(
                        color: BreathCareColors.primaryDark,
                        fontSize: 18,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 7),
                    Text(
                      context.tr('Hỗ trợ qua tin nhắn.'),
                      style: TextStyle(
                        color: BreathCareColors.textSecondary,
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                    SizedBox(height: 10),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            context.tr('Mở tư vấn'),
                            style: TextStyle(
                              color: BreathCareColors.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(
                          Icons.arrow_forward,
                          color: BreathCareColors.primary,
                          size: 18,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _ConsultationHeroArt extends StatelessWidget {
  const _ConsultationHeroArt();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Center(
      child: FractionallySizedBox(
        widthFactor: .8,
        child: AspectRatio(
          aspectRatio: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: BreathCareColors.primaryContainer,
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Padding(
              padding: EdgeInsets.all(14),
              child: FittedBox(
                child: BreathCareIcon(
                  BreathCareIconType.stethoscope,
                  color: BreathCareColors.primary,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class BreathCareBottomNav extends StatelessWidget {
  final String selectedTab;
  final ValueChanged<String> onTabSelected;
  final Map<String, GlobalKey> guideKeys;

  const BreathCareBottomNav({
    super.key,
    required this.selectedTab,
    required this.onTabSelected,
    this.guideKeys = const {},
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: BreathCareColors.maxContentWidth,
          ),
          child: Material(
            key: const ValueKey('floating-bottom-nav'),
            color: BreathCareColors.surface,
            elevation: 8,
            shadowColor: const Color(0x6602346F),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: const BorderSide(color: BreathCareColors.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Row(
                children: [
                  Expanded(
                    child: _BottomNavItem(
                      key: guideKeys['home'],
                      icon: BreathCareIconType.house,
                      label: 'Trang chủ',
                      isSelected: selectedTab == 'home',
                      onTap: () => onTabSelected('home'),
                    ),
                  ),
                  Expanded(
                    child: _BottomNavItem(
                      key: guideKeys['consultation'],
                      icon: BreathCareIconType.stethoscope,
                      label: 'Tư vấn',
                      isSelected: selectedTab == 'consultation',
                      onTap: () => onTabSelected('consultation'),
                    ),
                  ),
                  Expanded(
                    child: _BottomNavItem(
                      key: guideKeys['diagnosis'],
                      icon: BreathCareIconType.scanLine,
                      label: 'Chẩn đoán',
                      isSelected: selectedTab == 'diagnosis',
                      onTap: () => onTabSelected('diagnosis'),
                    ),
                  ),
                  Expanded(
                    child: _BottomNavItem(
                      key: guideKeys['history'],
                      icon: BreathCareIconType.history,
                      label: 'Lịch sử',
                      isSelected: selectedTab == 'history',
                      onTap: () => onTabSelected('history'),
                    ),
                  ),
                  Expanded(
                    child: _BottomNavItem(
                      key: guideKeys['account'],
                      icon: BreathCareIconType.userRound,
                      label: 'Cá nhân',
                      isSelected: selectedTab == 'account',
                      onTap: () => onTabSelected('account'),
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

class _BottomNavItem extends StatelessWidget {
  final BreathCareIconType icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _BottomNavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = isSelected
        ? BreathCareColors.primaryDark
        : BreathCareColors.textSecondary;
    return Tooltip(
      message: context.tr(label),
      child: Semantics(
        selected: isSelected,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(19),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            decoration: BoxDecoration(
              color: isSelected
                  ? BreathCareColors.primaryContainer
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(19),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                BreathCareIcon(icon, color: activeColor, size: 20),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    context.tr(label),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: activeColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
