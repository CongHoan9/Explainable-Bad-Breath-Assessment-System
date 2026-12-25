import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Luôn có danh mục 3 cấp cũ và 2 cấp hiện hành, kể cả lần mở đầu tiên.
class VietnamAddresses {
  VietnamAddresses._(this._districts, this._current, this._version);

  static const _repo = 'thanglequoc/vietnamese-provinces-database';
  static const _latest = 'https://api.github.com/repos/$_repo/releases/latest';
  static const _filename = 'dia_chi_viet_nam.json';
  static final _tag = RegExp(r'^v[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}$');

  final Map<String, dynamic> _districts;
  final Map<String, dynamic> _current;
  final String _version;

  static Future<VietnamAddresses>? _session;
  static Future<void>? _update;
  static Future<Uint8List> Function(Uri) _fetch = _download;
  static Future<Directory> Function() _directory =
      getApplicationSupportDirectory;

  @visibleForTesting
  static void configure({
    required Future<Directory> Function() cacheDirectory,
    required Future<Uint8List> Function(Uri) fetcher,
  }) {
    _directory = cacheDirectory;
    _fetch = fetcher;
    _session = null;
    _update = null;
  }

  @visibleForTesting
  static void resetForTesting() => configure(
    cacheDirectory: getApplicationSupportDirectory,
    fetcher: _download,
  );

  /// Giữ nguyên danh mục trong phiên để địa chỉ đang nhập vẫn hợp lệ khi lưu.
  static Future<VietnamAddresses> load() => _session ??= _loadLocal();

  static Future<File> _cacheFile() async =>
      File(p.join((await _directory()).path, 'address_pack', _filename));

  static Future<VietnamAddresses> _loadLocal() async {
    try {
      final bytes = await rootBundle.load('assets/$_filename');
      final data = jsonDecode(
        utf8.decode(Uint8List.sublistView(bytes)),
      ) as Map<String, dynamic>;
      final bundled = VietnamAddresses._(
        data['districts'],
        data['current'],
        data['versions']['current'],
      );
      try {
        final file = await _cacheFile();
        if (await file.exists()) {
          final cached = jsonDecode(await file.readAsString());
          if (cached is Map<String, dynamic> && cached['versions'] is Map) {
            final version = cached['versions']['current'];
            final current = cached['current'];
            if (_newer(version, bundled._version) &&
                current is Map<String, dynamic> &&
                bundled._validCurrent(current)) {
              return VietnamAddresses._(bundled._districts, current, version);
            }
          }
        }
      } on Exception {
        // Thiếu thư mục, lỗi đọc hoặc cache hỏng đều dùng dữ liệu đi kèm.
      }
      return bundled;
    } catch (_) {
      _session = null;
      rethrow;
    }
  }

  static bool _newer(Object? candidate, String current) {
    if (candidate is! String || !_tag.hasMatch(candidate)) return false;
    final next = candidate.substring(1).split('.');
    final old = current.substring(1).split('.');
    for (var i = 0; i < 3; i++) {
      final delta = int.parse(next[i]) - int.parse(old[i]);
      if (delta != 0) return delta > 0;
    }
    return false;
  }

  /// Chỉ kiểm tra một lần khi khởi động. Không chặn đăng ký hoặc sửa hồ sơ.
  static Future<void> prefetch() => _update ??= _checkForUpdate();

