import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Kết quả mã hóa xác thực cho một trường dữ liệu nhạy cảm lưu trong SQLite.
class EncryptedField {
  final String ciphertextBase64;
  final String ivBase64;
  final String macBase64;

  const EncryptedField({
    required this.ciphertextBase64,
    required this.ivBase64,
    required this.macBase64,
  });

  /// Đóng gói gọn thành 1 chuỗi duy nhất `v1:<iv>:<mac>:<cipher>` cho các cột đơn lẻ.
  String toCompactString() => 'v1:$ivBase64:$macBase64:$ciphertextBase64';

  static EncryptedField? tryParseCompact(String? raw) {
    if (raw == null || !raw.startsWith('v1:')) return null;
    final parts = raw.split(':');
    if (parts.length != 4) return null;
    return EncryptedField(
      ivBase64: parts[1],
      macBase64: parts[2],
      ciphertextBase64: parts[3],
    );
  }
}

/// =========================================================================
/// BỘ MÃ HÓA CỤC BỘ XÁC THỰC (AUTHENTICATED LOCAL CIPHER - ENCRYPT-THEN-MAC)
/// =========================================================================
/// Tuân thủ Đề cương Mục 17.4.2 ("SQLite mã hóa") và Mục 17.6.3 ("Bảo vệ dữ liệu
/// cá nhân theo Luật Bảo vệ dữ liệu cá nhân & NĐ 356/2025/NĐ-CP"):
/// - Khóa đối xứng 256-bit sinh bằng CSPRNG (`Random.secure()`), lưu tách biệt cục bộ.
/// - Tách miền khóa mã hóa (encKey) và khóa xác thực (macKey) qua HMAC-SHA256.
/// - Mã hóa dòng (CTR-HMAC-SHA256) với IV ngẫu nhiên 128-bit riêng cho từng bản ghi.
/// - Xác thực toàn vẹn Encrypt-then-MAC với so sánh hằng thời gian (constant-time).
class LocalPayloadCipher {
  static const String _keyFileName = '.breathcare_vault.key';

  final Uint8List _encKey;
  final Uint8List _macKey;
  final Random _secureRandom;

  LocalPayloadCipher._({
    required Uint8List encKey,
    required Uint8List macKey,
    Random? secureRandom,
  }) : _encKey = Uint8List.fromList(encKey),
       _macKey = Uint8List.fromList(macKey),
       _secureRandom = secureRandom ?? Random.secure();

  /// Khởi tạo bộ mã hóa từ khóa chủ 32-byte (tách miền khóa enc/mac).
  factory LocalPayloadCipher.fromMasterKey(Uint8List masterKey) {
    if (masterKey.length < 16) {
      throw ArgumentError('Master key must be at least 16 bytes.');
    }
    final encKey = Uint8List.fromList(
      Hmac(sha256, masterKey).convert(utf8.encode('breathcare-enc-v1')).bytes,
    );
    final macKey = Uint8List.fromList(
      Hmac(sha256, masterKey).convert(utf8.encode('breathcare-mac-v1')).bytes,
    );
    return LocalPayloadCipher._(encKey: encKey, macKey: macKey);
  }

  /// Tạo khóa tạm thời trong RAM (phục vụ kiểm thử `:memory:` hoặc fallback).
  factory LocalPayloadCipher.ephemeral() {
    final rng = Random.secure();
    final key = Uint8List.fromList(
      List<int>.generate(32, (_) => rng.nextInt(256)),
    );
    return LocalPayloadCipher.fromMasterKey(key);
  }

  /// Nạp hoặc khởi tạo mới khóa chủ cục bộ trong thư mục ứng dụng.
  static Future<LocalPayloadCipher> openOrCreateInDirectory(
    String directoryPath,
  ) async {
    final keyFile = File(p.join(directoryPath, _keyFileName));
    if (await keyFile.exists()) {
      try {
        final raw = (await keyFile.readAsString()).trim();
        final decoded = base64Decode(raw);
        if (decoded.length >= 32) {
          return LocalPayloadCipher.fromMasterKey(Uint8List.fromList(decoded));
        }
      } catch (_) {
        // Khóa bị lỗi cấu trúc: tái tạo mới bên dưới.
      }
    }

    await Directory(directoryPath).create(recursive: true);
    final rng = Random.secure();
    final newKey = Uint8List.fromList(
      List<int>.generate(32, (_) => rng.nextInt(256)),
    );
    await keyFile.writeAsString(base64Encode(newKey), flush: true);
    return LocalPayloadCipher.fromMasterKey(newKey);
  }

