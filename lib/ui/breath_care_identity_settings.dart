import 'package:material_ui/material_ui.dart';

import '../l10n/language.dart';
import '../data/database/care_schedule_repository.dart';
import '../data/local_account_repository.dart';
import '../model/assessment_person.dart';
import 'breath_care_account_screen.dart';

/// Cập nhật hồ sơ liên hệ mà không đổi thông tin đăng nhập.
class BreathCarePersonalSettings extends StatefulWidget {
  const BreathCarePersonalSettings({
    super.key,
    required this.account,
    required this.onSaved,
  });

  final LocalAccount account;
  final VoidCallback onSaved;

  @override
  State<BreathCarePersonalSettings> createState() =>
      _BreathCarePersonalSettingsState();
}

class _BreathCarePersonalSettingsState
    extends State<BreathCarePersonalSettings> {
  final _form = GlobalKey<FormState>();
  final _repository = CareScheduleRepository.instance;
  late final TextEditingController _name;
  late final TextEditingController _birthday;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _address;
  DateTime? _birthDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final profile = _repository.cachedProfile;
    final name = profile?.displayName;
    final email = profile?.contactEmail;
    _name = TextEditingController(
      text: name == null || name == 'Thành viên BreathCare'
          ? widget.account.name
          : name,
    );
    _phone = TextEditingController(text: profile?.phone);
    _email = TextEditingController(
      text: email == null || email.isEmpty ? widget.account.email : email,
    );
    _address = TextEditingController(text: profile?.address);
    _birthDate = DateTime.tryParse(profile?.birthDate ?? '');
    final date = _birthDate;
    _birthday = TextEditingController(
      text: date == null ? '' : _displayDate(date),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _birthday.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    super.dispose();
  }

  String _displayDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  Future<void> _selectBirthday() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selected = await showDatePicker(
      context: context,
      initialDate:
          _birthDate ?? DateTime(today.year - 18, today.month, today.day),
      firstDate: DateTime(1900),
      lastDate: today,
      initialDatePickerMode: DatePickerMode.year,
      helpText: context.tr('Chọn ngày sinh'),
      confirmText: 'Chọn',
      cancelText: 'Hủy',
    );
    if (selected == null || !mounted) return;
    setState(() {
      _birthDate = selected;
      _birthday.text = _displayDate(selected);
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      final profile = await _repository.getProfile();
      final birthday = _birthDate;
      await _repository.updateProfile(
        profile.copyWith(
          displayName: _name.text.trim(),
          birthDate: birthday == null
              ? ''
              : '${birthday.year}-${birthday.month.toString().padLeft(2, '0')}-${birthday.day.toString().padLeft(2, '0')}',
          phone: _phone.text.trim(),
          contactEmail: _email.text.trim(),
          address: _address.text.trim(),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Đã lưu thông tin cá nhân.'))),
        );
        widget.onSaved();
      }
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('Chưa lưu được thông tin cá nhân.')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: AccountContent(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _name,
              enabled: !_saving,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: context.tr('Họ và tên')),
              maxLength: 80,
              validator: (value) => value == null || value.trim().isEmpty
                  ? context.tr('Nhập họ và tên.')
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _birthday,
              enabled: !_saving,
              readOnly: true,
              onTap: _selectBirthday,
              decoration: InputDecoration(
                labelText: context.tr('Ngày tháng năm sinh'),
                suffixIcon: Icon(Icons.calendar_today_outlined),
              ),
            ),
            const SizedBox(height: 12),
            for (final (controller, label, input, limit) in [
              (_phone, 'Số điện thoại', TextInputType.phone, 24),
              (_email, 'Email liên hệ', TextInputType.emailAddress, 254),
              (_address, 'Địa chỉ', TextInputType.streetAddress, 200),
            ]) ...[
              TextFormField(
                controller: controller,
                enabled: !_saving,
                keyboardType: input,
                maxLength: limit,
                decoration: InputDecoration(
                  labelText: context.tr(label),
                  counterText: '',
                ),
                validator: controller == _email
                    ? (value) {
                        final email = value?.trim() ?? '';
                        return email.isEmpty ||
                                RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                    .hasMatch(email)
                            ? null
                            : context.tr('Nhập địa chỉ email hợp lệ.');
                      }
                    : null,
              ),
              const SizedBox(height: 12),
            ],
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(context.tr('Lưu thông tin')),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Quản lý danh sách thân nhân để chọn nhanh khi chụp hộ.
class BreathCareFamilySettings extends StatefulWidget {
  const BreathCareFamilySettings({super.key});

  @override
  State<BreathCareFamilySettings> createState() =>
      _BreathCareFamilySettingsState();
}

class _BreathCareFamilySettingsState extends State<BreathCareFamilySettings> {
  final _repository = CareScheduleRepository.instance;
  late List<FamilyMember> _members =
      _repository.cachedProfile?.familyMembers ?? const [];
  bool _saving = false;

  Future<void> _edit([FamilyMember? member]) async {
    final edited = await showDialog<FamilyMember>(
      context: context,
      builder: (_) => _FamilyMemberEditor(member: member),
    );
    if (edited == null || !mounted) return;
    await _save(
      (current) => [
        for (final item in current) item.id == edited.id ? edited : item,
        if (!current.any((item) => item.id == edited.id)) edited,
      ],
    );
  }

  Future<void> _remove(FamilyMember member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(context.tr('Xóa thân nhân?')),
        content: Text(
          context.tr('Xóa ${member.name} khỏi danh sách thân nhân.'),
        ),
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
    await _save(
      (current) => current.where((item) => item.id != member.id).toList(),
    );
  }

  Future<void> _save(
    List<FamilyMember> Function(List<FamilyMember>) edit,
  ) async {
    setState(() => _saving = true);
    try {
      final profile = await _repository.getProfile();
      final updated = await _repository.updateProfile(
        profile.copyWith(familyMembers: edit(profile.familyMembers)),
      );
      if (mounted) setState(() => _members = updated.familyMembers);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('Chưa lưu được danh sách thân nhân.')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AccountContent(
    children: [
      FilledButton.icon(
        onPressed: _saving ? null : () => _edit(),
        icon: const Icon(Icons.person_add_outlined),
        label: Text(context.tr('Thêm thân nhân')),
      ),
      const SizedBox(height: 12),
      if (_members.isEmpty)
        Text(context.tr('Bạn chưa lưu thông tin thân nhân.')),
      for (final member in _members)
        Card(
          child: ListTile(
            title: Text(member.name),
            subtitle: Text(member.relationship),
            onTap: _saving ? null : () => _edit(member),
            trailing: IconButton(
              tooltip: context.tr('Xóa ${member.name}'),
              onPressed: _saving ? null : () => _remove(member),
              icon: const Icon(Icons.delete_outline),
            ),
          ),
        ),
    ],
  );
}

class _FamilyMemberEditor extends StatefulWidget {
  const _FamilyMemberEditor({this.member});

  final FamilyMember? member;

  @override
  State<_FamilyMemberEditor> createState() => _FamilyMemberEditorState();
}

class _FamilyMemberEditorState extends State<_FamilyMemberEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.member?.name);
  late final _relationship = TextEditingController(
    text: widget.member?.relationship,
  );

  @override
  void dispose() {
    _name.dispose();
    _relationship.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(
      context.tr(
        widget.member == null ? 'Thêm thân nhân' : 'Sửa thông tin thân nhân',
      ),
    ),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (controller, label) in [
            (_name, 'Họ và tên'),
            (_relationship, 'Mối quan hệ'),
          ]) ...[
            TextFormField(
              controller: controller,
              decoration: InputDecoration(
                labelText: context.tr(label),
                counterText: '',
              ),
              maxLength: 80,
              validator: (value) => value == null || value.trim().isEmpty
                  ? context.tr('Thông tin bắt buộc.')
                  : null,
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('Hủy')),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(
            context,
            FamilyMember(
              id:
                  widget.member?.id ??
                  DateTime.now().microsecondsSinceEpoch.toString(),
              name: _name.text.trim(),
              relationship: _relationship.text.trim(),
            ),
          );
        },
        child: Text(context.tr('Lưu')),
      ),
    ],
  );
}
