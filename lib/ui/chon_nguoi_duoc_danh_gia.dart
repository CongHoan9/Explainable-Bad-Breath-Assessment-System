import 'package:material_ui/material_ui.dart';

import '../l10n/ngon_ngu.dart';
import '../data/database/du_lieu_cham_soc.dart';
import '../model/nguoi_duoc_danh_gia.dart';
import 'theme/giao_dien_chung.dart';
import 'components/hieu_ung_mo_man_hinh.dart';

class BreathCarePersonScreen extends StatefulWidget {
  const BreathCarePersonScreen({
    super.key,
    required this.initialName,
    this.profile,
    required this.onSave,
    required this.onBack,
  });
  final String initialName;
  final UserProfileRecord? profile;
  final Future<void> Function(AssessmentPerson) onSave;
  final VoidCallback onBack;

  @override
  State<BreathCarePersonScreen> createState() => _BreathCarePersonScreenState();
}

class _BreathCarePersonScreenState extends State<BreathCarePersonScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _age;
  late final TextEditingController _occupation;
  late final TextEditingController _address;
  late final TextEditingController _phone;
  final _relationship = TextEditingController();
  FamilyMember? _selectedRelative;
  String? _gender;
  bool _isSelf = true;
  bool _confirmed = false;
  bool _saving = false;
  String? _error;

  String? get _initialGender {
    final value = widget.profile?.gender;
    return value == 'male' || value == 'female' ? value : null;
  }

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName);
    _age = TextEditingController(text: widget.profile?.currentAge?.toString());
    _occupation = TextEditingController(text: widget.profile?.occupation);
    _address = TextEditingController(text: widget.profile?.address);
    _phone = TextEditingController(text: widget.profile?.phone);
    _gender = _initialGender;
  }

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    _occupation.dispose();
    _address.dispose();
    _phone.dispose();
    _relationship.dispose();
    super.dispose();
  }

  // Đặt lại thông tin và xác nhận khi chuyển giữa chính chủ và chụp hộ.
  void _changePerson(bool isSelf) {
    if (_isSelf == isSelf) return;
    setState(() {
      _isSelf = isSelf;
      _name.text = isSelf ? widget.initialName : '';
      _age.text = isSelf ? widget.profile?.currentAge?.toString() ?? '' : '';
      _occupation.text = isSelf ? widget.profile?.occupation ?? '' : '';
      _address.text = isSelf ? widget.profile?.address ?? '' : '';
      _phone.text = isSelf ? widget.profile?.phone ?? '' : '';
      _gender = isSelf ? _initialGender : null;
      _relationship.clear();
      _selectedRelative = null;
      _confirmed = false;
      _error = null;
    });
  }

  // Giữ mã thân nhân để nhận ra cùng một người ở lần sau.
  void _selectRelative(String? id) {
    final member = widget.profile?.familyMembers
        .where((member) => member.id == id)
        .firstOrNull;
    setState(() {
      _selectedRelative = member;
      _age.clear();
      _occupation.clear();
      _phone.clear();
      _address.clear();
      _gender = null;
      _name.text = member?.name ?? '';
      _relationship.text = member?.relationship ?? '';
      _confirmed = false;
      _error = null;
    });
  }

  // Xác nhận người trong ảnh trước khi chọn bộ câu hỏi.
  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    if (!_confirmed) return;
    final age = int.tryParse(_age.text.trim());
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(
        AssessmentPerson(
          name: _name.text.trim(),
          ageGroup: switch (age) {
            null => '',
            < 18 => 'under18',
            < 35 => '18-34',
            < 55 => '35-54',
            _ => '55+',
          },
          age: age,
          gender: _gender ?? 'unspecified',
          occupation: _occupation.text.trim(),
          address: _address.text.trim(),
          phone: _phone.text.trim(),
          isSelf: _isSelf,
          familyMemberId: _selectedRelative?.id,
          relationship: _isSelf ? '' : _relationship.text.trim(),
          confirmedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Chưa lưu được thông tin. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _invalidateConfirmation(String _) {
    if (_confirmed) setState(() => _confirmed = false);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_saving) widget.onBack();
    },
    child: Column(
      children: [
        Container(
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
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                  child: Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: BreathCareColors.border),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: IconButton(
                          onPressed: _saving ? null : widget.onBack,
                          icon: const Icon(
                            Icons.arrow_back,
                            size: 18,
                            color: BreathCareColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          context.tr('NGƯỜI ĐƯỢC ĐÁNH GIÁ'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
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
        ),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: BreathCareColors.maxContentWidth,
              ),
              child: ScreenEntrance(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: BreathCareColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: BreathCareColors.border),
                    ),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context.tr(
                              'Ảnh và câu trả lời trong lần đánh giá này là của ai?',
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            children: [
                              ChoiceChip(
                                label: Text(context.tr('Cho bản thân')),
                                selected: _isSelf,
                                onSelected: _saving
                                    ? null
                                    : (_) => _changePerson(true),
                              ),
                              ChoiceChip(
                                label: Text(context.tr('Chụp cho người khác')),
                                selected: !_isSelf,
                                onSelected: _saving
                                    ? null
                                    : (_) => _changePerson(false),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          if (!_isSelf &&
                              (widget.profile?.familyMembers.isNotEmpty ??
                                  false)) ...[
                            DropdownButtonFormField<String>(
                              key: const ValueKey('person-family-member'),
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: context.tr('Chọn thân nhân'),
                              ),
                              initialValue: _selectedRelative?.id ?? '',
                              items: [
                                DropdownMenuItem(
                                  value: '',
                                  child: Text(context.tr('Nhập người khác')),
                                ),
                                for (final member
                                    in widget.profile!.familyMembers)
                                  DropdownMenuItem(
                                    value: member.id,
                                    child: Text(
                                      '${member.name} · ${member.relationship}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: _saving ? null : _selectRelative,
                            ),
                            const SizedBox(height: 16),
                          ],
                          TextFormField(
                            key: const ValueKey('person-name'),
                            controller: _name,
                            enabled: !_saving,
                            readOnly: _isSelf || _selectedRelative != null,
                            maxLength: _isSelf || _selectedRelative != null
                                ? null
                                : 80,
                            textCapitalization: TextCapitalization.words,
                            decoration: InputDecoration(
                              labelText: context.tr('Họ và tên'),
                            ),
                            onChanged: _invalidateConfirmation,
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                ? context.tr('Vui lòng nhập họ và tên.')
                                : null,
                          ),
                          if (!_isSelf) ...[
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const ValueKey('person-relationship'),
                              controller: _relationship,
                              enabled: !_saving,
                              readOnly: _selectedRelative != null,
                              maxLength: 80,
                              decoration: InputDecoration(
                                labelText: context.tr('Mối quan hệ'),
                                counterText: '',
                              ),
                              onChanged: _invalidateConfirmation,
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                  ? context.tr(
                                      'Nhập mối quan hệ với người được đánh giá.',
                                    )
                                  : null,
                            ),
                          ],
                          ...[
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const ValueKey('person-age'),
                              controller: _age,
                              enabled: !_saving,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: context.tr('Tuổi'),
                              ),
                              onChanged: _invalidateConfirmation,
                              validator: (value) {
                                if (!_isSelf && (value ?? '').trim().isEmpty) {
                                  return null;
                                }
                                final age = int.tryParse(value?.trim() ?? '');
                                return age == null || age < 1 || age > 120
                                    ? context.tr('Nhập tuổi từ 1 đến 120.')
                                    : null;
                              },
                            ),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<String>(
                              key: ValueKey(
                                'gender-$_isSelf-${_selectedRelative?.id}',
                              ),
                              initialValue: _gender,
                              decoration: InputDecoration(
                                labelText: context.tr('Giới tính'),
                              ),
                              items: [
                                DropdownMenuItem(
                                  value: 'male',
                                  child: Text(context.tr('Nam')),
                                ),
                                DropdownMenuItem(
                                  value: 'female',
                                  child: Text(context.tr('Nữ')),
                                ),
                              ],
                              onChanged: _saving
                                  ? null
                                  : (value) => setState(() {
                                      _gender = value;
                                      _confirmed = false;
                                    }),
                              validator: (value) => _isSelf && value == null
                                  ? context.tr('Vui lòng chọn giới tính.')
                                  : null,
                            ),
                            for (final (controller, label, length, inputType)
                                in [
                                  (
                                    _occupation,
                                    'Nghề nghiệp (tùy chọn)',
                                    100,
                                    TextInputType.text,
                                  ),
                                  (
                                    _address,
                                    'Địa chỉ (tùy chọn)',
                                    200,
                                    TextInputType.streetAddress,
                                  ),
                                  (
                                    _phone,
                                    'Số điện thoại (tùy chọn)',
                                    20,
                                    TextInputType.phone,
                                  ),
                                ]) ...[
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: controller,
                                enabled: !_saving,
                                maxLength: length,
                                keyboardType: inputType,
                                decoration: InputDecoration(
                                  labelText: context.tr(label),
                                  counterText: '',
                                ),
                                onChanged: _invalidateConfirmation,
                              ),
                            ],
                          ],
                          const SizedBox(height: 16),
                          Material(
                            color: Colors.transparent,
                            child: CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                context.tr(
                                  'Tôi xác nhận thông tin và ảnh thuộc người được đánh giá ở trên.',
                                ),
                              ),
                              value: _confirmed,
                              onChanged: _saving
                                  ? null
                                  : (value) =>
                                        setState(() => _confirmed = value!),
                            ),
                          ),
                          Text(
                            context.tr(
                              'Hãy trả lời bảng hỏi theo tình trạng của người này.',
                            ),
                            style: TextStyle(
                              color: BreathCareColors.textSecondary,
                            ),
                          ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                context.tr(_error!),
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: _saving || !_confirmed ? null : _save,
                            child: Text(
                              context.tr(
                                _saving
                                    ? 'Đang lưu…'
                                    : 'Xác nhận và mở bảng hỏi',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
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
