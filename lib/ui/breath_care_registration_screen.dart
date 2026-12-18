import 'package:material_ui/material_ui.dart';

import '../l10n/language.dart';
import '../data/local_account_repository.dart';
import 'theme/breath_care_theme.dart';

class BreathCareRegistrationScreen extends StatefulWidget {
  const BreathCareRegistrationScreen({super.key, required this.repository});

  final LocalAccountRepository repository;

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
    'Mật khẩu',
  ];

  final _forms = List.generate(_headings.length, (_) => GlobalKey<FormState>());
  final _familyName = TextEditingController();
  final _givenName = TextEditingController();
  final _age = TextEditingController();
  final _occupation = TextEditingController();
  final _address = TextEditingController();
  final _contact = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  int _step = 0;
  bool _useEmail = false;
  bool _busy = false;
  bool _showPasswords = false;
  String? _error;

  @override
  void dispose() {
    _familyName.dispose();
    _givenName.dispose();
    _age.dispose();
    _occupation.dispose();
    _address.dispose();
    _contact.dispose();
    _password.dispose();
    _confirmation.dispose();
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

  // Kiểm tra từng bước và chỉ tạo tài khoản khi hoàn tất bước cuối.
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
          age: int.parse(_age.text.trim()),
          occupation: _occupation.text,
          address: _address.text,
        ),
        contact: _contact.text,
        password: _password.text,
        passwordConfirmation: _confirmation.text,
      );
      if (mounted) Navigator.of(context).pop(account);
    } on LocalAccountException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Chưa tạo được tài khoản. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? inputType,
    TextCapitalization capitalization = TextCapitalization.none,
    int? length,
    bool password = false,
    String? Function(String?)? validate,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !_busy,
      keyboardType: inputType,
      textCapitalization: capitalization,
      maxLength: length,
      obscureText: password && !_showPasswords,
      autocorrect: !password && inputType != TextInputType.emailAddress,
      enableSuggestions: !password,
      decoration: InputDecoration(
        labelText: context.tr(label),
        border: const OutlineInputBorder(),
        counterText: '',
      ),
      validator:
          validate ??
          (value) => (value?.trim().isEmpty ?? true)
              ? context.tr('Thông tin này là bắt buộc.')
              : null,
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
    );
  }

  List<Widget> _stepFields() => switch (_step) {
    0 => [
      _field(
        _familyName,
        'Họ',
        capitalization: TextCapitalization.words,
        length: 60,
      ),
      _field(
        _givenName,
        'Tên',
        capitalization: TextCapitalization.words,
        length: 60,
      ),
    ],
    1 => [
      _field(
        _age,
        'Tuổi',
        inputType: TextInputType.number,
        length: 3,
        validate: (value) {
          final age = int.tryParse(value?.trim() ?? '');
          return age == null || age < 1 || age > 120
              ? context.tr('Nhập tuổi từ 1 đến 120.')
              : null;
        },
      ),
      _field(
        _occupation,
        'Công việc',
        capitalization: TextCapitalization.sentences,
        length: 100,
      ),
      _field(
        _address,
        'Địa chỉ',
        inputType: TextInputType.streetAddress,
        capitalization: TextCapitalization.sentences,
        length: 200,
      ),
    ],
    2 => [
      Text(context.tr('Chọn số điện thoại hoặc email để đăng nhập.')),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: Text(context.tr('Số điện thoại')),
            selected: !_useEmail,
            onSelected: (_) => setState(() => _useEmail = false),
          ),
          ChoiceChip(
            label: const Text('Email'),
            selected: _useEmail,
            onSelected: (_) => setState(() => _useEmail = true),
          ),
        ],
      ),
      _field(
        _contact,
        _useEmail ? 'Địa chỉ email' : context.tr('Nhập số điện thoại'),
        inputType: _useEmail ? TextInputType.emailAddress : TextInputType.phone,
        length: _useEmail ? 254 : 24,
        validate: (value) {
          final contact = AccountContact.parse(value ?? '');
          return contact == null || contact.isEmail != _useEmail
              ? (_useEmail
                    ? context.tr('Nhập email hợp lệ.')
                    : context.tr('Nhập số điện thoại hợp lệ.'))
              : null;
        },
      ),
    ],
    _ => [
      _field(
        _password,
        context.tr('Nhập mật khẩu'),
        password: true,
        length: 256,
        validate: (value) => (value?.length ?? 0) < 8
            ? context.tr('Nhập ít nhất 8 ký tự.')
            : null,
      ),
      _field(
        _confirmation,
        'Xác nhận mật khẩu',
        password: true,
        length: 256,
        validate: (value) => value != _password.text
            ? context.tr('Mật khẩu xác nhận chưa trùng khớp.')
            : null,
      ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(context.tr('Hiện mật khẩu')),
        value: _showPasswords,
        onChanged: _busy
            ? null
            : (value) => setState(() => _showPasswords = value ?? false),
      ),
    ],
  };

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step == 0 && !_busy,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _step > 0 && !_busy) _back();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: context.tr('Quay lại'),
          onPressed: _busy ? null : _back,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(context.tr('Tạo tài khoản')),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            key: ValueKey(_step),
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: _forms[_step],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(context.tr('Bước ${_step + 1}/${_headings.length}')),
                    const SizedBox(height: 6),
                    Text(
                      context.tr(_headings[_step]),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 20),
                    for (final field in _stepFields()) ...[
                      field,
                      const SizedBox(height: 12),
                    ],
                    if (_error case final error?)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          context.tr(error),
                          style: const TextStyle(
                            color: BreathCareColors.alertText,
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _busy ? null : _continue,
                      child: Text(
                        context.tr(
                          _busy
                              ? 'Đang tạo tài khoản…'
                              : _step == _headings.length - 1
                              ? 'Đăng ký'
                              : 'Tiếp tục',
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
  );
}