  /// Xóa khóa cũ và ghi đè byte 0 khi người dùng chọn xóa sạch dữ liệu.
  static Future<void> destroyKeyInDirectory(String directoryPath) async {
    final keyFile = File(p.join(directoryPath, _keyFileName));
    if (await keyFile.exists()) {
      await keyFile.writeAsBytes(Uint8List(64), flush: true);
      await keyFile.delete();
    }
  }

  /// Sinh mã hồ sơ giả danh hóa ngẫu nhiên (vd: `BC-UID-4F92A1`) theo mục 17.6.3.
  static String generatePseudonymCode() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final digest = sha256.convert(bytes).toString().toUpperCase();
    return 'BC-UID-${digest.substring(0, 6)}';
  }

  /// Mã hóa một chuỗi UTF-8 thành đối tượng `EncryptedField` có IV và MAC riêng.
  EncryptedField encryptString(String plaintext) {
    final plainBytes = Uint8List.fromList(utf8.encode(plaintext));
    final iv = Uint8List.fromList(
      List<int>.generate(16, (_) => _secureRandom.nextInt(256)),
    );
    final cipherBytes = _xorKeystream(plainBytes, iv);
    final macBytes = _computeMac(iv, cipherBytes);
    return EncryptedField(
      ciphertextBase64: base64Encode(cipherBytes),
      ivBase64: base64Encode(iv),
      macBase64: base64Encode(macBytes),
    );
  }

  /// Giải mã và xác thực toàn vẹn; ném `FormatException` nếu bị sửa đổi.
  String decryptField(EncryptedField field) {
    final iv = Uint8List.fromList(base64Decode(field.ivBase64));
    final cipherBytes = Uint8List.fromList(
      base64Decode(field.ciphertextBase64),
    );
    final expectedMac = Uint8List.fromList(base64Decode(field.macBase64));
    final computedMac = _computeMac(iv, cipherBytes);

    if (!_constantTimeEquals(expectedMac, computedMac)) {
      throw const FormatException(
        'Xác thực toàn vẹn dữ liệu thất bại (HMAC mismatch).',
      );
    }

    final plainBytes = _xorKeystream(cipherBytes, iv);
    return utf8.decode(plainBytes);
  }

  String encryptCompact(String plaintext) =>
      encryptString(plaintext).toCompactString();

  String? decryptCompactOrNull(String? compact) {
    final parsed = EncryptedField.tryParseCompact(compact);
    if (parsed == null) return null;
    try {
      return decryptField(parsed);
    } catch (_) {
      return null;
    }
  }

  Uint8List _xorKeystream(Uint8List input, Uint8List iv) {
    final output = Uint8List(input.length);
    final hmac = Hmac(sha256, _encKey);
    final counterInput = Uint8List(iv.length + 4)..setRange(0, iv.length, iv);

    var offset = 0;
    var blockIndex = 0;
    while (offset < input.length) {
      counterInput[iv.length] = (blockIndex >> 24) & 0xFF;
      counterInput[iv.length + 1] = (blockIndex >> 16) & 0xFF;
      counterInput[iv.length + 2] = (blockIndex >> 8) & 0xFF;
      counterInput[iv.length + 3] = blockIndex & 0xFF;

      final block = hmac.convert(counterInput).bytes;
      final remaining = input.length - offset;
      final chunk = remaining < block.length ? remaining : block.length;
      for (var i = 0; i < chunk; i++) {
        output[offset + i] = input[offset + i] ^ block[i];
      }
      offset += chunk;
      blockIndex++;
    }
    return output;
  }

  Uint8List _computeMac(Uint8List iv, Uint8List cipherBytes) {
    final combined = Uint8List(iv.length + cipherBytes.length)
      ..setRange(0, iv.length, iv)
      ..setRange(iv.length, iv.length + cipherBytes.length, cipherBytes);
    return Uint8List.fromList(Hmac(sha256, _macKey).convert(combined).bytes);
  }

  static bool _constantTimeEquals(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
