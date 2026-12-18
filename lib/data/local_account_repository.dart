import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'google_account_provider.dart';

class AccountContact {
  const AccountContact._(this.value, {required this.isEmail});

  final String value;
  final bool isEmail;

  static AccountContact? parse(String input) {
    final value = input.trim();
    if (value.contains('@')) {
      return value.length <= 254 &&
              RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)
          ? AccountContact._(value.toLowerCase(), isEmail: true)
          : null;
    }
    final phone = value.replaceAll(RegExp(r'[\s().-]'), '');
    if (RegExp(r'^0[1-9]\d{7,9}$').hasMatch(phone)) {
      return AccountContact._('+84${phone.substring(1)}', isEmail: false);
    }
    if (RegExp(r'^\+?[1-9]\d{7,14}$').hasMatch(phone)) {
      return AccountContact._(
        phone.startsWith('+') ? phone : '+$phone',
        isEmail: false,
      );
    }
    return null;
  }
}

class AccountProfileSeed {
  const AccountProfileSeed({
    required this.age,
    required this.occupation,
    required this.address,
  });

  final int age;
  final String occupation;
  final String address;

  Map<String, Object> toJson() => {
    'age': age,
    'occupation': occupation,
    'address': address,
  };

  static AccountProfileSeed? fromJson(Object? value) {
    if (value case {
      'age': final int age,
      'occupation': final String occupation,
      'address': final String address,
    }) {
      return AccountProfileSeed(
        age: age,
        occupation: occupation,
        address: address,
      );
    }
    return null;
  }
}

class LocalAccount {
  const LocalAccount({
    required this.email,
    required this.name,
    this.storageId = '',
    this.usesLegacyData = false,
    this.phone = '',
    this.pendingProfile,
  });

  final String email;
  final String name;
  final String phone;
  final String storageId;
  final bool usesLegacyData;
  final AccountProfileSeed? pendingProfile;

  String get primaryContact => email.isNotEmpty ? email : phone;
}

class LocalAccountException implements Exception {
  const LocalAccountException(this.message);

  final String message;
}

