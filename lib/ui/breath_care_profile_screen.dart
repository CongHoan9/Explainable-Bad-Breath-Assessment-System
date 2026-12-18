import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;

import '../l10n/language.dart';
import '../data/care_notification_service.dart';

import '../data/database/breath_care_database.dart';
import '../data/database/care_schedule_repository.dart';
import '../data/database/care_tracking_models.dart';
import '../data/history/assessment_history_models.dart';
import '../data/history/assessment_history_repository.dart';
import '../data/local_account_repository.dart';
import 'components/assessment_display_text.dart';
import 'components/brushing_timer_dialog.dart';
import 'theme/breath_care_theme.dart';

enum BreathCareProfileSection { dailyCare, application, reminders }

/// Dùng chung cho chăm sóc hằng ngày, lịch nhắc và cài đặt ứng dụng.
class BreathCareProfileScreen extends StatefulWidget {
  final LocalAccount? account;
  final BreathCareProfileSection section;
  final VoidCallback onViewHistory;
  final Widget? applicationPreferences;

  const BreathCareProfileScreen({
    super.key,
    this.account,
    required this.section,
    required this.onViewHistory,
    this.applicationPreferences,
  });

  @override
  State<BreathCareProfileScreen> createState() =>
      _BreathCareProfileScreenState();
}

class _BreathCareProfileScreenState extends State<BreathCareProfileScreen> {
  UserProfileRecord? _profile;
  List<CareReminder> _reminders = <CareReminder>[];
  CareAdherenceSummary _adherence = const CareAdherenceSummary();
  List<AssessmentHistorySummary> _historyList = const [];
  bool _isLoading = false;
  @override
  void initState() {
    super.initState();
    if (widget.section != BreathCareProfileSection.application) {
      _loadFromCache();
      unawaited(_syncFromDatabase());
    }
  }

  void _loadFromCache() {
    _profile = CareScheduleRepository.instance.cachedProfile;
    _reminders = CareScheduleRepository.instance.cachedReminders
        .where((item) => !item.isAppointment)
        .toList();
    _adherence = CareScheduleRepository.instance.cachedAdherence;
    _historyList = AssessmentHistoryRepository.getAll()
        .where((item) => item.person?.isSelf == true)
        .toList();
  }