  static Future<void> _checkForUpdate() async {
    try {
      final local = await load();
      final file = await _cacheFile();
      final release = jsonDecode(utf8.decode(await _fetch(Uri.parse(_latest))));
      if (release is! Map<String, dynamic>) return;
      final tag = release['tag_name'];
      if (!_newer(tag, local._version)) return;
      final uri = Uri.parse(
        'https://raw.githubusercontent.com/$_repo/$tag/json/'
        'vn_only_simplified_json_generated_data_vn_units_minified.json',
      );
      final current = _parseCurrent(await _fetch(uri));
      if (!local._validCurrent(current)) return;
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
        jsonEncode({
          'versions': {'current': tag},
          'current': current,
        }),
        flush: true,
      );
      await tmp.rename(file.path);
    } on Exception {
      // Mất mạng, nguồn đổi định dạng hoặc không ghi được: giữ bản đang dùng.
    }
  }

  // Tránh thay thế danh mục bằng một gói rỗng, thiếu tỉnh hoặc thiếu xã.
  bool _validCurrent(Map<String, dynamic> current) {
    if (current.length != _current.length) return false;
    for (final entry in current.entries) {
      final wards = entry.value;
      if (entry.key.trim().isEmpty ||
          wards is! List ||
          wards.isEmpty ||
          wards.any((w) => w is! String || w.trim().isEmpty) ||
          wards.toSet().length != wards.length) {
        return false;
      }
    }
    return true;
  }

  static Future<Uint8List> _download(Uri uri) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(uri);
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Không tải được gói địa chỉ (HTTP ${response.statusCode})',
          uri: uri,
        );
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 15))) {
        if (builder.length + chunk.length > 5 * 1024 * 1024) {
          throw const FormatException('Gói địa chỉ quá lớn.');
        }
        builder.add(chunk);
      }
      return builder.takeBytes();
    } finally {
      client.close(force: true);
    }
  }

  static Map<String, dynamic> _parseCurrent(Uint8List bytes) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! List || decoded.isEmpty) {
      throw const FormatException('Dữ liệu địa chỉ 2 cấp không hợp lệ.');
    }
    final current = <String, dynamic>{};
    for (final province in decoded) {
      if (province is! Map<String, dynamic>) {
        throw const FormatException('Bản ghi tỉnh/thành 2 cấp không hợp lệ.');
      }
      final provinceName = province['FullName'];
      final wardList = province['Wards'] ?? province['Ward'];
      if (provinceName is! String || provinceName.isEmpty) {
        throw const FormatException('Thiếu FullName tỉnh/thành 2 cấp.');
      }
      final wards = <String>[];
      if (wardList is List) {
        for (final ward in wardList) {
          final wardName = ward is Map<String, dynamic>
              ? ward['FullName']
              : null;
          if (wardName is! String || wardName.isEmpty) {
            throw FormatException('Thiếu FullName xã/phường: $provinceName');
          }
          wards.add(wardName);
        }
      }
      current[provinceName] = wards;
    }
    return current;
  }

  List<String> provinces(bool legacy) =>
      (legacy ? _districts : _current).keys.toList();

  List<String> districts(String province) =>
      (_districts[province] as Map<String, dynamic>?)?.keys.toList() ??
      const [];

  List<String> wards(String province, String? district) {
    final values = district == null
        ? _current[province]
        : _districts[province]?[district];
    return (values as List?)?.cast<String>() ?? const [];
  }

  // Đọc từ cuối để giữ cả số nhà và tên đường có dấu phẩy.
  AddressSelection? match(String address) {
    final parts = address.split(', ');
    if (parts.length < 2) return null;
    final province = parts.removeLast();
    final district = districts(province).contains(parts.last)
        ? parts.removeLast()
        : null;
    final choices = wards(province, district);
    String? ward;
    if (choices.isNotEmpty) {
      if (parts.isEmpty || !choices.contains(parts.last)) return null;
      ward = parts.removeLast();
    } else if (district == null) {
      return null;
    }
    return AddressSelection(
      province: province,
      district: district,
      ward: ward,
      detail: parts.join(', '),
    );
  }
}

class AddressSelection {
  const AddressSelection({
    required this.province,
    this.district,
    this.ward,
    this.detail = '',
  });
  final String province;
  final String? district;
  final String? ward;
  final String detail;

  String get formatted => [
    if (detail.trim().isNotEmpty) detail.trim(),
    ?ward,
    ?district,
    province,
  ].join(', ');
}
