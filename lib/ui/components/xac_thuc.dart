import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:material_ui/material_ui.dart';

import '../../l10n/ngon_ngu.dart';
import '../man_hinh_chao.dart';
import '../theme/giao_dien_chung.dart';
import 'hieu_ung_mo_man_hinh.dart';

const _errorColor = Color(0xFFDC2626);
const _fieldColor = Color(0xFFF3F4F6);
const _fieldRadius = BorderRadius.all(Radius.circular(12));
const _buttonRadius = BorderRadius.all(Radius.circular(14));
const _controlHeight = 54.0;

class AuthLayout extends StatelessWidget {
  const AuthLayout({
    super.key,
    required this.title,
    required this.children,
    this.busy = false,
    this.onBack,
    this.step = 0,
    this.showBack = true,
  });

  final String title;
  final List<Widget> children;
  final bool busy;
  final bool showBack;
  final VoidCallback? onBack;
  final int step;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy && step == 0,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !busy && step > 0) onBack?.call();
    },
    child: Scaffold(
      backgroundColor: BreathCareColors.surface,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 504),
            child: SingleChildScrollView(
              key: ValueKey(step),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: ScreenEntrance(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (showBack)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          tooltip: context.tr('Quay lại'),
                          onPressed: busy
                              ? null
                              : onBack ?? () => Navigator.maybePop(context),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                      )
                    else
                      const SizedBox(height: 24),
                    const SizedBox(height: 16),
                    AuthHeader(title: title),
                    const SizedBox(height: 24),
                    ...children,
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

class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Row(
        children: [
          BreathCareMark(size: 44),
          SizedBox(width: 12),
          Flexible(
            child: Text(
              'BreathCare AI',
              style: TextStyle(
                color: BreathCareColors.primaryDark,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 24),
      Semantics(
        header: true,
        child: Text(
          context.tr(title),
          style: const TextStyle(
            color: BreathCareColors.textPrimary,
            fontSize: 28,
            height: 1.2,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
        ),
      ),
    ],
  );
}

class AuthTextField extends StatelessWidget {
  const AuthTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.enabled = true,
    this.keyboardType,
    this.inputFormatters,
    this.autofillHints,
    this.maxLength,
    this.capitalization = TextCapitalization.none,
    this.obscure = false,
    this.suffix,
    this.validator,
    this.onSubmitted,
    this.onChanged,
    this.error,
    this.password = false,
    this.boxedError = false,
    this.hint,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final String? hint;
  final bool enabled, obscure, password, boxedError;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final Iterable<String>? autofillHints;
  final int? maxLength;
  final TextCapitalization capitalization;
  final Widget? suffix;
  final FormFieldValidator<String>? validator;
  final VoidCallback? onSubmitted, onChanged;
  final String? error;

  static const _border = OutlineInputBorder(
    borderRadius: _fieldRadius,
    borderSide: BorderSide(color: Colors.transparent),
  );

  @override
  Widget build(BuildContext context) {
    final name = context.tr(label);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: BreathCareColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          label: name,
          child: TextFormField(
            controller: controller,
            enabled: enabled,
            maxLength: maxLength,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            textCapitalization: capitalization,
            autofillHints: autofillHints,
            obscureText: obscure,
            autocorrect: false,
            enableSuggestions: !password,
            enableIMEPersonalizedLearning: !password,
            textInputAction: onSubmitted == null
                ? TextInputAction.next
                : TextInputAction.done,
            onFieldSubmitted: onSubmitted == null
                ? null
                : (_) => onSubmitted!(),
            onChanged: (_) => onChanged?.call(),
            style: const TextStyle(fontSize: 15, height: 1.3),
            autovalidateMode: AutovalidateMode.onUserInteraction,
            forceErrorText: error == null ? null : context.tr(error!),
            validator:
                validator ??
                (s) => s == null || s.trim().isEmpty
                    ? context.tr('Thông tin này là bắt buộc.')
                    : null,
            errorBuilder: boxedError
                ? (context, text) => AuthErrorMessage(text: text)
                : null,
            decoration: InputDecoration(
              hintText: hint == null ? null : context.tr(hint!),
              hintStyle: const TextStyle(
                fontSize: 14,
                color: BreathCareColors.textMuted,
              ),
              hintMaxLines: 1,
              counterText: '',
              filled: true,
              fillColor: _fieldColor,
              prefixIcon: Icon(
                icon,
                size: 21,
                color: BreathCareColors.textSecondary,
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 48,
                minHeight: _controlHeight,
              ),
              suffixIcon: suffix,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: _border,
              enabledBorder: _border,
              disabledBorder: _border,
              focusedBorder: _border.copyWith(
                borderSide: const BorderSide(
                  color: BreathCareColors.primary,
                  width: 1.6,
                ),
              ),
              errorBorder: _border.copyWith(
                borderSide: const BorderSide(color: _errorColor),
              ),
              focusedErrorBorder: _border.copyWith(
                borderSide: const BorderSide(color: _errorColor, width: 1.6),
              ),
              errorStyle: const TextStyle(color: _errorColor, fontSize: 13),
              errorMaxLines: 6,
            ),
          ),
        ),
      ],
    );
  }
}

