import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/kho_tai_khoan.dart';
import '../l10n/ngon_ngu.dart';
import 'components/xac_thuc.dart';
import 'man_hinh_dang_ky.dart';
import 'man_hinh_quen_mat_khau.dart';
import 'theme/giao_dien_chung.dart';

class BreathCareSignInScreen extends StatefulWidget {
  const BreathCareSignInScreen({
    super.key,
    required this.repository,
    required this.onAuthenticated,
    this.sessionExpired = false,
  });

  final LocalAccountRepository repository;
  final Future<void> Function(LocalAccount) onAuthenticated;
  final bool sessionExpired;

  @override
  State<BreathCareSignInScreen> createState() => _BreathCareSignInScreenState();
}

class _BreathCareSignInScreenState extends State<BreathCareSignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _contact = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _contact.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (_busy || !_formKey.currentState!.validate()) return;
    _authenticate(
      () => widget.repository.signIn(
        contact: _contact.text,
        password: _password.text,
      ),
      savePassword: true,
    );
  }

  Future<void> _openRegistration() async {
    FocusScope.of(context).unfocus();
    final account = await Navigator.of(context).push<LocalAccount>(
      MaterialPageRoute(
        builder: (_) =>
            BreathCareRegistrationScreen(repository: widget.repository),
      ),
    );
    if (account != null && mounted) await _authenticate(() async => account);
  }

  Future<void> _authenticate(
    Future<LocalAccount?> Function() request, {
    bool savePassword = false,
  }) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final account = await request();
      if (!mounted || account == null) return;
      if (savePassword) TextInput.finishAutofillContext();
      _password.clear();
      await widget.onAuthenticated(account);
    } on LocalAccountException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Không thể truy cập tài khoản. Vui lòng thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) => AuthLayout(
    title: 'Chào mừng trở lại',
    busy: _busy,
    showBack: !widget.sessionExpired,
    children: [
      if (widget.sessionExpired) ...[
        const AuthErrorMessage(
          text: 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
        ),
        const SizedBox(height: 16),
      ],
      AutofillGroup(
        onDisposeAction: AutofillContextAction.cancel,
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthTextField(
                controller: _contact,
                enabled: !_busy,
                label: 'Số điện thoại hoặc email',
                icon: Icons.person_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                maxLength: 254,
                autofillHints: const [
                  AutofillHints.username,
                  AutofillHints.email,
                  AutofillHints.telephoneNumber,
                ],
                onChanged: _clearError,
                validator: (value) => AccountContact.parse(value ?? '') == null
                    ? context.tr('Nhập số điện thoại hoặc email hợp lệ.')
                    : null,
              ),
              const SizedBox(height: 16),
              PasswordTextField(
                controller: _password,
                enabled: !_busy,
                onSubmitted: _submit,
                onChanged: _clearError,
                validator: (value) => value == null || value.isEmpty
                    ? context.tr('Nhập mật khẩu.')
                    : null,
              ),
            ],
          ),
        ),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: _busy
              ? null
              : () {
                  FocusScope.of(context).unfocus();
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BreathCarePasswordHelpScreen(),
                    ),
                  );
                },
          child: Text(context.tr('Quên mật khẩu')),
        ),
      ),
      if (_error case final error?) ...[
        AuthErrorMessage(text: error),
        const SizedBox(height: 12),
      ],
      const SizedBox(height: 8),
      AuthPrimaryButton(
        label: 'Đăng nhập',
        busy: _busy,
        loadingLabel: 'Đang đăng nhập',
        onPressed: _submit,
      ),
      if (widget.repository.googleAvailable) ...[
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _authenticate(widget.repository.signInWithGoogle),
          style: OutlinedButton.styleFrom(
            foregroundColor: BreathCareColors.textPrimary,
            side: const BorderSide(color: BreathCareColors.borderStrong),
            minimumSize: const Size.fromHeight(54),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: Image.asset(
            'assets/images/google_g.png',
            width: 20,
            height: 20,
            excludeFromSemantics: true,
          ),
          label: Text(
            context.tr('Đăng nhập bằng Google'),
            textAlign: TextAlign.center,
          ),
        ),
      ],
      const SizedBox(height: 16),
      AuthFooter(onPressed: _busy ? null : _openRegistration),
    ],
  );
}
