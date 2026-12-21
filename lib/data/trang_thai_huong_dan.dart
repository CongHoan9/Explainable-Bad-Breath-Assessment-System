import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Ghi nhớ việc xem hoặc bỏ qua hướng dẫn riêng cho từng tài khoản.
class UserGuidePreferences {
  const UserGuidePreferences();

  static const _storage = FlutterSecureStorage();

  String _key(String scope) =>
      'breathcare.user_guide.v1.${sha256.convert(utf8.encode(scope))}';

  Future<bool> shouldOffer(String scope) async {
    try {
      return await _storage.read(key: _key(scope)) == null;
    } on Exception {
      return false;
    }
  }

  Future<void> markSeen(String scope, {required bool completed}) async {
    try {
      await _storage.write(
        key: _key(scope),
        value: completed ? 'completed' : 'dismissed',
      );
    } on Exception {
      // Nếu lưu lỗi, người dùng vẫn có thể mở lại hướng dẫn từ menu.
    }
  }
}
