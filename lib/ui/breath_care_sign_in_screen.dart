import 'package:material_ui/material_ui.dart';

import '../l10n/language.dart';
import '../data/local_account_repository.dart';
import 'breath_care_registration_screen.dart';
import 'breath_care_welcome_screens.dart';
import 'components/screen_entrance.dart';
import 'theme/breath_care_theme.dart';

class BreathCareSignInScreen extends StatefulWidget {
  const BreathCareSignInScreen({
    super.key,
    required this.repository,
    required this.onAuthenticated,
  });

  final LocalAccountRepository repository;
  final Future<void> Function(LocalAccount) onAuthenticated;

  @override
  State<BreathCareSignInScreen> createState() => _BreathCareSignInScreenState();
}

class _BreathCareSignInScreenState extends State<BreathCareSignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _contact = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hidePassword = true;
  String? _error;

  @override
  void dispose() {
    _contact.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    await _authenticate(
      () => widget.repository.signIn(
        contact: _contact.text,
        password: _password.text,
      ),
    );
  }

  Future<void> _openRegistration() async {
    final account = await Navigator.of(context).push<LocalAccount>(
      MaterialPageRoute(
        builder: (_) =>
            BreathCareRegistrationScreen(repository: widget.repository),
      ),
    );
    if (account != null && mounted) await _authenticate(() async => account);
  }

  // Xử lý chung kết quả đăng nhập bằng mật khẩu và Google.
  Future<void> _authenticate(Future<LocalAccount?> Function() request) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final account = await request();
      if (!mounted || account == null) return;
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

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      backgroundColor: BreathCareColors.background,
      appBar: AppBar(
        backgroundColor: BreathCareColors.background,
        titleSpacing: 0,
        leading: BackButton(
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
        ),
        title: const Row(
          children: [
            BreathCareMark(size: 30),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'BreathCare AI',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: ScreenEntrance(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _SignInBanner(),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      decoration: BoxDecoration(
                        color: BreathCareColors.surface,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: BreathCareColors.border),
                      ),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _contact,
                              enabled: !_busy,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              maxLength: 254,
                              decoration: _decoration(
                                'Số điện thoại hoặc email',
                                Icons.person_outline,
                              ),
                              validator: (value) =>
                                  AccountContact.parse(value ?? '') == null
                                  ? context.tr(
                                      'Nhập số điện thoại hoặc email hợp lệ.',
                                    )
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _password,
                              enabled: !_busy,
                              obscureText: _hidePassword,
                              autocorrect: false,
                              enableSuggestions: false,
                              maxLength: 256,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submit(),
                              decoration:
                                  _decoration(
                                    'Mật khẩu',
                                    Icons.lock_outline,
                                  ).copyWith(
                                    suffixIcon: IconButton(
                                      tooltip: context.tr(
                                        _hidePassword
                                            ? 'Hiện mật khẩu'
                                            : 'Ẩn mật khẩu',
                                      ),
                                      onPressed: _busy
                                          ? null
                                          : () => setState(
                                              () => _hidePassword =
                                                  !_hidePassword,
                                            ),
                                      icon: Icon(
                                        _hidePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                    ),
                                  ),
                              validator: (value) =>
                                  value == null || value.isEmpty
                                  ? context.tr('Nhập mật khẩu.')
                                  : null,
                            ),
                            if (_error case final error?) ...[
                              const SizedBox(height: 12),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  context.tr(error),
                                  style: const TextStyle(
                                    color: BreathCareColors.alertText,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: _busy ? null : _submit,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(50),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: _busy
                                  ? SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        semanticsLabel: context.tr(
                                          'Đang đăng nhập',
                                        ),
                                      ),
                                    )
                                  : Text(context.tr('Đăng nhập')),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _authenticate(
                                      widget.repository.signInWithGoogle,
                                    ),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: BreathCareColors.surface,
                                foregroundColor: BreathCareColors.textPrimary,
                                side: const BorderSide(
                                  color: BreathCareColors.borderStrong,
                                ),
                                minimumSize: const Size.fromHeight(50),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: Image.asset(
                                'assets/images/google_g.png',
                                width: 18,
                                height: 18,
                                fit: BoxFit.contain,
                                excludeFromSemantics: true,
                              ),
                              label: Text(
                                context.tr('Đăng nhập bằng Google'),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            const SizedBox(height: 3),
                            TextButton(
                              onPressed: _busy ? null : _openRegistration,
                              child: Text(
                                context.tr('Chưa có tài khoản? Đăng ký'),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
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

  InputDecoration _decoration(String label, IconData icon) {
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide(color: BreathCareColors.borderStrong),
    );
    return InputDecoration(
      labelText: context.tr(label),
      labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      prefixIcon: Icon(icon, color: BreathCareColors.primary),
      filled: true,
      fillColor: BreathCareColors.background,
      enabledBorder: border,
      border: border,
      counterText: '',
      errorMaxLines: 3,
    );
  }
}

class _SignInBanner extends StatelessWidget {
  const _SignInBanner();

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [BreathCareColors.primaryDark, BreathCareColors.primary],
        ),
      ),
      child: Stack(
        children: [
          const Positioned(
            top: -20,
            right: -12,
            child: Icon(
              Icons.shield_outlined,
              size: 144,
              color: Color(0x29C2EFFF),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 28,
                  height: 4,
                  decoration: BoxDecoration(
                    color: BreathCareColors.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  context.tr('Chào mừng trở lại'),
                  style: TextStyle(
                    color: BreathCareColors.onPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  context.tr('Mở hồ sơ và lịch chăm sóc của bạn.'),
                  style: TextStyle(
                    color: BreathCareColors.primaryContainer,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
