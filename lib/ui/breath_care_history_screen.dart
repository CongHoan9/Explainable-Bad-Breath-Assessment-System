import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../l10n/language.dart';
import '../data/database/breath_care_database.dart';
import '../data/history/assessment_history_models.dart';
import '../data/history/assessment_history_repository.dart';
import 'theme/breath_care_theme.dart';

/// Lọc lịch sử theo người, thời gian và mức đánh giá.
class BreathCareHistoryScreen extends StatefulWidget {
  final Future<void> Function(AssessmentHistorySummary) onSelectAssessment;
  final VoidCallback onStartNewAssessment;

  const BreathCareHistoryScreen({
    super.key,
    required this.onSelectAssessment,
    required this.onStartNewAssessment,
  });

  @override
  State<BreathCareHistoryScreen> createState() =>
      _BreathCareHistoryScreenState();
}

class _BreathCareHistoryScreenState extends State<BreathCareHistoryScreen> {
  static const _pageSize = 24;
  late List<AssessmentHistorySummary> _historyList;
  int _visibleLimit = _pageSize;
  int _loadRequest = 0;
  int? _severity;
  String _type = 'all';
  String? _personKey;
  DateTimeRange? _dates;
  String? _openingId;
  bool _loadFailed = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _historyList = AssessmentHistoryRepository.getAll();
    unawaited(_syncFromSqlite());
  }

  Future<void> _syncFromSqlite() async {
    if (!BreathCareDatabase.instance.isOpen) return;
    final request = ++_loadRequest;
    setState(() => _loading = true);
    try {
      final history = await AssessmentHistoryRepository.instance
          .loadSummaries();
      if (mounted && request == _loadRequest) {
        setState(() {
          _loadFailed = false;
          _loading = false;
          _historyList = history;
          _resetPersonFilterIfMissing();
        });
      }
    } catch (_) {
      if (mounted && request == _loadRequest) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
    }
  }

  void _resetPersonFilterIfMissing() {
    if (_personKey != null &&
        !_historyList.any((item) => item.person?.filterKey == _personKey)) {
      _personKey = null;
    }
  }

  // Xóa toàn bộ lịch sử của tài khoản, kể cả các lượt đang bị ẩn do lọc.
  void _confirmClearAll() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: BreathCareColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          context.tr('Xác nhận xóa toàn bộ lịch sử'),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: BreathCareColors.alertText,
          ),
        ),
        content: Text(
          context.tr(
            'Các kết quả đánh giá trong lịch sử sẽ bị xóa khỏi thiết bị.',
          ),
          style: TextStyle(
            fontSize: 13,
            color: BreathCareColors.textPrimary,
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
                wipeAllPersonalData: false,
              );
              if (mounted) {
                setState(() {
                  _loadRequest++;
                  _loading = false;
                  _loadFailed = false;
                  _historyList = [];
                  _visibleLimit = _pageSize;
                  _resetPersonFilterIfMissing();
                });
              }
            },
            child: Text(
              context.tr('Xóa sạch'),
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

  Future<void> _openItem(AssessmentHistorySummary item) async {
    if (_openingId != null) return;
    setState(() => _openingId = item.id);
    try {
      await widget.onSelectAssessment(item);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Chưa mở được kết quả đã lưu.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _openingId = null);
    }
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _dates,
      helpText: context.tr('Chọn khoảng ngày đánh giá'),
      saveText: context.tr('Áp dụng'),
    );
    if (selected != null && mounted) setState(() => _dates = selected);
  }

  Widget _filters() {
    final people = <String, String>{};
    for (final item in _historyList.reversed) {
      final person = item.person;
      if (person != null) people[person.filterKey] = person.displayLabel;
    }
    final validPerson = people.containsKey(_personKey) ? _personKey : null;
    return Material(
      color: BreathCareColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: ExpansionTile(
        title: Text(
          context.tr('Bộ lọc'),
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        subtitle:
            _type != 'all' ||
                _personKey != null ||
                _severity != null ||
                _dates != null
            ? Text(
                context.tr('Đang áp dụng bộ lọc'),
                style: TextStyle(fontSize: 11),
              )
            : null,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                if (_loadFailed)
                  TextButton(
                    onPressed: _syncFromSqlite,
                    child: Text(
                      context.tr('Chưa tải được lịch sử. Bấm để thử lại.'),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr('Lọc lịch sử'),
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _severity = null;
                        _type = 'all';
                        _personKey = null;
                        _dates = null;
                      }),
                      child: Text(context.tr('Xóa bộ lọc')),
                    ),
                  ],
                ),
                DropdownButtonFormField<String>(
                  key: ValueKey('type-$_type'),
                  initialValue: _type,
                  decoration: InputDecoration(
                    labelText: context.tr('Người được đánh giá'),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'all',
                      child: Text(context.tr('Tất cả')),
                    ),
                    DropdownMenuItem(
                      value: 'self',
                      child: Text(context.tr('Tôi')),
                    ),
                    DropdownMenuItem(
                      value: 'other',
                      child: Text(context.tr('Người khác')),
                    ),
                    DropdownMenuItem(
                      value: 'legacy',
                      child: Text(context.tr('Chưa xác nhận người')),
                    ),
                  ],
                  onChanged: (value) => setState(() {
                    _type = value!;
                    _personKey = null;
                  }),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: ValueKey('person-$validPerson'),
                  initialValue: validPerson,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: context.tr('Tên đã xác nhận'),
                  ),
                  items: [
                    DropdownMenuItem<String>(
                      value: null,
                      child: Text(context.tr('Tất cả tên')),
                    ),
                    for (final person in people.entries)
                      DropdownMenuItem(
                        value: person.key,
                        child: Text(
                          person.value,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => _personKey = value),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  key: ValueKey('severity-$_severity'),
                  initialValue: _severity,
                  decoration: InputDecoration(
                    labelText: context.tr('Mức độ hôi miệng'),
                  ),
                  items: [
                    DropdownMenuItem<int>(
                      value: null,
                      child: Text(context.tr('Tất cả mức độ')),
                    ),
                    DropdownMenuItem(
                      value: 0,
                      child: Text(context.tr('Bình thường')),
                    ),
                    DropdownMenuItem(value: 1, child: Text(context.tr('Nhẹ'))),
                    DropdownMenuItem(
                      value: 2,
                      child: Text(context.tr('Trung bình')),
                    ),
                    DropdownMenuItem(value: 3, child: Text(context.tr('Nặng'))),
                  ],
                  onChanged: (value) => setState(() => _severity = value),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickDates,
                        icon: const Icon(Icons.date_range),
                        label: Text(
                          context.tr(
                            _dates == null
                                ? 'Ngày đánh giá'
                                : '${_dates!.start.day}/${_dates!.start.month}/${_dates!.start.year} – '
                                      '${_dates!.end.day}/${_dates!.end.month}/${_dates!.end.year}',
                          ),
                        ),
                      ),
                    ),
                    if (_dates != null)
                      IconButton(
                        tooltip: context.tr('Bỏ lọc ngày'),
                        onPressed: () => setState(() => _dates = null),
                        icon: const Icon(Icons.close),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_historyList.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_historyList.isEmpty && _loadFailed) {
      return Center(
        child: TextButton(
          onPressed: _syncFromSqlite,
          child: Text(context.tr('Chưa tải được lịch sử. Bấm để thử lại.')),
        ),
      );
    }
    if (_historyList.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom,
          ),
          child: _EmptyHistoryView(
            onStartAssessment: widget.onStartNewAssessment,
          ),
        ),
      );
    }
    final filter = AssessmentHistoryFilter(
      severity: _severity,
      type: _type,
      personKey: _personKey,
      fromDay: _dates?.start,
      toDay: _dates?.end,
    );
    final visible = _historyList.where(filter.matches).toList();
    final shownCount = visible.length.clamp(0, _visibleLimit);
    final hasMore = shownCount < visible.length;
    final identities = visible.map((item) => item.person?.key).toSet();
    // Chỉ so sánh khi mọi lượt đang hiển thị thuộc cùng một người đã xác nhận.
    final canCompare = identities.length == 1 && !identities.contains(null);
    return Container(
      color: BreathCareColors.background,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: BreathCareColors.maxContentWidth,
          ),
          child: ListView.separated(
            padding: EdgeInsets.fromLTRB(
              14,
              10,
              14,
              10 + MediaQuery.paddingOf(context).bottom,
            ),
            itemCount: shownCount + 3 + (hasMore ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              if (index == 0) return _filters();
              if (index == 1) {
                return Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr(
                          'Lịch sử các lần đánh giá (${visible.length})',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (_historyList.isNotEmpty)
                      IconButton(
                        tooltip: context.tr('Xóa toàn bộ lịch sử'),
                        onPressed: _confirmClearAll,
                        icon: const Icon(Icons.delete_sweep_outlined),
                      ),
                  ],
                );
              }
              if (index == 2) {
                if (_historyList.isEmpty) {
                  return _EmptyHistoryView(
                    onStartAssessment: widget.onStartNewAssessment,
                  );
                }
                if (visible.isEmpty) {
                  return Padding(
                    padding: EdgeInsets.all(18),
                    child: Text(
                      context.tr('Không có đánh giá phù hợp bộ lọc.'),
                    ),
                  );
                }
                if (canCompare) {
                  return _ProgressTrendCard(
                    cycle: QuestionnaireCycle.forPerson(
                      visible.first.person!,
                      _historyList,
                    ),
                    trend: AssessmentHistoryRepository.instance
                        .calculateProgressTrend(items: visible),
                  );
                }
                return Text(
                  context.tr(
                    'Chọn một người đã xác nhận để so sánh độ phủ rêu qua các lần.',
                  ),
                );
              }
              if (hasMore && index == shownCount + 3) {
                return TextButton(
                  onPressed: () => setState(() => _visibleLimit += _pageSize),
                  child: Text(
                    context.tr('Xem thêm (${visible.length - shownCount})'),
                  ),
                );
              }
              final item = visible[index - 3];
              return AbsorbPointer(
                absorbing: _openingId != null,
                child: Column(
                  children: [
                    if (_openingId == item.id) const LinearProgressIndicator(),
                    _HistoryItemCard(
                      key: ValueKey('history-${item.id}'),
                      item: item,
                      onTap: () => _openItem(item),
                      onDelete: () async {
                        await AssessmentHistoryRepository.instance
                            .deleteAssessmentAsync(item.id);
                        if (!mounted) return;
                        setState(() {
                          _historyList.removeWhere(
                            (entry) => entry.id == item.id,
                          );
                          _resetPersonFilterIfMissing();
                        });
                        if (_loading) await _syncFromSqlite();
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ProgressTrendCard extends StatelessWidget {
  final AssessmentProgressTrend trend;
  final QuestionnaireCycle cycle;
  const _ProgressTrendCard({required this.trend, required this.cycle});

  @override
  Widget build(BuildContext context) {
    final date = cycle.nextFullDate;
    final cycleLabel = date == null || cycle.daysLeft == 0
        ? 'Đã đến kỳ đánh giá đầy đủ'
        : 'Đánh giá đầy đủ tiếp theo vào ${date.day}/${date.month}/${date.year}';
    final difference =
        (trend.currentCoveragePercentage - trend.baselineCoveragePercentage)
            .round();
    return Material(
      color: BreathCareColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: ExpansionTile(
        title: Text(
          context.tr('Tiến triển độ phủ rêu'),
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          context.tr(
            '${trend.currentCoveragePercentage.toStringAsFixed(1)}% gần nhất · ${trend.totalAssessments} lần đánh giá\n$cycleLabel',
          ),
          style: const TextStyle(fontSize: 12),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Text(
              context.tr(
                trend.totalAssessments < 2
                    ? 'Cần thêm một lần đánh giá để so sánh.'
                    : 'Lần đầu ${trend.baselineCoveragePercentage.toStringAsFixed(1)}% → gần nhất ${trend.currentCoveragePercentage.toStringAsFixed(1)}%. Chênh lệch ${difference > 0 ? '+' : ''}$difference điểm phần trăm.',
              ),
              style: const TextStyle(
                fontSize: 12,
                color: BreathCareColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryItemCard extends StatelessWidget {
  final AssessmentHistorySummary item;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _HistoryItemCard({
    super.key,
    required this.item,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final color = BreathCareColors.levelLut[item.severityLevel.clamp(0, 3)];
    return Material(
      color: BreathCareColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BreathCareColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 42,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 10),
              _HistoryPhoto(item: item),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.person?.displayLabel ??
                          context.tr('Chưa xác nhận người được đánh giá'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      context.tr(
                        '${item.formattedDate} · Rêu ${item.averageCoveragePercentage.toStringAsFixed(1)}%',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        color: BreathCareColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (item.person != null)
                      Text(
                        context.tr(
                          item.isFollowUp ? 'Theo dõi' : 'Đánh giá đầy đủ',
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: BreathCareColors.primary,
                        ),
                      ),
                    Text(
                      context.tr(item.severityTitle),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: color),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: context.tr('Tùy chọn đánh giá'),
                onSelected: (_) => onDelete(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(context.tr('Xóa đánh giá')),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: BreathCareColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryPhoto extends StatefulWidget {
  const _HistoryPhoto({required this.item});

  final AssessmentHistorySummary item;

  @override
  State<_HistoryPhoto> createState() => _HistoryPhotoState();
}

class _HistoryPhotoState extends State<_HistoryPhoto> {
  late Future<Uint8List?>? _photo = _loadPhoto();

  Future<Uint8List?>? _loadPhoto() => widget.item.hasAnalysisPhoto
      ? AssessmentHistoryRepository.instance.loadThumbnail(widget.item.id)
      : null;

  @override
  void didUpdateWidget(covariant _HistoryPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.hasAnalysisPhoto != widget.item.hasAnalysisPhoto) {
      _photo = _loadPhoto();
    }
  }

  @override
  Widget build(BuildContext context) {
    final missing = Center(
      child: Icon(
        Icons.image_not_supported_outlined,
        size: 20,
        color: BreathCareColors.textMuted,
        semanticLabel: context.tr('Không có ảnh chụp'),
      ),
    );
    return SizedBox.square(
      dimension: 60,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: ColoredBox(
          color: BreathCareColors.surfaceVariant,
          child: FutureBuilder<Uint8List?>(
            future: _photo,
            builder: (context, snapshot) {
              final bytes = snapshot.data;
              if (bytes != null) {
                return Image.memory(
                  bytes,
                  cacheWidth: (60 * MediaQuery.devicePixelRatioOf(context))
                      .round(),
                  fit: BoxFit.contain,
                  semanticLabel: context.tr('Ảnh lưỡi đã lưu'),
                  errorBuilder: (_, _, _) => missing,
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Icon(Icons.image_outlined, size: 20),
                );
              }
              return missing;
            },
          ),
        ),
      ),
    );
  }
}

class _EmptyHistoryView extends StatelessWidget {
  final VoidCallback onStartAssessment;

  const _EmptyHistoryView({required this.onStartAssessment});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: BreathCareColors.primaryTint,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.history,
              size: 36,
              color: BreathCareColors.primaryDark,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('Chưa có lần đánh giá nào'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: BreathCareColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            context.tr(
              'Sau lần đánh giá đầu tiên, bạn có thể quay lại đây để xem và so sánh kết quả.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: BreathCareColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          Material(
            color: BreathCareColors.primary,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: onStartAssessment,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 11,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add, size: 16, color: Colors.white),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        context.tr('Bắt đầu đánh giá ngay'),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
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
    );
  }
}
