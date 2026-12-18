import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/language.dart';
import '../data/care_notification_service.dart';
import '../data/database/breath_care_database.dart';
import '../data/database/care_schedule_repository.dart';
import '../data/database/care_tracking_models.dart';
import 'breath_care_account_screen.dart';
import 'theme/breath_care_theme.dart';

String _dateLabel(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

/// Quản lý các mốc hẹn một lần theo ngày trên lịch cá nhân.
class BreathCareCareCalendar extends StatefulWidget {
  const BreathCareCareCalendar({
    super.key,
    required this.unreadNotifications,
    required this.onOpenRecurringReminders,
  });

  final int unreadNotifications;
  final VoidCallback onOpenRecurringReminders;

  @override
  State<BreathCareCareCalendar> createState() => _BreathCareCareCalendarState();
}

class _BreathCareCareCalendarState extends State<BreathCareCareCalendar>
    with WidgetsBindingObserver {
  final _repository = CareScheduleRepository.instance;
  late DateTime _selected = DateUtils.dateOnly(DateTime.now());
  late DateTime _month = DateTime(_selected.year, _selected.month);
  List<CareReminder> _appointments = const [];
  CareNotificationState? _notifications;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadAppointments());
    unawaited(_loadNotifications());
  }

  @override
  void didUpdateWidget(covariant BreathCareCareCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.unreadNotifications != widget.unreadNotifications) {
      unawaited(_loadNotifications());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_loadNotifications());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _loadAppointments() async {
    try {
      final saved = BreathCareDatabase.instance.isOpen
          ? await _repository.getReminders()
          : _repository.cachedReminders;
      final appointments =
          saved
              .where((item) => item.isAppointment && item.nextTriggerAt != null)
              .toList()
            ..sort((a, b) => a.nextTriggerAt!.compareTo(b.nextTriggerAt!));
      if (mounted) setState(() => _appointments = appointments);
    } on Exception {
      _showError('Chưa tải được lịch tư vấn và chăm sóc.');
    }
  }

  Future<void> _loadNotifications() async {
    final state = await CareNotificationService.state();
    if (mounted) setState(() => _notifications = state);
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.tr(message))));
  }

  // Dùng chung biểu mẫu cho lịch mới và lịch cần dời giờ.
  Future<void> _edit([CareReminder? appointment]) async {
    final details = await showDialog<({String title, DateTime at})>(
      context: context,
      builder: (_) =>
          _AppointmentEditor(day: _selected, appointment: appointment),
    );
    if (details == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await _repository.saveAppointment(
        title: details.title,
        at: details.at,
        existing: appointment,
      );
      if (!mounted) return;
      setState(() {
        _selected = DateUtils.dateOnly(details.at);
        _month = DateTime(details.at.year, details.at.month);
      });
      await _loadAppointments();
      final state = await CareNotificationService.state();
      if (!state.enabled && mounted) {
        await CareNotificationService.requestPermission();
      }
      await _loadNotifications();
    } on Exception {
      _showError('Chưa lưu được lịch hẹn. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove(CareReminder appointment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(context.tr('Xóa mốc đã đánh dấu?')),
        content: Text(appointment.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Hủy')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Xóa')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await _repository.deleteReminder(appointment.id);
      await _loadAppointments();
    } on Exception {
      _showError('Chưa xóa được lịch hẹn.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _changeMonth(int offset) => setState(() {
    _month = DateTime(_month.year, _month.month + offset);
    _selected = _month;
  });

  @override
  Widget build(BuildContext context) {
    final grouped = <DateTime, List<CareReminder>>{};
    for (final item in _appointments) {
      final date = DateUtils.dateOnly(
        DateTime.fromMillisecondsSinceEpoch(item.nextTriggerAt!),
      );
      grouped.putIfAbsent(date, () => []).add(item);
    }
    final remindersById = <String, Map<String, dynamic>>{
      for (final item
          in (_notifications?.visibleItems.toList() ?? const []).reversed)
        if (item['id'] is String) (item['id'] as String).split(':').first: item,
    };
    Map<String, dynamic>? notificationFor(CareReminder item) {
      final notice = remindersById[item.id];
      final received = notice?['receivedAt'];
      return received is num && received >= item.nextTriggerAt! ? notice : null;
    }

    bool hasUnread(CareReminder item) =>
        notificationFor(item)?['read'] == false;

    final weekdayOffset = _month.weekday - DateTime.monday;
    final dayCount = DateUtils.getDaysInMonth(_month.year, _month.month);
    final active = grouped[_selected] ?? const <CareReminder>[];
    return AccountContent(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: context.tr('Tháng trước'),
              onPressed: () => _changeMonth(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                context.tr('Tháng ${_month.month}/${_month.year}'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: context.tr('Tháng sau'),
              onPressed: () => _changeMonth(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 7,
          mainAxisExtent: 46,
          children: [
            for (final weekday in ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'])
              Center(
                child: Text(
                  context.tr(weekday),
                  style: const TextStyle(fontSize: 9),
                ),
              ),
            for (var blank = 0; blank < weekdayOffset; blank++)
              const SizedBox(),
            for (var day = 1; day <= dayCount; day++)
              Builder(
                builder: (context) {
                  final date = DateTime(_month.year, _month.month, day);
                  final items = grouped[date] ?? const <CareReminder>[];
                  final selected = date == _selected;
                  final unread = items.any(hasUnread);
                  void selectDay() => setState(() => _selected = date);
                  return Semantics(
                    button: true,
                    selected: selected,
                    label: context.tr(
                      '${_dateLabel(date)}${items.isEmpty ? '' : ', ${items.length} mốc'}${unread ? ', có thông báo mới' : ''}',
                    ),
                    excludeSemantics: true,
                    onTap: selectDay,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: selectDay,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: selected
                              ? BreathCareColors.primaryContainer
                              : null,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '$day',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                            if (items.isNotEmpty)
                              Positioned(
                                bottom: 3,
                                child: Icon(
                                  Icons.circle,
                                  size: 6,
                                  color: unread
                                      ? BreathCareColors.accent
                                      : BreathCareColors.primary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
        const Divider(),
        Text(
          context.tr(_dateLabel(_selected)),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (active.isEmpty) Text(context.tr('Ngày này chưa có mốc chăm sóc.')),
        for (final item in active)
          Card(
            child: ListTile(
              title: Text(item.title),
              subtitle: Text(
                [
                  item.formattedTime,
                  if (hasUnread(item))
                    context.tr('Thông báo mới')
                  else if (notificationFor(item) != null)
                    context.tr('Đã gửi thông báo'),
                ].join(' · '),
              ),
              onTap: _saving ? null : () => _edit(item),
              trailing: IconButton(
                tooltip: context.tr('Xóa mốc ${item.title}'),
                onPressed: _saving ? null : () => _remove(item),
                icon: const Icon(Icons.delete_outline),
              ),
            ),
          ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _saving ? null : () => _edit(),
          icon: const Icon(Icons.add),
          label: Text(context.tr('Đánh dấu lịch')),
        ),
        if (_notifications?.enabled == false)
          TextButton(
            onPressed: CareNotificationService.requestPermission,
            child: Text(context.tr('Bật thông báo lịch hẹn')),
          ),
        OutlinedButton(
          onPressed: widget.onOpenRecurringReminders,
          child: Text(context.tr('Lịch nhắc hằng ngày')),
        ),
      ],
    );
  }
}

class _AppointmentEditor extends StatefulWidget {
  const _AppointmentEditor({required this.day, this.appointment});

  final DateTime day;
  final CareReminder? appointment;

  @override
  State<_AppointmentEditor> createState() => _AppointmentEditorState();
}

class _AppointmentEditorState extends State<_AppointmentEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.appointment?.title);
  late DateTime _day = widget.appointment?.nextTriggerAt == null
      ? widget.day
      : DateTime.fromMillisecondsSinceEpoch(widget.appointment!.nextTriggerAt!);
  late TimeOfDay _time = widget.appointment == null
      ? TimeOfDay.fromDateTime(DateTime.now().add(const Duration(hours: 1)))
      : TimeOfDay(
          hour: widget.appointment!.hour,
          minute: widget.appointment!.minute,
        );
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final last = DateTime(today.year + 20, 12, 31);
    final selected = await showDatePicker(
      context: context,
      initialDate: _day.isBefore(today) || _day.isAfter(last) ? today : _day,
      firstDate: today,
      lastDate: last,
      helpText: context.tr('Chọn ngày tư vấn hoặc chăm sóc'),
      confirmText: 'Chọn',
      cancelText: 'Hủy',
    );
    if (selected != null && mounted) setState(() => _day = selected);
  }

  Future<void> _pickTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: _time,
      helpText: context.tr('Chọn giờ nhắc'),
      confirmText: 'Chọn',
      cancelText: 'Hủy',
    );
    if (selected != null && mounted) setState(() => _time = selected);
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final at = DateTime(
      _day.year,
      _day.month,
      _day.day,
      _time.hour,
      _time.minute,
    );
    if (!at.isAfter(DateTime.now())) {
      setState(() => _error = 'Chọn ngày và giờ trong tương lai.');
      return;
    }
    Navigator.pop(context, (title: _title.text.trim(), at: at));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(
      context.tr(widget.appointment == null ? 'Đánh dấu lịch' : 'Sửa lịch hẹn'),
    ),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _title,
            maxLength: 100,
            decoration: InputDecoration(
              labelText: context.tr('Tên lịch hẹn'),
              counterText: '',
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? context.tr('Nhập tên lịch hẹn.')
                : null,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(context.tr(_dateLabel(_day))),
          ),
          OutlinedButton.icon(
            onPressed: _pickTime,
            icon: const Icon(Icons.schedule),
            label: Text(
              '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
            ),
          ),
          if (_error != null)
            Text(
              context.tr(_error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('Hủy')),
      ),
      FilledButton(onPressed: _save, child: Text(context.tr('Lưu lịch'))),
    ],
  );
}
