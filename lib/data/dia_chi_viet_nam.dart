import 'dart:convert';

import 'package:flutter/services.dart';

/// Danh mục địa chỉ hai cấp và ba cấp là hai cây độc lập.
class VietnamAddresses {
  VietnamAddresses._(this._districts, this._current);
  final Map<String, dynamic> _districts;
  final Map<String, dynamic> _current;
  static VietnamAddresses? _cache;

  static Future<VietnamAddresses> load() async {
    if (_cache != null) return _cache!;
    final bytes = await rootBundle.load('assets/dia_chi_viet_nam.json');
    final data = jsonDecode(
      utf8.decode(Uint8List.sublistView(bytes)),
    ) as Map<String, dynamic>;
    return _cache = VietnamAddresses._(data['districts'], data['current']);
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
