import 'package:material_ui/material_ui.dart';

import '../l10n/language.dart';
import '../data/care_notification_service.dart';
import '../data/history/assessment_history_models.dart';
import '../data/history/assessment_history_repository.dart';
import 'theme/breath_care_theme.dart';

enum NotificationSection {
  all(),
  results(CareNotificationCategory.results),
  reminders(CareNotificationCategory.reminders),
  notices(CareNotificationCategory.notices),
  support(CareNotificationCategory.support),
  other(CareNotificationCategory.other);

  const NotificationSection([this.category]);
  final CareNotificationCategory? category;
  String get label => category?.label ?? 'Tất cả';
}

/// Gộp kết quả đã lưu và thông báo đã nhận theo thứ tự mới nhất.
class BreathCareNotificationsScreen extends StatefulWidget {
  const BreathCareNotificationsScreen({
    super.key,
    required this.section,
    required this.onSectionChanged,
    required this.notificationState,
    required this.onOpenResult,
    required this.onManageReminders,
    required this.onOpenCalendar,
    required this.onOpenConsultation,
    required this.onShowVisitGuidance,
    required this.onOpenAbout,
  });

  final NotificationSection section;
  final ValueChanged<NotificationSection> onSectionChanged;
  final CareNotificationState notificationState;
  final ValueChanged<AssessmentHistorySummary> onOpenResult;
  final VoidCallback onManageReminders;
  final VoidCallback onOpenCalendar;
  final ValueChanged<AssessmentHistorySummary> onOpenConsultation;
  final VoidCallback onShowVisitGuidance;
  final VoidCallback onOpenAbout;

  @override
  State<BreathCareNotificationsScreen> createState() =>
      _BreathCareNotificationsScreenState();
}

