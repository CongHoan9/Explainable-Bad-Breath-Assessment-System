import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database/du_lieu_cham_soc.dart';
import '../../data/dia_chi_viet_nam.dart';
import '../../l10n/ngon_ngu.dart';
import '../../model/ngay_sinh.dart';
import '../theme/giao_dien_chung.dart';
import 'xac_thuc.dart';

/// Giữ dữ liệu qua các bước đăng ký và dùng lại khi chỉnh sửa hồ sơ.
class PersonalFormData {
  PersonalFormData([UserProfileRecord? profile])
    : birthday = TextEditingController(
        text: BirthDate.display(profile?.birthDate ?? ''),
      ),
      occupation = TextEditingController(text: profile?.occupation),
      gender = const {'male', 'female'}.contains(profile?.gender)
          ? profile?.gender
          : null,
      original = profile?.address ?? '';

  final TextEditingController birthday;
  final TextEditingController occupation;
  final detail = TextEditingController();
  final String original;
  String? gender;
  String? province, district, ward;
  bool legacy = true;
  bool keepOriginal = false;
  bool _initialized = false;

  String get birthDate => BirthDate.fromInput(birthday.text);

  String get address => keepOriginal
      ? original
      : AddressSelection(
          province: province!,
          district: district,
          ward: ward,
          detail: detail.text,
        ).formatted;

  void restore(VietnamAddresses book) {
    if (_initialized) return;
    _initialized = true;
    final selection = book.match(original);
    if (selection == null) {
      keepOriginal = original.isNotEmpty;
      return;
    }
    legacy = selection.district != null;
    province = selection.province;
    district = selection.district;
    ward = selection.ward;
    detail.text = selection.detail;
  }

  void dispose() {
    birthday.dispose();
    occupation.dispose();
    detail.dispose();
  }
}

class PersonalFields extends StatefulWidget {
  const PersonalFields({
    super.key,
    required this.data,
    this.enabled = true,
    this.requireOccupation = true,
  });
  final PersonalFormData data;
  final bool enabled;
  final bool requireOccupation;

  @override
  State<PersonalFields> createState() => _PersonalFieldsState();
}

