import 'package:material_ui/material_ui.dart';

import '../l10n/language.dart';
import '../data/database/breath_care_database.dart';
import '../data/database/care_schedule_repository.dart';
import '../data/history/assessment_history_models.dart';
import '../data/history/assessment_history_repository.dart';
import 'theme/breath_care_theme.dart';

class BreathCareAccountScreen extends StatefulWidget {
  const BreathCareAccountScreen({
    super.key,
    required this.name,
    required this.contact,
    required this.onEditProfile,
    required this.onOpenFamily,
    required this.onOpenCalendar,
    required this.onOpenResult,
  });

  final String name;
  final String contact;
  final VoidCallback onEditProfile;
  final VoidCallback onOpenFamily;
  final VoidCallback onOpenCalendar;
  final ValueChanged<AssessmentHistorySummary> onOpenResult;

  @override
  State<BreathCareAccountScreen> createState() =>
      _BreathCareAccountScreenState();
}

class _BreathCareAccountScreenState extends State<BreathCareAccountScreen> {
  late Future<List<AssessmentHistorySummary>> _history = _loadHistory();

  // Thống kê ở trang Cá nhân chỉ tính lượt của chủ tài khoản.
  Future<List<AssessmentHistorySummary>> _loadHistory() async {
    final entries = BreathCareDatabase.instance.isOpen
        ? await AssessmentHistoryRepository.instance.loadSummaries()
        : AssessmentHistoryRepository.getAll();
    return entries.where((entry) => entry.person?.isSelf == true).toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  @override
  Widget build(BuildContext context) {
    final profile = CareScheduleRepository.instance.cachedProfile;
    final contact = profile?.contactEmail;
    final theme = Theme.of(context).textTheme;
    return AccountContent(
      children: [
        Card(
          color: BreathCareColors.primaryTint,
          child: ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(widget.name, style: theme.titleMedium),
            subtitle: Text(
              contact == null || contact.isEmpty ? widget.contact : contact,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: OutlinedButton.icon(
            onPressed: widget.onEditProfile,
            icon: const Icon(Icons.edit_outlined),
            label: Text(context.tr('Chỉnh sửa thông tin cá nhân')),
          ),
        ),
        FutureBuilder(
          future: _history,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return TextButton(
                onPressed: () => setState(() => _history = _loadHistory()),
                child: Text(context.tr('Tải lại kết quả đánh giá')),
              );
            }
            final history = snapshot.data;
            if (history == null) return const LinearProgressIndicator();
            final latest = history.firstOrNull;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.tr('Đánh giá tổng quát'),
                  style: theme.titleMedium,
                ),
                Card(
                  child: ListTile(
                    title: Text(context.tr('Lần chẩn đoán gần đây nhất')),
                    subtitle: Text(
                      context.tr(
                        latest == null
                            ? 'Bạn chưa có kết quả đánh giá.'
                            : '${latest.severityTitle}\n${latest.formattedDate}',
                      ),
                    ),
                    trailing: latest == null
                        ? null
                        : const Icon(Icons.chevron_right),
                    onTap: latest == null
                        ? null
                        : () => widget.onOpenResult(latest),
                  ),
                ),
                const SizedBox(height: 12),
                Text(context.tr('Thống kê'), style: theme.titleMedium),
                Text(context.tr('Tổng số lần đánh giá: ${history.length}')),
                if (history.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    children: [
                      for (var level = 0; level < 4; level++)
                        Chip(
                          label: Text(
                            context.tr(
                              'Mức $level: ${history.where((entry) => entry.severityLevel == level).length}',
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.people_outline),
            title: Text(context.tr('Thông tin thân nhân')),
            trailing: const Icon(Icons.chevron_right),
            onTap: widget.onOpenFamily,
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.calendar_month_outlined),
            title: Text(context.tr('Lịch tư vấn và chăm sóc')),
            trailing: const Icon(Icons.chevron_right),
            onTap: widget.onOpenCalendar,
          ),
        ),
      ],
    );
  }
}

class AccountContent extends StatelessWidget {
  const AccountContent({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: BreathCareColors.maxContentWidth,
      ),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: children,
      ),
    ),
  );
}
