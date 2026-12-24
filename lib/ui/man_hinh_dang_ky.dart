import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/kho_tai_khoan.dart';
import '../l10n/ngon_ngu.dart';
import 'components/xac_thuc.dart';
import 'components/thong_tin_ca_nhan.dart';
import 'theme/giao_dien_chung.dart';

class BreathCareRegistrationScreen extends StatefulWidget {
  const BreathCareRegistrationScreen({
    super.key,
    required this.repository,
    this.onSignIn,
  });

  final LocalAccountRepository repository;
  final VoidCallback? onSignIn;

  @override
  State<BreathCareRegistrationScreen> createState() =>
      _BreathCareRegistrationScreenState();
}

class _BreathCareRegistrationScreenState
    extends State<BreathCareRegistrationScreen> {
  static const _headings = [
    'Họ và tên',
    'Thông tin cá nhân',
    'Thông tin đăng nhập',
    'Bảo mật tài khoản',
  ];
  final _forms = List.generate(_headings.length, (_) => GlobalKey<FormState>());
  final _familyName = TextEditingController();
  final _givenName = TextEditingController();
  final _personal = PersonalFormData();
  final _contact = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  int _step = 0;
  bool _useEmail = false;
  bool _busy = false;
  String? _error;
  String? _contactError;

  @override
  void dispose() {
    _personal.dispose();
    for (final field in [
      _familyName,
      _givenName,
      _contact,
      _password,
      _confirmation,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  void _back() {
    if (_busy) return;
    if (_step == 0) {
      Navigator.of(context).pop();
    } else {
      FocusScope.of(context).unfocus();
      setState(() {
        _step--;
        _error = null;
      });
    }
  }

  void _selectEmail(bool value) {
    if (_useEmail == value) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _useEmail = value;
      _contact.clear();
      _contactError = null;
    });
  }

  Future<void> _continue() async {
    if (_busy || !_forms[_step].currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (_step < _headings.length - 1) {
      setState(() {
        _step++;
        _error = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final account = await widget.repository.register(
        familyName: _familyName.text,
        givenName: _givenName.text,
        profile: AccountProfileSeed(
          birthDate: _personal.birthDate,
          gender: _personal.gender!,
          occupation: _personal.occupation.text,
          address: _personal.address,
        ),
        contact: _contact.text,
        password: _password.text,
        passwordConfirmation: _confirmation.text,
      );
      if (!mounted) return;
      TextInput.finishAutofillContext();
      Navigator.of(context).pop(account);
    } on LocalAccountException catch (error) {
      if (!mounted) return;
      setState(() {
        if (error.duplicateContact) {
          _step = 2;
          _contactError = error.message;
        } else {
          _error = error.message;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Chưa tạo được tài khoản. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Widget> _stepFields() => switch (_step) {
    0 => [
      AuthTextField(
        controller: _familyName,
        label: 'Họ',
        icon: Icons.person_outline_rounded,
        capitalization: TextCapitalization.words,
        maxLength: 60,
        autofillHints: const [AutofillHints.familyName],
      ),
      AuthTextField(
        controller: _givenName,
        label: 'Tên',
        icon: Icons.person_outline_rounded,
        capitalization: TextCapitalization.words,
        maxLength: 60,
        autofillHints: const [AutofillHints.givenName],
        onSubmitted: _continue,
      ),
    ],
    1 => [PersonalFields(data: _personal)],
    2 => [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: Text(context.tr('Số điện thoại')),
            selected: !_useEmail,
            onSelected: (_) => _selectEmail(false),
          ),
          ChoiceChip(
            label: const Text('Email'),
            selected: _useEmail,
            onSelected: (_) => _selectEmail(true),
          ),
        ],
      ),
      AuthTextField(
        key: ValueKey(_useEmail),
        controller: _contact,
        label: _useEmail ? 'Địa chỉ email' : 'Nhập số điện thoại',
        icon: _useEmail ? Icons.mail_outline_rounded : Icons.phone_outlined,
        keyboardType: _useEmail
            ? TextInputType.emailAddress
            : TextInputType.phone,
        autofillHints: [
          _useEmail ? AutofillHints.email : AutofillHints.telephoneNumber,
        ],
        maxLength: _useEmail ? 254 : 24,
        error: _contactError,
        onChanged: () {
          if (_contactError != null) setState(() => _contactError = null);
        },
        validator: (value) {
          final contact = AccountContact.forRegistration(value ?? '');
          return contact == null || contact.isEmail != _useEmail
              ? context.tr(
                  _useEmail
                      ? 'Nhập email hợp lệ.'
                      : 'Nhập số điện thoại hợp lệ.',
                )
              : null;
        },
        onSubmitted: _continue,
      ),
    ],
    _ => [
      PasswordTextField(
        controller: _password,
        enabled: !_busy,
        newPassword: true,
        onChanged: () {
          if (_confirmation.text.isNotEmpty) {
            _forms[_step].currentState?.validate();
          }
        },
        validator: (value) =>
            (value?.length ?? 0) < LocalAccountRepository.minimumPasswordLength
            ? context.tr('Nhập ít nhất 8 ký tự.')
            : null,
      ),
      PasswordTextField(
        controller: _confirmation,
        enabled: !_busy,
        newPassword: true,
        confirmation: true,
        validator: (value) => value == null || value.isEmpty
            ? context.tr('Thông tin này là bắt buộc.')
            : value != _password.text
            ? context.tr('Mật khẩu xác nhận chưa trùng khớp.')
            : null,
        onSubmitted: _continue,
      ),
    ],
  };

  @override
  Widget build(BuildContext context) => AutofillGroup(
    onDisposeAction: AutofillContextAction.cancel,
    child: AuthLayout(
      title: 'Tạo tài khoản',
      busy: _busy,
      step: _step,
      onBack: _back,
      children: [
        Row(
          children: [
            Text(
              context.tr('Bước ${_step + 1}/${_headings.length}'),
              style: const TextStyle(
                color: BreathCareColors.primary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 16),
            for (var i = 0; i < _headings.length; i++)
              Expanded(
                child: Container(
                  margin: const EdgeInsets.only(left: 4),
                  height: 4,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    color: i <= _step
                        ? BreathCareColors.primary
                        : BreathCareColors.border,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          context.tr(_headings[_step]),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        Form(
          key: _forms[_step],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final field in _stepFields()) ...[
                const SizedBox(height: 16),
                field,
              ],
            ],
          ),
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 16),
          AuthErrorMessage(text: error),
        ],
        const SizedBox(height: 24),
        AuthPrimaryButton(
          label: _step == _headings.length - 1 ? 'Đăng ký' : 'Tiếp tục',
          busy: _busy,
          loadingLabel: 'Đang tạo tài khoản…',
          onPressed: _continue,
        ),
        const SizedBox(height: 16),
        AuthFooter(
          signIn: true,
          onPressed: _busy
              ? null
              : () {
                  widget.onSignIn?.call();
                  Navigator.of(context).pop();
                },
        ),
      ],
    ),
  );
}
