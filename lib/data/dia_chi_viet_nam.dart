import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Danh mục địa chỉ hai cấp và ba cấp là hai cây độc lập,
/// được tải trực tiếp từ nguồn dữ liệu hành chính Việt Nam công khai khi khởi động
/// và lưu cache cục bộ (không bundle trong APK, không lấy từ repo của app).
class VietnamAddresses {
  VietnamAddresses._(this._districts, this._current);

  /// Nguồn 3 cấp cũ (63 tỉnh/thành, 696 quận/huyện, 10.035 xã/phường, 5 huyện đảo).
  static const String defaultLegacyPackUrl =
      'https://raw.githubusercontent.com/thanglequoc/vietnamese-provinces-database/v2.4.0/json/vn_only_simplified_json_generated_data_vn_units_minified.json';

  /// Nguồn 2 cấp hiện hành (34 tỉnh/thành, 3.321 xã/phường).
  static const String defaultCurrentPackUrl =
      'https://raw.githubusercontent.com/thanglequoc/vietnamese-provinces-database/v5.2.0/json/vn_only_simplified_json_generated_data_vn_units_minified.json';

  static const String _cacheFolder = 'address_pack';
  static const String _cacheFileName = 'dia_chi_viet_nam.json';

  final Map<String, dynamic> _districts;
  final Map<String, dynamic> _current;

  static VietnamAddresses? _cache;
  static Future<VietnamAddresses>? _inFlight;
  static String _legacyPackUrl = defaultLegacyPackUrl;
  static String _currentPackUrl = defaultCurrentPackUrl;
  static Future<Uint8List> Function(Uri uri)? _fetcher;
  static Future<Directory> Function()? _cacheDirectory;

  /// Ghi đè cấu hình nguồn tải / thư mục cache (dùng cho proxy riêng hoặc test).
  static void configure({
    String? legacyPackUrl,
    String? currentPackUrl,
    Future<Uint8List> Function(Uri uri)? fetcher,
    Future<Directory> Function()? cacheDirectory,
  }) {
    if (legacyPackUrl != null) _legacyPackUrl = legacyPackUrl;
    if (currentPackUrl != null) _currentPackUrl = currentPackUrl;
    if (fetcher != null) _fetcher = fetcher;
    if (cacheDirectory != null) _cacheDirectory = cacheDirectory;
    _cache = null;
    _inFlight = null;
  }

  /// Đặt lại bộ nhớ đệm và cấu hình về mặc định.
  @visibleForTesting
  static void resetForTesting() {
    _legacyPackUrl = defaultLegacyPackUrl;
    _currentPackUrl = defaultCurrentPackUrl;
    _fetcher = null;
    _cacheDirectory = null;
    _cache = null;
    _inFlight = null;
  }

  /// Kích hoạt tải pack ngầm khi mở ứng dụng; không ném lỗi khi mất mạng.
  static Future<void> prefetch() async {
    try {
      await load();
    } catch (_) {
      // Sẽ thử tải lại khi người dùng mở màn hình chọn địa chỉ.
    }
  }

  /// Trả về danh mục địa chỉ từ RAM -> cache đĩa -> tải mới từ nguồn công khai.
  static Future<VietnamAddresses> load() {
    final cached = _cache;
    if (cached != null) return Future.value(cached);
    final running = _inFlight;
    if (running != null) return running;

    final future = _resolvePack();
    _inFlight = future;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
  }

  static Future<File?> _resolveCacheFile() async {
    try {
      final dir = await (_cacheDirectory?.call() ??
          getApplicationSupportDirectory());
      return File(p.join(dir.path, _cacheFolder, _cacheFileName));
    } catch (_) {
      return null;
    }
  }

