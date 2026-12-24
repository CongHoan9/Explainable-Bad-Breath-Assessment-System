import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'dang_nhap_google.dart';
import 'dia_chi_viet_nam.dart';
import '../model/ngay_sinh.dart';

class AccountContact {
  const AccountContact._(this.value, {required this.isEmail});

  final String value;
  final bool isEmail;

  // Giữ cách đọc tài khoản cũ khi đăng nhập. Kiểm tra kỹ hơn khi tạo mới.
  static AccountContact? forRegistration(String input) {
    final contact = parse(input);
    if (contact == null || !contact.isEmail) return contact;
    final parts = contact.value.split('@');
    final local = parts.first;
    if (local.length > 64 ||
        local.startsWith('.') ||
        local.endsWith('.') ||
        local.contains('..') ||
        RegExp(r'[<>(),;:\[\]\\"]').hasMatch(local)) {
      return null;
    }
    final label = RegExp(
      r'^[\p{L}\p{N}](?:[\p{L}\p{N}-]{0,61}[\p{L}\p{N}])?$',
      unicode: true,
    );
    final domain = parts.last.split('.');
    return domain.every(label.hasMatch) &&
            !RegExp(r'^\d+$').hasMatch(domain.last)
        ? contact
        : null;
  }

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
    required this.birthDate,
    required this.gender,
    required this.occupation,
    required this.address,
    this.legacyAge,
  });

  final String birthDate;
  final String gender;
  final int? legacyAge;
  int get age => BirthDate.age(birthDate) ?? legacyAge ?? 0;
  final String occupation;
  final String address;

  Map<String, Object> toJson() => {
    'age': age,
    'birthDate': birthDate,
    'gender': gender,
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
        legacyAge: age,
        birthDate: value['birthDate'] as String? ?? '',
        gender: value['gender'] as String? ?? 'unspecified',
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
    this.sessionCreatedAt,
  });

  final String email;
  final String name;
  final String phone;
  final String storageId;
  final bool usesLegacyData;
  final AccountProfileSeed? pendingProfile;
  final DateTime? sessionCreatedAt;
  DateTime? get sessionExpiresAt =>
      sessionCreatedAt?.add(LocalAccountRepository.sessionLifetime);

  String get primaryContact => email.isNotEmpty ? email : phone;
}

class LocalAccountException implements Exception {
  const LocalAccountException(this.message, {this.duplicateContact = false});

  final String message;
  final bool duplicateContact;
}

class LocalAccountRepository {
  const LocalAccountRepository([
    this._storage = const FlutterSecureStorage(
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.unlocked_this_device,
      ),
    ),
    this._google = const GoogleAccountProvider(),
    this._clock = DateTime.now,
  ]);

  static const sessionLifetime = Duration(seconds: 604800);
  static const minimumPasswordLength = 8;
  final DateTime Function() _clock;
  bool get googleAvailable => _google.available;

  Duration remaining(LocalAccount account) {
    final created = account.sessionCreatedAt;
    final now = _clock().toUtc();
    if (created == null || now.isBefore(created)) return Duration.zero;
    final left = account.sessionExpiresAt!.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  static const _storageKey = 'breathcare.local_accounts.v1';
  static Future<void>? _pending;
  final FlutterSecureStorage _storage;
  final GoogleAccountProvider _google;

  Future<LocalAccount?> restoreSession() async => (await readSession()).account;

  /// Phiên cũ thiếu thời điểm đăng nhập không được cấp thêm bảy ngày.
  Future<({LocalAccount? account, bool expired})> readSession() =>
      _serialize(() async {
        final data = await _read();
        if (data['session'] == null) return (account: null, expired: false);
        final key = data['session'];
        final created = data['sessionCreatedAt'];
        final expires = data['sessionExpiresAt'];
        final now = _clock().millisecondsSinceEpoch;
        final record = _accounts(data)[key];
        if (key is String &&
            created is int &&
            expires is int &&
            created > 0 &&
            created <= now &&
            now < expires &&
            expires == created + sessionLifetime.inMilliseconds &&
            record is Map<String, dynamic>) {
          return (account: _account(record, created), expired: false);
        }
        await _clearSession(data);
        return (account: null, expired: true);
      });

  Future<LocalAccount> _startSession(
    Map<String, dynamic> data,
    String key,
    Map<String, dynamic> record,
  ) async {
    final created = _clock().millisecondsSinceEpoch;
    data['session'] = key;
    data['sessionCreatedAt'] = created;
    data['sessionExpiresAt'] = created + sessionLifetime.inMilliseconds;
    await _write(data);
    return _account(record, created);
  }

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
        !BirthDate.valid(profile.birthDate) ||
        !const {'male', 'female'}.contains(profile.gender) ||
        (await VietnamAddresses.load()).match(address) == null) {
      throw const LocalAccountException(
        'Vui lòng điền đầy đủ thông tin cá nhân.',
      );
    }
    final login = AccountContact.forRegistration(contact);
    if (login == null) {
      throw const LocalAccountException(
        'Nhập số điện thoại hoặc email hợp lệ.',
      );
    }
    if (password.length < minimumPasswordLength ||
        passwordConfirmation != password) {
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
        duplicateContact: true,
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
        birthDate: profile.birthDate,
        gender: profile.gender,
        occupation: occupation,
        address: address,
      ).toJson(),
      'salt': base64Encode(salt),
      'hash': base64Encode(hash),
    };
    accounts[key] = record;
    return _startSession(data, key, record);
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

    return _startSession(data, key, record);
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
      return _startSession(data, key, record);
    });
  }

  Future<void> signOut() =>
      _serialize(() async => _clearSession(await _read()));

  Future<void> _clearSession(Map<String, dynamic> data) async {
    data.remove('session');
    data.remove('sessionCreatedAt');
    data.remove('sessionExpiresAt');
    await _write(data);
  }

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

  LocalAccount _account(Map<String, dynamic> record, int created) =>
      LocalAccount(
        sessionCreatedAt: DateTime.fromMillisecondsSinceEpoch(
          created,
          isUtc: true,
        ),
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
  Future<T> _serialize<T>(Future<T> Function() operation) async {
    final previous = _pending;
    final done = Completer<void>();
    _pending = done.future;
    try {
      if (previous != null) await previous;
      return await operation();
    } finally {
      if (identical(_pending, done.future)) _pending = null;
      done.complete();
    }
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