class LocalAccountRepository {
  const LocalAccountRepository([
    this._storage = const FlutterSecureStorage(
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.unlocked_this_device,
      ),
    ),
    this._google = const GoogleAccountProvider(),
  ]);

  static const _storageKey = 'breathcare.local_accounts.v1';
  static Future<void> _pending = Future<void>.value();
  final FlutterSecureStorage _storage;
  final GoogleAccountProvider _google;

  /// Chỉ khôi phục tài khoản đang hoạt động trên thiết bị.
  Future<LocalAccount?> restoreSession() => _serialize(() async {
    final data = await _read();
    final key = data['session'] as String?;
    final record = _accounts(data)[key] as Map<String, dynamic>?;
    return record == null ? null : _account(record);
  });

  Future<LocalAccount> register({
    required String familyName,
    required String givenName,
    required AccountProfileSeed profile,
    required String contact,
    required String password,
    required String passwordConfirmation,
  }) => _serialize(() async {
    final family = familyName.trim();
    final given = givenName.trim();
    final address = profile.address.trim();
    final occupation = profile.occupation.trim();
    if (family.isEmpty ||
        given.isEmpty ||
        occupation.isEmpty ||
        address.isEmpty ||
        profile.age < 1 ||
        profile.age > 120) {
      throw const LocalAccountException(
        'Vui lòng điền đầy đủ thông tin cá nhân.',
      );
    }
    final login = AccountContact.parse(contact);
    if (login == null) {
      throw const LocalAccountException(
        'Nhập số điện thoại hoặc email hợp lệ.',
      );
    }
    if (password.length < 8 || passwordConfirmation != password) {
      throw const LocalAccountException(
        'Mật khẩu cần ít nhất 8 ký tự và phải trùng với mật khẩu xác nhận.',
      );
    }
    final data = await _read();
    final accounts = _accounts(data);
    final key = 'password:${login.value}';
    if (accounts.containsKey(key)) {
      throw const LocalAccountException(
        'Số điện thoại hoặc email này đã được đăng ký trên thiết bị.',
      );
    }

    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final hash = await compute(_derivePasswordHash, (password, salt));
    final record = <String, dynamic>{
      'storageId': _newStorageId(),
      if (login.isEmail) 'email': login.value else 'phone': login.value,
      'name': '$family $given',
      'pendingProfile': AccountProfileSeed(
        age: profile.age,
        occupation: occupation,
        address: address,
      ).toJson(),
      'salt': base64Encode(salt),
      'hash': base64Encode(hash),
    };
    accounts[key] = record;
    data['session'] = key;
    await _write(data);
    return _account(record);
  });

  Future<LocalAccount> signIn({
    required String contact,
    required String password,
  }) => _serialize(() async {
    final login = AccountContact.parse(contact);
    const invalid = LocalAccountException(
      'Thông tin đăng nhập hoặc mật khẩu không đúng.',
    );
    if (login == null) throw invalid;
    final data = await _read();
    final key = 'password:${login.value}';
    final record = _accounts(data)[key] as Map<String, dynamic>?;
    if (record == null) throw invalid;

    final salt = base64Decode(record['salt'] as String);
    final expected = base64Decode(record['hash'] as String);
    final actual = await compute(_derivePasswordHash, (password, salt));
    if (!_matches(actual, expected)) throw invalid;

    data['session'] = key;
    await _write(data);
    return _account(record);
  });

  Future<LocalAccount?> signInWithGoogle() async {
    final GoogleAccountIdentity? identity;
    try {
      identity = await _google.authenticate();
    } on GoogleAccountException catch (error) {
      throw LocalAccountException(error.message);
    }
    final verified = identity;
    if (verified == null) return null;
    return _serialize(() async {
      final data = await _read();
      final accounts = _accounts(data);
      final key = 'google:${verified.subject}';
      final record =
          accounts[key] as Map<String, dynamic>? ??
          {'storageId': _newStorageId()};
      record['email'] = verified.email;
      record['name'] = verified.name.isEmpty ? verified.email : verified.name;
      accounts[key] = record;
      data['session'] = key;
      await _write(data);
      return _account(record);
    });
  }

  Future<void> signOut() => _serialize(() async {
    final data = await _read();
    data.remove('session');
    await _write(data);
  });

  Future<void> completeProfileSetup(LocalAccount account) => _serialize(
    () async {
      if (account.pendingProfile == null) return;
      final data = await _read();
      final record = _accounts(data)[data['session']] as Map<String, dynamic>?;
      if (record?['storageId'] != account.storageId) return;
      record!.remove('pendingProfile');
      await _write(data);
    },
  );

  LocalAccount _account(Map<String, dynamic> record) => LocalAccount(
    email: record['email'] as String? ?? '',
    phone: record['phone'] as String? ?? '',
    name: record['name'] as String,
    storageId: record['storageId'] as String,
    usesLegacyData: record['usesLegacyData'] == true,
    pendingProfile: AccountProfileSeed.fromJson(record['pendingProfile']),
  );

  Map<String, dynamic> _accounts(Map<String, dynamic> data) =>
      data['accounts'] as Map<String, dynamic>;

  static String _newStorageId() {
    final random = Random.secure();
    return base64UrlEncode(List<int>.generate(24, (_) => random.nextInt(256)));
  }

  // Xếp hàng các thao tác để tránh ghi đè khi nhiều yêu cầu đến cùng lúc.
  Future<T> _serialize<T>(Future<T> Function() operation) {
    final next = _pending.then((_) => operation());
    _pending = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<Map<String, dynamic>> _read() async {
    final encoded = await _storage.read(key: _storageKey);
    if (encoded == null) {
      return <String, dynamic>{'version': 2, 'accounts': <String, dynamic>{}};
    }
    final data = jsonDecode(encoded) as Map<String, dynamic>;
    if (data['version'] == 2) return data;
    final accounts = _accounts(data);
    final previousSession = data['session'] as String?;
    final upgraded = <String, dynamic>{
      'version': 2,
      'accounts': <String, dynamic>{
        for (final entry in accounts.entries)
          'password:${entry.key}': {
            ...entry.value as Map<String, dynamic>,
            'email': entry.key,
            'storageId': _newStorageId(),
            if (accounts.length == 1) 'usesLegacyData': true,
          },
      },
      if (previousSession != null) 'session': 'password:$previousSession',
    };
    await _write(upgraded);
    return upgraded;
  }

  Future<void> _write(Map<String, dynamic> data) =>
      _storage.write(key: _storageKey, value: jsonEncode(data));

  bool _matches(List<int> actual, List<int> expected) {
    if (actual.length != expected.length) return false;
    var difference = 0;
    for (var i = 0; i < actual.length; i++) {
      difference |= actual[i] ^ expected[i];
    }
    return difference == 0;
  }
}

// Dùng PBKDF2 với muối riêng để kiểm tra mật khẩu khi đăng nhập.
Future<List<int>> _derivePasswordHash((String, List<int>) input) async {
  final (password, salt) = input;
  final key = await Pbkdf2.hmacSha256(
    iterations: 600000,
    bits: 256,
  ).deriveKeyFromPassword(password: password, nonce: salt);
  return key.extractBytes();
}