class _PersonalFieldsState extends State<PersonalFields> {
  PersonalFormData get data => widget.data;
  VietnamAddresses? _book;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final book = await VietnamAddresses.load();
      if (!mounted) return;
      data.restore(book);
      setState(() => _book = book);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _pickBirthday() async {
    FocusScope.of(context).unfocus();
    final today = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      firstDate: DateTime(today.year - 121, today.month, today.day + 1),
      lastDate: DateTime(today.year - 1, today.month + 1, 0).day < today.day
          ? DateTime(today.year - 1, today.month + 1, 0)
          : DateTime(today.year - 1, today.month, today.day),
      initialDate: BirthDate.valid(data.birthDate)
          ? BirthDate.parse(data.birthDate)
          : DateTime(today.year - 18, today.month, today.day),
      initialDatePickerMode: DatePickerMode.year,
      helpText: context.tr('Chọn ngày sinh'),
    );
    if (!mounted || selected == null) return;
    data.birthday.text = BirthDate.display(BirthDate.format(selected));
  }

  static const _label = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: BreathCareColors.textPrimary,
  );

  Widget _choice(String label, bool selected, VoidCallback choose) =>
      ChoiceChip(
        selected: selected,
        selectedColor: BreathCareColors.primaryTint,
        label: Text(context.tr(label)),
        onSelected: widget.enabled ? (_) => choose() : null,
        side: BorderSide(
          color: selected
              ? BreathCareColors.primary
              : BreathCareColors.borderStrong,
        ),
      );

  Widget _gender() => FormField<String>(
    initialValue: data.gender,
    validator: (s) => s == null ? context.tr('Vui lòng chọn giới tính.') : null,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    builder: (field) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('Giới tính'), style: _label),
        const SizedBox(height: 4),
        Wrap(
          spacing: 12,
          children: [
            for (final (id, label) in [('male', 'Nam'), ('female', 'Nữ')])
              _choice(label, field.value == id, () {
                data.gender = id;
                field.didChange(id);
              }),
          ],
        ),
        if (field.errorText case final text?) _error(text),
      ],
    ),
  );

  Widget _error(String text) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      text,
      style: const TextStyle(color: Color(0xFFDC2626), fontSize: 13),
    ),
  );

  Widget _selector(
    String label,
    String? value,
    List<String> choices,
    ValueChanged<String> select, {
    required bool error,
  }) {
    final enabled = widget.enabled && choices.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: const Color(0xFFF3F4F6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: error && value == null && enabled
                ? const Color(0xFFDC2626)
                : Colors.transparent,
          ),
        ),
        child: InkWell(
          key: ValueKey(label),
          borderRadius: BorderRadius.circular(12),
          onTap: !enabled
              ? null
              : () async {
                  FocusScope.of(context).unfocus();
                  final next = await showModalBottomSheet<String>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => _PlaceList(
                      title: label,
                      choices: choices,
                      selected: value,
                    ),
                  );
                  if (mounted && next != null && next != value) select(next);
                },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.place_outlined,
                    size: 21,
                    color: BreathCareColors.textSecondary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr(label),
                          style: TextStyle(
                            fontSize: value == null ? 15 : 12,
                            color: BreathCareColors.textSecondary,
                          ),
                        ),
                        if (value != null) Text(value, style: _label),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.expand_more_rounded,
                    color: enabled
                        ? BreathCareColors.primary
                        : BreathCareColors.borderStrong,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _address() => FormField<bool>(
    validator: (_) {
      final book = _book;
      if (book == null) return context.tr('Chưa tải được danh sách địa chỉ.');
      if (data.keepOriginal) return null;
      if (data.province == null ||
          (data.legacy && data.district == null) ||
          (book.wards(data.province!, data.district).isNotEmpty &&
              data.ward == null)) {
        return context.tr('Vui lòng chọn đầy đủ địa chỉ.');
      }
      return null;
    },
    builder: (field) {
      final book = _book;
      if (book == null) {
        if (!_failed) return const LinearProgressIndicator();
        return Column(
          children: [
            _error(context.tr('Chưa tải được danh sách địa chỉ.')),
            TextButton(
              onPressed: () {
                setState(() => _failed = false);
                _load();
              },
              child: Text(context.tr('Thử lại')),
            ),
          ],
        );
      }
      final province = data.province;
      final district = data.district;
      final wards = province == null || (data.legacy && district == null)
          ? <String>[]
          : book.wards(province, district);
      void change(VoidCallback update) {
        update();
        field.didChange(true);
        if (field.hasError) field.validate();
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.tr('Địa chỉ'), style: _label),
          const SizedBox(height: 4),
          if (data.keepOriginal) ...[
            Text(data.original),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: !widget.enabled
                    ? null
                    : () => change(() => data.keepOriginal = false),
                child: Text(context.tr('Đổi địa chỉ')),
              ),
            ),
          ] else ...[
            Wrap(
              spacing: 8,
              children: [
                for (final (legacy, label) in [
                  (true, 'Có quận/huyện'),
                  (false, 'Hai cấp'),
                ])
                  _choice(label, data.legacy == legacy, () {
                    if (legacy == data.legacy) return;
                    change(() {
                      data.legacy = legacy;
                      data.province = data.district = data.ward = null;
                    });
                  }),
              ],
            ),
            Text(
              context.tr(
                data.legacy
                    ? 'Danh mục trước tháng 7/2025'
                    : 'Danh mục từ tháng 7/2025',
              ),
              style: const TextStyle(
                fontSize: 12,
                color: BreathCareColors.textSecondary,
              ),
            ),
            _selector(
              'Tỉnh / Thành phố',
              province,
              book.provinces(data.legacy),
              (value) => change(() {
                data.province = value;
                data.district = data.ward = null;
              }),
              error: field.hasError,
            ),
            if (data.legacy)
              _selector(
                'Quận / Huyện',
                district,
                book.districts(province ?? ''),
                (value) => change(() {
                  data.district = value;
                  data.ward = null;
                }),
                error: field.hasError,
              ),
            if (district == null || wards.isNotEmpty)
              _selector(
                'Xã / Phường',
                data.ward,
                wards,
                (value) => change(() => data.ward = value),
                error: field.hasError,
              ),
            if (field.errorText case final text?) _error(text),
            const SizedBox(height: 16),
            AuthTextField(
              controller: data.detail,
              label: 'Số nhà, đường, thôn/xóm (tùy chọn)',
              enabled: widget.enabled,
              icon: Icons.home_outlined,
              maxLength: 100,
              keyboardType: TextInputType.streetAddress,
              validator: (_) => null,
            ),
          ],
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AuthTextField(
        controller: data.birthday,
        label: 'Ngày tháng năm sinh',
        icon: Icons.cake_outlined,
        hint: 'DD/MM/YYYY',
        keyboardType: TextInputType.number,
        enabled: widget.enabled,
        inputFormatters: const [_DateFormatter()],
        validator: (_) => BirthDate.valid(data.birthDate)
            ? null
            : context.tr('Nhập ngày sinh hợp lệ (từ 1 đến 120 tuổi).'),
        suffix: IconButton(
          tooltip: context.tr('Chọn ngày sinh'),
          onPressed: widget.enabled ? _pickBirthday : null,
          icon: const Icon(Icons.calendar_today_outlined, size: 20),
        ),
      ),
      const SizedBox(height: 16),
      _gender(),
      const SizedBox(height: 16),
      AuthTextField(
        controller: data.occupation,
        label: 'Công việc',
        enabled: widget.enabled,
        icon: Icons.work_outline_rounded,
        capitalization: TextCapitalization.sentences,
        validator: widget.requireOccupation ? null : (_) => null,
        maxLength: 100,
      ),
      const SizedBox(height: 16),
      _address(),
    ],
  );
}