class _BreathCareNotificationsScreenState
    extends State<BreathCareNotificationsScreen>
    with SingleTickerProviderStateMixin {
  late Future<List<AssessmentHistorySummary>> _history =
      AssessmentHistoryRepository.instance.loadSummaries();
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: NotificationSection.values.length,
      initialIndex: widget.section.index,
      vsync: this,
    )..addListener(_reportSection);
  }

  void _reportSection() {
    final section = NotificationSection.values[_tabs.index];
    if (!_tabs.indexIsChanging && section != widget.section) {
      widget.onSectionChanged(section);
    }
  }

  @override
  void didUpdateWidget(BreathCareNotificationsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section &&
        _tabs.index != widget.section.index) {
      _tabs.animateTo(widget.section.index);
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: BreathCareColors.maxContentWidth,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              tabs: [
                for (final section in NotificationSection.values)
                  Tab(
                    child: Text(
                      context.tr(section.label),
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
              ],
            ),
            Expanded(
              child: FutureBuilder(
                future: _history,
                builder: (context, snapshot) => TabBarView(
                  controller: _tabs,
                  children: [
                    for (final section in NotificationSection.values)
                      _buildSection(section, snapshot),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildSection(
    NotificationSection section,
    AsyncSnapshot<List<AssessmentHistorySummary>> snapshot,
  ) {
    final state = widget.notificationState;
    final category = section.category;
    final visible = category == null
        ? state.preferences.showNotifications
        : state.preferences.allows(category);
    final assessments = snapshot.data ?? const <AssessmentHistorySummary>[];
    final showResults =
        (category == null || category == CareNotificationCategory.results) &&
        state.preferences.allows(CareNotificationCategory.results);
    final entries = <_NotificationEntry>[
      if (showResults)
        for (final assessment in assessments)
          _NotificationEntry(
            timestamp: assessment.timestamp,
            icon: Icons.assignment_outlined,
            title: context.tr(assessment.severityTitle),
            description: [
              if (assessment.person case final person?) person.displayLabel,
              assessment.formattedDate,
            ].join('\n'),
            onTap: () => widget.onOpenResult(assessment),
          ),
      for (final item in state.visibleItems)
        if (item
            case {'receivedAt': final num time, 'title': final String title}
            when category == null ||
                category == CareNotificationCategory.ofItem(item))
          _NotificationEntry(
            timestamp: time.toInt(),
            icon: Icons.notifications_outlined,
            title:
                RegExp(r'^rem_(user|calendar)_').hasMatch(item['id'].toString())
                ? title
                : context.tr(title),
            description: [
              if (item['body'] case final String body
                  when body.trim().isNotEmpty)
                item['id'].toString().startsWith('rem_user_')
                    ? body
                    : context.tr(body),
              _formatTime(time.toInt()),
            ].join('\n'),
            unread: item['read'] != true,
            onTap:
                CareNotificationCategory.ofItem(item) ==
                    CareNotificationCategory.reminders
                ? widget.onManageReminders
                : null,
          ),
    ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final needsHistory = showResults || section == NotificationSection.support;
    final loadingHistory =
        needsHistory && snapshot.connectionState == ConnectionState.waiting;

    return CustomScrollView(
      key: PageStorageKey(section),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (section == NotificationSection.reminders) ...[
                      _NotificationTile(
                        icon: Icons.alarm_outlined,
                        title: 'Lịch nhắc chăm sóc',
                        description: 'Thêm hoặc sửa lịch nhắc hằng ngày.',
                        onTap: widget.onManageReminders,
                      ),
                      _NotificationTile(
                        icon: Icons.calendar_month_outlined,
                        title: 'Lịch tư vấn và chăm sóc',
                        onTap: widget.onOpenCalendar,
                      ),
                    ],
                    if (section == NotificationSection.support) ...[
                      if (assessments.isNotEmpty)
                        _NotificationTile(
                          icon: Icons.health_and_safety_outlined,
                          title: 'Tư vấn theo kết quả gần nhất',
                          description: assessments.first.formattedDate,
                          onTap: () =>
                              widget.onOpenConsultation(assessments.first),
                        ),
                      _NotificationTile(
                        icon: Icons.medical_services_outlined,
                        title: 'Hướng dẫn đi khám',
                        onTap: widget.onShowVisitGuidance,
                      ),
                    ],
                    if (section == NotificationSection.other)
                      _NotificationTile(
                        icon: Icons.info_outline,
                        title: 'Về chúng tôi',
                        onTap: widget.onOpenAbout,
                      ),
                    if (loadingHistory)
                      const LinearProgressIndicator()
                    else if (needsHistory && snapshot.hasError)
                      TextButton(
                        onPressed: () => setState(() {
                          _history = AssessmentHistoryRepository.instance
                              .loadSummaries();
                        }),
                        child: Text(context.tr('Tải lại kết quả')),
                      ),
                    if (!visible ||
                        (entries.isEmpty &&
                            !loadingHistory &&
                            !(needsHistory && snapshot.hasError)))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          context.tr(
                            !visible
                                ? 'Thông báo đang tắt.'
                                : section == NotificationSection.results
                                ? 'Chưa có kết quả chẩn đoán.'
                                : 'Chưa có thông báo.',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SliverList.builder(
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  return _NotificationTile(
                    icon: entry.icon,
                    localized: true,
                    title: entry.title,
                    description: entry.description,
                    unread: entry.unread,
                    onTap: entry.onTap,
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _formatTime(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$hour:$minute · ${date.day}/${date.month}/${date.year}';
  }
}

class _NotificationEntry {
  const _NotificationEntry({
    required this.timestamp,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.unread = false,
  });

  final int timestamp;
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback? onTap;
  final bool unread;
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    this.localized = false,
    required this.icon,
    required this.title,
    required this.onTap,
    this.description,
    this.unread = false,
  });

  final IconData icon;
  final String title;
  final String? description;
  final VoidCallback? onTap;
  final bool unread;
  final bool localized;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    color: unread ? BreathCareColors.primaryTint : BreathCareColors.surface,
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      leading: Icon(icon, color: BreathCareColors.primary),
      title: Text(
        localized ? title : context.tr(title),
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      subtitle: description == null
          ? null
          : Text(
              localized ? description! : context.tr(description!),
              style: const TextStyle(fontSize: 11),
            ),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}