  static Future<VietnamAddresses> _resolvePack() async {
    final file = await _resolveCacheFile();
    if (file != null && await file.exists()) {
      try {
        final bytes = await file.readAsBytes();
        return _cache = _parseCachedPack(bytes);
      } on FormatException {
        // Cache hỏng thì xóa để tải lại bản sạch.
        await file.delete().catchError((_) => file);
      }
    }

    final fetch = _fetcher ?? _download;
    final results = await Future.wait([
      fetch(Uri.parse(_legacyPackUrl)),
      fetch(Uri.parse(_currentPackUrl)),
    ]);

    final districts = _parseLegacy(results[0]);
    final current = _parseCurrent(results[1]);
    final parsed = VietnamAddresses._(districts, current);

    if (file != null) {
      try {
        final packed = utf8.encode(
          jsonEncode({
            'versions': const {'districts': 'v2.4.0', 'current': 'v5.2.0'},
            'districts': districts,
            'current': current,
          }),
        );
        await file.parent.create(recursive: true);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsBytes(packed, flush: true);
        await tmp.rename(file.path);
      } catch (_) {
        // Không ghi được cache vẫn dùng bản vừa tải trong RAM.
      }
    }

    return _cache = parsed;
  }

  static Future<Uint8List> _download(Uri uri) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Không tải được gói địa chỉ (HTTP ${response.statusCode})',
          uri: uri,
        );
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      return builder.takeBytes();
    } finally {
      client.close(force: true);
    }
  }

  /// Giải mã schema nguồn v2.4.0 (3 cấp: Province -> District -> Ward) giữ nguyên 1:1.
  static Map<String, dynamic> _parseLegacy(Uint8List bytes) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! List || decoded.isEmpty) {
      throw const FormatException('Dữ liệu địa chỉ 3 cấp không hợp lệ.');
    }
    final districts = <String, dynamic>{};
    for (final province in decoded) {
      if (province is! Map<String, dynamic>) {
        throw const FormatException('Bản ghi tỉnh/thành 3 cấp không hợp lệ.');
      }
      final provinceName = province['FullName'];
      final districtList = province['District'];
      if (provinceName is! String || provinceName.isEmpty) {
        throw const FormatException('Thiếu FullName tỉnh/thành 3 cấp.');
      }
      final districtMap = <String, dynamic>{};
      if (districtList is List) {
        for (final district in districtList) {
          if (district is! Map<String, dynamic>) {
            throw FormatException('Bản ghi quận/huyện lỗi: $provinceName');
          }
          final districtName = district['FullName'];
          final wardList = district['Ward'];
          if (districtName is! String || districtName.isEmpty) {
            throw FormatException('Thiếu FullName quận/huyện: $provinceName');
          }
          final wards = <String>[];
          if (wardList is List) {
            for (final ward in wardList) {
              final wardName = ward is Map<String, dynamic>
                  ? ward['FullName']
                  : null;
              if (wardName is! String || wardName.isEmpty) {
                throw FormatException(
                  'Thiếu FullName xã/phường: $provinceName / $districtName',
                );
              }
              wards.add(wardName);
            }
          }
          districtMap[districtName] = wards;
        }
      }
      districts[provinceName] = districtMap;
    }
    return districts;
  }

  /// Giải mã schema nguồn v5.2.0 (2 cấp: Province -> Wards) giữ nguyên 1:1.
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
          final wardName =
              ward is Map<String, dynamic> ? ward['FullName'] : null;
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

  /// Giải mã và kiểm tra file cache nội bộ đã được lưu trên đĩa.
  static VietnamAddresses _parseCachedPack(Uint8List bytes) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Cache địa chỉ không phải đối tượng JSON.');
    }
    final districts = decoded['districts'];
    final current = decoded['current'];
    if (districts is! Map<String, dynamic> || districts.isEmpty) {
      throw const FormatException('Thiếu dữ liệu địa chỉ 3 cấp (districts).');
    }
    if (current is! Map<String, dynamic> || current.isEmpty) {
      throw const FormatException('Thiếu dữ liệu địa chỉ 2 cấp (current).');
    }
    for (final entry in districts.entries) {
      final districtMap = entry.value;
      if (districtMap is! Map<String, dynamic>) {
        throw FormatException('Dữ liệu quận/huyện không hợp lệ: ${entry.key}');
      }
      for (final wardEntry in districtMap.entries) {
        final list = wardEntry.value;
        if (list is! List || list.any((item) => item is! String)) {
          throw FormatException(
            'Dữ liệu xã/phường không hợp lệ: ${entry.key} / ${wardEntry.key}',
          );
        }
      }
    }
    for (final entry in current.entries) {
      final list = entry.value;
      if (list is! List || list.any((item) => item is! String)) {
        throw FormatException('Dữ liệu xã/phường không hợp lệ: ${entry.key}');
      }
    }
    return VietnamAddresses._(districts, current);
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
