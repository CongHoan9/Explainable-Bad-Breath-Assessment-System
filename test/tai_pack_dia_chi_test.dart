import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobileapp/data/dia_chi_viet_nam.dart';
import 'package:path/path.dart' as p;

/// Tải thật qua HttpClient để đo chính xác số lần gọi mạng trong bài test.
Future<Uint8List> _realFetch(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.getUrl(uri);
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('HTTP ${response.statusCode}', uri: uri);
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

void main() {
  late Directory cacheDir;
  late File cacheFile;
  late Map<String, dynamic> ref;

  setUpAll(() {
    ref = jsonDecode(File('assets/dia_chi_viet_nam.json').readAsStringSync())
        as Map<String, dynamic>;
  });

  setUp(() {
    cacheDir = Directory.systemTemp.createTempSync('breathcare_pack_live_');
    cacheFile = File(
      p.join(cacheDir.path, 'address_pack', 'dia_chi_viet_nam.json'),
    );
  });

  tearDown(() {
    VietnamAddresses.resetForTesting();
    if (cacheDir.existsSync()) cacheDir.deleteSync(recursive: true);
  });

  void expectMatchesRef1To1(VietnamAddresses book) {
    final refDistricts = ref['districts'] as Map<String, dynamic>;
    final refCurrent = ref['current'] as Map<String, dynamic>;

    expect(book.provinces(true), refDistricts.keys.toList());
    expect(book.provinces(false), refCurrent.keys.toList());

    for (final entry in refDistricts.entries) {
      final province = entry.key;
      final districts = entry.value as Map<String, dynamic>;
      expect(book.districts(province), districts.keys.toList());
      for (final dEntry in districts.entries) {
        expect(
          book.wards(province, dEntry.key),
          (dEntry.value as List).cast<String>(),
        );
      }
    }
    for (final entry in refCurrent.entries) {
      expect(
        book.wards(entry.key, null),
        (entry.value as List).cast<String>(),
      );
    }
  }

  test(
    'Tải thật từ nguồn VN đúng 1 lần, khớp 1:1, và tái sử dụng cache RAM/đĩa',
    () async {
      final requestedUrls = <String>[];
      Future<Uint8List> countingFetch(Uri uri) {
        requestedUrls.add(uri.toString());
        return _realFetch(uri);
      }

      // 1. Lần mở đầu tiên: prefetch() + nhiều load() song song chỉ tải 1 lần mỗi nguồn.
      VietnamAddresses.configure(
        cacheDirectory: () async => cacheDir,
        fetcher: countingFetch,
      );
      await Future.wait([
        VietnamAddresses.prefetch(),
        VietnamAddresses.load(),
        VietnamAddresses.load(),
      ]);
      final firstLoad = await VietnamAddresses.load();

      expect(requestedUrls.length, 2);
      expect(
        requestedUrls.toSet(),
        {
          VietnamAddresses.defaultLegacyPackUrl,
          VietnamAddresses.defaultCurrentPackUrl,
        },
      );
      expect(await cacheFile.exists(), isTrue);
      expectMatchesRef1To1(firstLoad);

      // 2. Gọi lại trong cùng phiên (cache RAM): 0 request mới.
      final ramReused = await VietnamAddresses.load();
      expect(identical(ramReused, firstLoad), isTrue);
      expect(requestedUrls.length, 2);

      // 3. Mô phỏng tắt app mở lại (xóa RAM cache, giữ nguyên file đĩa): 0 request mới.
      VietnamAddresses.configure(
        cacheDirectory: () async => cacheDir,
        fetcher: countingFetch,
      );
      final diskReused = await VietnamAddresses.load();
      expect(requestedUrls.length, 2);
      expectMatchesRef1To1(diskReused);

      // 4. Cache đĩa hỏng: tự xóa, tải lại đúng 1 lần (2 request) rồi dùng tiếp.
      await cacheFile.writeAsString('{corrupt-json');
      VietnamAddresses.configure(
        cacheDirectory: () async => cacheDir,
        fetcher: countingFetch,
      );
      final recovered = await VietnamAddresses.load();
      expect(requestedUrls.length, 4);
      expectMatchesRef1To1(recovered);

      // Sau khi khôi phục, mở lại tiếp tục dùng cache đĩa: không tải thêm.
      VietnamAddresses.configure(
        cacheDirectory: () async => cacheDir,
        fetcher: countingFetch,
      );
      final reusedAgain = await VietnamAddresses.load();
      expect(requestedUrls.length, 4);
      expectMatchesRef1To1(reusedAgain);
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
