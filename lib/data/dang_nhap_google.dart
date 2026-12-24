import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class GoogleAccountIdentity {
  const GoogleAccountIdentity({
    required this.subject,
    required this.email,
    required this.name,
  });

  final String subject;
  final String email;
  final String name;
}

class GoogleAccountException implements Exception {
  const GoogleAccountException(this.message);

  final String message;
}

class GoogleAccountProvider {
  const GoogleAccountProvider();

  static const _webClientId = String.fromEnvironment(
    'BREATHCARE_GOOGLE_WEB_CLIENT_ID',
  );
  static Future<void>? _initialization;

  bool get available =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      _webClientId.trim().isNotEmpty;

  /// Đăng nhập Google trên Android khi bản cài có Web Client ID.
  Future<GoogleAccountIdentity?> authenticate() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      throw const GoogleAccountException(
        'Đăng nhập Google hiện được hỗ trợ trong bản Android.',
      );
    }
    if (_webClientId.trim().isEmpty) {
      throw const GoogleAccountException(
        'Bản cài này chưa được cấu hình đăng nhập Google.',
      );
    }
    final signIn = GoogleSignIn.instance;
    try {
      await (_initialization ??= signIn.initialize(
        serverClientId: _webClientId.trim(),
      ));
      // Luôn cho chọn lại tài khoản Google, kể cả khi đã có phiên trước.
      await signIn.signOut();
      final user = await signIn.authenticate();
      if (user.id.isEmpty ||
          user.email.isEmpty ||
          user.authentication.idToken == null) {
        throw const GoogleAccountException(
          'Google chưa trả về thông tin tài khoản hợp lệ.',
        );
      }
      return GoogleAccountIdentity(
        subject: user.id,
        email: user.email,
        name: user.displayName?.trim() ?? '',
      );
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      if (error.code == GoogleSignInExceptionCode.clientConfigurationError) {
        throw const GoogleAccountException(
          'Cấu hình đăng nhập Google trên bản cài này chưa hợp lệ.',
        );
      }
      throw const GoogleAccountException(
        'Chưa đăng nhập được bằng Google. Vui lòng thử lại.',
      );
    }
  }
}