class PasswordTextField extends StatefulWidget {
  const PasswordTextField({
    super.key,
    required this.controller,
    required this.enabled,
    required this.validator,
    this.onSubmitted,
    this.onChanged,
    this.newPassword = false,
    this.confirmation = false,
  });
  final TextEditingController controller;
  final bool enabled, newPassword, confirmation;
  final FormFieldValidator<String> validator;
  final VoidCallback? onSubmitted, onChanged;

  @override
  State<PasswordTextField> createState() => _PasswordTextFieldState();
}

class _PasswordTextFieldState extends State<PasswordTextField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => AuthTextField(
    controller: widget.controller,
    enabled: widget.enabled,
    label: widget.confirmation ? 'Xác nhận mật khẩu' : 'Mật khẩu',
    hint: widget.newPassword && !widget.confirmation
        ? 'Nhập ít nhất 8 ký tự.'
        : null,
    icon: Icons.lock_outline_rounded,
    maxLength: 256,
    password: true,
    keyboardType: TextInputType.visiblePassword,
    obscure: _hidden,
    autofillHints: [
      widget.newPassword ? AutofillHints.newPassword : AutofillHints.password,
    ],
    validator: widget.validator,
    onChanged: widget.onChanged,
    onSubmitted: widget.onSubmitted,
    boxedError: widget.confirmation,
    suffix: IconButton(
      tooltip: context.tr(_hidden ? 'Hiện mật khẩu' : 'Ẩn mật khẩu'),
      onPressed: widget.enabled
          ? () => setState(() => _hidden = !_hidden)
          : null,
      icon: Icon(
        _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        size: 21,
      ),
    ),
  );
}

class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.loadingLabel,
  });
  final String label;
  final String? loadingLabel;
  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: BreathCareColors.primary,
      foregroundColor: Colors.white,
      disabledBackgroundColor: BreathCareColors.primaryDark,
      minimumSize: const Size.fromHeight(_controlHeight),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      shape: const RoundedRectangleBorder(borderRadius: _buttonRadius),
    ),
    child: busy
        ? SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(
              semanticsLabel: context.tr(loadingLabel ?? label),
              color: Colors.white,
              strokeWidth: 2,
            ),
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  context.tr(label),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const Icon(Icons.arrow_forward_rounded, size: 20),
            ],
          ),
  );
}

class AuthErrorMessage extends StatelessWidget {
  const AuthErrorMessage({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        color: Color(0xFFFEF2F2),
        borderRadius: _fieldRadius,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, color: _errorColor, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.tr(text),
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: Color(0xFFB91C1C),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class AuthFooter extends StatelessWidget {
  const AuthFooter({super.key, required this.onPressed, this.signIn = false});
  final VoidCallback? onPressed;
  final bool signIn;

  @override
  Widget build(BuildContext context) {
    final label = context.tr(
      signIn ? 'Đã có tài khoản? Đăng nhập' : 'Chưa có tài khoản? Đăng ký',
    );
    final action = context.tr(signIn ? 'Đăng nhập' : 'Đăng ký');
    final mark = label.toLowerCase().lastIndexOf(action.toLowerCase());
    return TextButton(
      onPressed: onPressed,
      child: Text.rich(
        TextSpan(
          children: [
            if (mark > 0)
              TextSpan(
                text: label.substring(0, mark),
                style: const TextStyle(
                  fontWeight: FontWeight.w400,
                  color: BreathCareColors.textSecondary,
                ),
              ),
            TextSpan(
              text: mark > 0 ? label.substring(mark) : label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}