class _DateFormatter extends TextInputFormatter {
  const _DateFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue value,
  ) {
    final digits = value.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 8) return oldValue;
    final formatted = [
      for (var i = 0; i < digits.length; i++)
        '${i == 2 || i == 4 ? '/' : ''}${digits[i]}',
    ].join();
    final position = value.selection.extentOffset.clamp(0, value.text.length);
    final count = value.text
        .substring(0, position)
        .replaceAll(RegExp(r'\D'), '')
        .length;
    final offset = count + (count > 2 ? 1 : 0) + (count > 4 ? 1 : 0);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}

class _PlaceList extends StatefulWidget {
  const _PlaceList({
    required this.title,
    required this.choices,
    required this.selected,
  });
  final String title;
  final List<String> choices;
  final String? selected;
  @override
  State<_PlaceList> createState() => _PlaceListState();
}

class _PlaceListState extends State<_PlaceList> {
  String _query = '';

  static String _normalize(String name) {
    var text = name.toLowerCase();
    const groups = {
      'a': 'àáạảãâầấậẩẫăằắặẳẵ',
      'e': 'èéẹẻẽêềếệểễ',
      'i': 'ìíịỉĩ',
      'o': 'òóọỏõôồốộổỗơờớợởỡ',
      'u': 'ùúụủũưừứựửữ',
      'y': 'ỳýỵỷỹ',
      'd': 'đ',
    };
    for (final entry in groups.entries) {
      text = text.replaceAll(RegExp('[${entry.value}]'), entry.key);
    }
    return text.replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.choices
        .where((name) => _query.isEmpty || _normalize(name).contains(_query))
        .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: .86,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr(widget.title),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const CloseButton(),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: context.tr('Tìm kiếm'),
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (text) =>
                      setState(() => _query = _normalize(text)),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: filtered.isEmpty
                    ? Center(child: Text(context.tr('Không có kết quả')))
                    : ListView.builder(
                        key: ValueKey(_query),
                        itemCount: filtered.length,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemBuilder: (context, i) => ListTile(
                          selected: filtered[i] == widget.selected,
                          title: Text(filtered[i]),
                          trailing: filtered[i] == widget.selected
                              ? const Icon(Icons.check)
                              : null,
                          onTap: () => Navigator.of(context).pop(filtered[i]),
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