  // Tách lịch hẹn một lần khỏi danh sách nhắc chăm sóc định kỳ.
  Future<void> _syncFromDatabase() async {
    if (!BreathCareDatabase.instance.isOpen) return;
    if (mounted) setState(() => _isLoading = true);
    try {
      final profile = await CareScheduleRepository.instance.getProfile();
      final reminders = await CareScheduleRepository.instance.getReminders();
      final adherence = await CareScheduleRepository.instance
          .calculateAdherenceSummary();
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _reminders = reminders.where((item) => !item.isAppointment).toList();
        _adherence = adherence;
        _isLoading = false;
      });
      final history = await AssessmentHistoryRepository.instance
          .loadSummaries();
      if (mounted) {
        setState(() {
          _historyList = history
              .where((item) => item.person?.isSelf == true)
              .toList();
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updateBrushDurationTarget(int seconds) async {
    if (BreathCareDatabase.instance.isOpen) {
      await CareScheduleRepository.instance.updateTargetBrushDuration(seconds);
      await _syncFromDatabase();
    } else if (_profile != null) {
      setState(() {
        _profile = _profile!.copyWith(targetBrushDurationSec: seconds);
      });
    }
  }

  Future<void> _toggleReminder(CareReminder reminder, bool enabled) async {
    if (BreathCareDatabase.instance.isOpen) {
      await CareScheduleRepository.instance.toggleReminder(
        reminder.id,
        enabled,
      );
      await _syncFromDatabase();
      if (enabled && !(await CareNotificationService.state()).enabled) {
        await CareNotificationService.requestPermission();
      }
    } else {
      setState(() {
        _reminders = _reminders
            .map(
              (r) => r.id == reminder.id ? r.copyWith(isEnabled: enabled) : r,
            )
            .toList();
      });
    }
  }

  Future<void> _markReminderDoneToday(CareReminder reminder) async {
    if (BreathCareDatabase.instance.isOpen) {
      await CareScheduleRepository.instance.logCareActivity(
        reminderId: reminder.id,
        activityType: reminder.type,
        durationSec: reminder.targetDurationSec,
        note: 'Hoàn thành từ màn hình Chăm sóc hàng ngày',
      );
      await _syncFromDatabase();
    }
  }

  // Ghi thời lượng thực tế, kể cả khi người dùng dừng trước mục tiêu.
  Future<void> _openBrushingTimer() async {
    final targetSec = _profile?.targetBrushDurationSec ?? 120;
    final res = await BrushingTimerDialog.show(
      context,
      initialTargetSeconds: targetSec,
    );
    if (res == null) return;
    if (BreathCareDatabase.instance.isOpen) {
      String? brushRemId;
      for (final r in _reminders) {
        if (r.type == CareReminderType.brushTeeth && r.isEnabled) {
          brushRemId = r.id;
          break;
        }
      }
      await CareScheduleRepository.instance.logCareActivity(
        reminderId: brushRemId,
        activityType: CareReminderType.brushTeeth,
        durationSec: res.elapsedSeconds,
        note: res.completedFullTarget
            ? 'Hoàn thành đủ mục tiêu ${res.targetSeconds}s'
            : 'Thực hiện ${res.elapsedSeconds}s/${res.targetSeconds}s',
      );
      await _syncFromDatabase();
    }
  }

  Future<void> _showAddReminderDialog() async {
    var selectedType = CareReminderType.brushTeeth;
    var selectedHour = 12;
    var selectedMinute = 30;
    var durationSec = 180;
    final titleController = TextEditingController(
      text: context.tr('Tăng thời gian chải răng buổi trưa'),
    );
    final descController = TextEditingController(
      text: context.tr(
        'Chải răng kỹ sau bữa ăn 30 phút và súc miệng nước lọc.',
      ),
    );

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: BreathCareColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            context.tr('Thêm nhắc nhở chăm sóc'),
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.tr('Loại nhắc nhở'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: BreathCareColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final type in const <CareReminderType>[
                      CareReminderType.brushTeeth,
                      CareReminderType.tongueScrape,
                      CareReminderType.flossInterdental,
                      CareReminderType.hydration,
                      CareReminderType.gerdHabit,
                    ])
                      InkWell(
                        onTap: () => setDialogState(() {
                          selectedType = type;
                          titleController.text = context.tr(switch (type) {
                            CareReminderType.brushTeeth =>
                              'Tăng thời gian chải răng (3 phút)',
                            CareReminderType.tongueScrape =>
                              'Chải lưỡi nhẹ nhàng 3 đợt',
                            CareReminderType.flossInterdental =>
                              'Dùng chỉ nha khoa làm sạch kẽ răng',
                            CareReminderType.hydration =>
                              'Uống nước lọc giảm khô miệng',
                            _ => 'Hạn chế ăn đêm chống trào ngược',
                          });
                        }),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: selectedType == type
                                ? BreathCareColors.primary
                                : BreathCareColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            context.tr(type.label),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: selectedType == type
                                  ? Colors.white
                                  : BreathCareColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleController,
                  decoration: InputDecoration(
                    labelText: context.tr('Tiêu đề nhắc nhở'),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: context.tr('Ghi chú thực hiện'),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  children: [
                    Text(
                      context.tr('Giờ nhắc:'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    IconButton(
                      onPressed: () => setDialogState(() {
                        selectedHour = (selectedHour + 23) % 24;
                      }),
                      icon: const Icon(Icons.remove_circle_outline, size: 18),
                    ),
                    Text(
                      '${selectedHour.toString().padLeft(2, '0')}:${selectedMinute.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: BreathCareColors.primaryDark,
                      ),
                    ),
                    IconButton(
                      onPressed: () => setDialogState(() {
                        selectedHour = (selectedHour + 1) % 24;
                      }),
                      icon: const Icon(Icons.add_circle_outline, size: 18),
                    ),
                  ],
                ),
                if (selectedType == CareReminderType.brushTeeth ||
                    selectedType == CareReminderType.tongueScrape) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Text(
                        context.tr('Thời lượng mục tiêu:'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      for (final sec in const <int>[120, 150, 180]) ...[
                        InkWell(
                          onTap: () => setDialogState(() => durationSec = sec),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: durationSec == sec
                                  ? BreathCareColors.primary
                                  : BreathCareColors.surfaceVariant,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              context.tr(
                                sec == 120
                                    ? '2p'
                                    : (sec == 150 ? '2p30' : '3p'),
                              ),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: durationSec == sec
                                    ? Colors.white
                                    : BreathCareColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                context.tr('Hủy'),
                style: TextStyle(color: BreathCareColors.textSecondary),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                context.tr('Lưu lịch nhắc'),
                style: TextStyle(
                  color: BreathCareColors.primaryDark,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (created == true && titleController.text.trim().isNotEmpty) {
      if (BreathCareDatabase.instance.isOpen) {
        await CareScheduleRepository.instance.addCustomReminder(
          type: selectedType,
          title: titleController.text,
          description: descController.text,
          hour: selectedHour,
          minute: selectedMinute,
          targetDurationSec:
              (selectedType == CareReminderType.brushTeeth ||
                  selectedType == CareReminderType.tongueScrape)
              ? durationSec
              : null,
        );
        await _syncFromDatabase();
      }
    }
    titleController.dispose();
    descController.dispose();
  }

  // Thao tác này đặt lại cả hồ sơ và lịch chăm sóc của tài khoản.
  void _showDeleteConfirmDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(
          context.tr('Xóa lịch sử và dữ liệu chăm sóc'),
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: Text(
          context.tr(
            'Các kết quả đánh giá, lịch nhắc và nhật ký chăm sóc sẽ bị xóa khỏi thiết bị. Các tùy chọn chăm sóc sẽ trở về mặc định.',
          ),
          style: TextStyle(
            fontSize: 13,
            color: BreathCareColors.textSecondary,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              context.tr('Hủy bỏ'),
              style: TextStyle(color: BreathCareColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await AssessmentHistoryRepository.instance.clearAllHistoryAsync(
                wipeAllPersonalData: true,
              );
              await _syncFromDatabase();
              if (mounted) setState(() {});
            },
            child: Text(
              context.tr('Xác nhận xóa'),
              style: TextStyle(
                color: BreathCareColors.alertText,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Lưu bản sao JSON trong thư mục nội bộ của ứng dụng.
  Future<void> _handleExportData() async {
    final database = BreathCareDatabase.instance;
    String? filename;
    if (database.isOpen && !database.isInMemory) {
      try {
        filename = path.basename(await database.exportClinicalBundleToFile());
      } catch (error) {
        debugPrint('BreathCare could not export assessment data: $error');
      }
    }

    if (!mounted) return;
    final savedFile = filename;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(
          context.tr(
            savedFile == null ? 'Chưa lưu được bản sao' : 'Đã lưu bản sao',
          ),
        ),
        content: Text(
          context.tr(
            savedFile == null
                ? 'Hãy thử lại sau.'
                : 'Kết quả đánh giá, lịch nhắc và nhật ký chăm sóc đã được lưu trên thiết bị trong tệp $savedFile.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(context.tr('Đóng')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalAssessments = _historyList.length;
    final latestAssessment = _historyList.firstOrNull;
    final profile = _profile;
    final brushTargetSec = profile?.targetBrushDurationSec ?? 120;
    final isDailyCare = widget.section == BreathCareProfileSection.dailyCare;
    final account = widget.account;

    return Container(
      color: BreathCareColors.background,
      child: Column(
        children: [
          if (_isLoading) const LinearProgressIndicator(),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: BreathCareColors.maxContentWidth,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isDailyCare) ...[
                        // 2. Tóm tắt chỉ số lâm sàng & tuân thủ
                        _ProfileCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                context.tr('Theo dõi việc chăm sóc'),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color: BreathCareColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: _MetricTile(
                                      value: '$totalAssessments',
                                      label: 'Lần đánh giá',
                                      valueColor: BreathCareColors.primaryDark,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _MetricTile(
                                      value: latestAssessment != null
                                          ? 'Mức ${latestAssessment.severityLevel}'
                                          : 'Chưa có',
                                      label: 'Mức độ gần nhất',
                                      valueColor: BreathCareColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _MetricTile(
                                      value:
                                          '${_adherence.currentStreakDays} ngày',
                                      label: 'Chuỗi chăm sóc',
                                      valueColor: BreathCareColors.primaryDark,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              InkWell(
                                onTap: widget.onViewHistory,
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 9,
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
                                    context.tr(
                                      'Xem chi tiết tiến triển tại trang Lịch sử',
                                    ),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: BreathCareColors.primaryDark,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // 3. Mục tiêu tăng thời gian chải răng & Bộ đếm giờ
                        _ProfileCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.timer_outlined,
                                    size: 18,
                                    color: BreathCareColors.primaryDark,
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      context.tr('Thời gian chải răng'),
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        color: BreathCareColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                context.tr(
                                  'Chọn thời gian chải răng rồi dùng bộ đếm giờ để theo dõi.',
                                ),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: BreathCareColors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  for (final sec in const <int>[
                                    120,
                                    150,
                                    180,
                                  ]) ...[
                                    if (sec != 120) const SizedBox(width: 8),
                                    Expanded(
                                      child: InkWell(
                                        onTap: () =>
                                            _updateBrushDurationTarget(sec),
                                        borderRadius: BorderRadius.circular(10),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 9,
                                          ),
                                          decoration: BoxDecoration(
                                            color: brushTargetSec == sec
                                                ? BreathCareColors.primary
                                                : BreathCareColors
                                                      .surfaceVariant,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            border: Border.all(
                                              color: brushTargetSec == sec
                                                  ? BreathCareColors.primary
                                                  : BreathCareColors.border,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            context.tr(
                                              sec == 120
                                                  ? '2 phút'
                                                  : (sec == 150
                                                        ? '2p 30s'
                                                        : '3 phút'),
                                            ),
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: brushTargetSec == sec
                                                  ? Colors.white
                                                  : BreathCareColors
                                                        .textPrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 10),
                              Material(
                                color: BreathCareColors.primary,
                                borderRadius: BorderRadius.circular(10),
                                child: InkWell(
                                  onTap: _openBrushingTimer,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 11,
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.play_circle_outline,
                                          size: 18,
                                          color: Colors.white,
                                        ),
                                        SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            context.tr(
                                              'Bắt đầu bộ đếm giờ chải răng & lưỡi',
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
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
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (isDailyCare ||
                          widget.section ==
                              BreathCareProfileSection.reminders) ...[
                        // 4. Lịch nhắc nhở cá nhân hóa (lưu bền vững SQLite)
                        _ProfileCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.notifications_active_outlined,
                                    size: 18,
                                    color: BreathCareColors.primaryDark,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      context.tr('Lịch nhắc chăm sóc'),
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        color: BreathCareColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: _showAddReminderDialog,
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: BreathCareColors.primaryTint,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color:
                                              BreathCareColors.primaryContainer,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.add,
                                            size: 14,
                                            color: BreathCareColors.primaryDark,
                                          ),
                                          SizedBox(width: 3),
                                          Text(
                                            context.tr('Thêm'),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.bold,
                                              color:
                                                  BreathCareColors.primaryDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                context.tr(
                                  'Hôm nay đã hoàn thành ${_adherence.todayCompletedCount}/${_adherence.todayTotalDailyReminders} nhắc nhở hằng ngày · Tỷ lệ 7 ngày: ${_adherence.weeklyAdherencePercent.round()}%',
                                ),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: BreathCareColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (_reminders.isEmpty)
                                Text(
                                  context.tr(
                                    'Chưa có lịch nhắc. Bấm Thêm để đặt giờ nhắc hoặc hoàn thành một lần đánh giá để nhận gợi ý.',
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: BreathCareColors.textMuted,
                                  ),
                                )
                              else
                                for (var i = 0; i < _reminders.length; i++) ...[
                                  if (i > 0)
                                    const Divider(
                                      height: 14,
                                      color: BreathCareColors.border,
                                    ),
                                  _ReminderTile(
                                    reminder: _reminders[i],
                                    isDoneToday: _adherence.isReminderDoneToday(
                                      _reminders[i].id,
                                    ),
                                    onToggle: (v) =>
                                        _toggleReminder(_reminders[i], v),
                                    onMarkDone: () =>
                                        _markReminderDoneToday(_reminders[i]),
                                    onDelete: _reminders[i].isAutoGenerated
                                        ? null
                                        : () async {
                                            if (BreathCareDatabase
                                                .instance
                                                .isOpen) {
                                              await CareScheduleRepository
                                                  .instance
                                                  .deleteReminder(
                                                    _reminders[i].id,
                                                  );
                                              await _syncFromDatabase();
                                            }
                                          },
                                  ),
                                ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (widget.section ==
                          BreathCareProfileSection.application) ...[
                        if (widget.applicationPreferences
                            case final preferences?)
                          _ProfileCard(
                            child: Material(
                              type: MaterialType.transparency,
                              child: preferences,
                            ),
                          ),
                        if (account != null) ...[
                          const SizedBox(height: 14),
                          // Bảo mật dữ liệu và quyền riêng tư
                          _ProfileCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.shield,
                                      size: 18,
                                      color: BreathCareColors.primaryDark,
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        context.tr('Dữ liệu và quyền riêng tư'),
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.bold,
                                          color: BreathCareColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  context.tr(
                                    'Ảnh lưỡi và câu trả lời được xử lý trên thiết bị. Bạn có thể lưu bản sao kết quả hoặc xóa lịch sử và dữ liệu chăm sóc tại đây.',
                                  ),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: BreathCareColors.textSecondary,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton.icon(
                                  onPressed: _handleExportData,
                                  icon: const Icon(
                                    Icons.file_download_outlined,
                                  ),
                                  label: Text(context.tr('Lưu bản sao')),
                                ),
                                const SizedBox(height: 6),
                                OutlinedButton.icon(
                                  onPressed: _showDeleteConfirmDialog,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: BreathCareColors.alertText,
                                  ),
                                  icon: const Icon(Icons.delete_outline),
                                  label: Text(context.tr('Xóa toàn bộ')),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ],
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

class _ReminderTile extends StatelessWidget {
  final CareReminder reminder;
  final bool isDoneToday;
  final ValueChanged<bool> onToggle;
  final VoidCallback onMarkDone;
  final VoidCallback? onDelete;

  const _ReminderTile({
    required this.reminder,
    required this.isDoneToday,
    required this.onToggle,
    required this.onMarkDone,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final durationLabel = reminder.formattedTargetDuration;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      reminder.hasSystemTitle
                          ? context.tr(reminder.title)
                          : reminder.title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: reminder.isEnabled
                            ? BreathCareColors.textPrimary
                            : BreathCareColors.textMuted,
                      ),
                    ),
                  ),
                  if (reminder.isAutoGenerated) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: BreathCareColors.primaryTint,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        context.tr('Gợi ý'),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: BreathCareColors.primaryDark,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                context.tr(
                  durationLabel != null
                      ? '${reminder.scheduleSummary} · Mục tiêu: $durationLabel'
                      : reminder.scheduleSummary,
                ),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: BreathCareColors.primaryDark,
                ),
              ),
              if (reminder.description.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  reminder.hasSystemTitle
                      ? context.tr(assessmentDisplayText(reminder.description))
                      : reminder.description,
                  style: const TextStyle(
                    fontSize: 11,
                    color: BreathCareColors.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
              if (reminder.isEnabled && reminder.intervalDays == 1) ...[
                const SizedBox(height: 6),
                InkWell(
                  onTap: isDoneToday ? null : onMarkDone,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isDoneToday
                          ? BreathCareColors.primaryTint
                          : BreathCareColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isDoneToday
                            ? BreathCareColors.primary
                            : BreathCareColors.borderStrong,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isDoneToday
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          size: 13,
                          color: isDoneToday
                              ? BreathCareColors.primaryDark
                              : BreathCareColors.textSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          context.tr(
                            isDoneToday
                                ? 'Đã hoàn thành hôm nay'
                                : 'Đánh dấu hoàn thành',
                          ),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isDoneToday
                                ? BreathCareColors.primaryDark
                                : BreathCareColors.textSecondary,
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
        Column(
          children: [
            Switch(
              value: reminder.isEnabled,
              onChanged: onToggle,
              activeThumbColor: Colors.white,
              activeTrackColor: BreathCareColors.primary,
            ),
            if (onDelete != null)
              InkWell(
                onTap: onDelete,
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.delete_outline,
                    size: 16,
                    color: BreathCareColors.textMuted,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  final Widget child;
  const _ProfileCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: BreathCareColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: BreathCareColors.border),
      ),
      child: child,
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String value;
  final String label;
  final Color valueColor;

  const _MetricTile({
    required this.value,
    required this.label,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: BreathCareColors.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: BreathCareColors.border),
      ),
      child: Column(
        children: [
          Text(
            context.tr(value),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(label),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              color: BreathCareColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
