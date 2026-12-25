import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileapp/data/dia_chi_viet_nam.dart';
import 'package:path/path.dart' as p;

/// Chỉ gọi mạng trong bài đối chiếu nguồn bật bằng LIVE_ADDRESS_TEST.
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
  WidgetsFlutterBinding.ensureInitialized();
  late Directory cacheDir;
  late File cacheFile;
  late Map<String, dynamic> ref;

  setUpAll(() {
    ref = jsonDecode(
      File('assets/dia_chi_viet_nam.json').readAsStringSync(),
    ) as Map<String, dynamic>;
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
      expect(book.wards(entry.key, null), (entry.value as List).cast<String>());
    }
  }

  Uint8List encode(Object data) =>
      Uint8List.fromList(utf8.encode(jsonEncode(data)));

  void startSession(Future<Uint8List> Function(Uri) fetch) {
    VietnamAddresses.configure(
      cacheDirectory: () async => cacheDir,
      fetcher: fetch,
    );
  }

  test('Lần đầu không có mạng vẫn có đủ hai danh mục', () async {
    var calls = 0;
    startSession((_) async {
      calls++;
      throw const SocketException('Offline');
    });
    await Future.wait([
      VietnamAddresses.prefetch(),
      VietnamAddresses.prefetch(),
    ]);
    final local = await VietnamAddresses.load();
    expectMatchesRef1To1(local);
    expect(calls, 1);
    expect(cacheFile.existsSync(), isFalse);
    expect(await VietnamAddresses.load(), same(local));
  });

  test(
    'Mạng chậm không chặn biểu mẫu, chỉ dùng bản mới từ lần mở sau',
    () async {
      final reply = Completer<Uint8List>();
      final calls = <Uri>[];
      final current = ref['current'] as Map<String, dynamic>;
      final province = current.keys.first;
      final updated = [
        for (final entry in current.entries)
          {
            'FullName': entry.key,
            'Wards': [
              for (final name in entry.value as List) {'FullName': name},
              if (entry.key == province) {'FullName': 'Phường kiểm thử'},
            ],
          },
      ];
      startSession((uri) async {
        calls.add(uri);
        if (uri.host == 'api.github.com') return reply.future;
        return encode(updated);
      });
      final checking = VietnamAddresses.prefetch();
      final book = await VietnamAddresses.load().timeout(
        const Duration(seconds: 5),
      );
      expectMatchesRef1To1(book);
      reply.complete(encode({'tag_name': 'v5.10.0'}));
      await checking;
      expect(calls.length, 2);
      expect(calls.last.host, 'raw.githubusercontent.com');
      expect(calls.last.pathSegments, contains('v5.10.0'));
      expect(await VietnamAddresses.load(), same(book));
      expect(cacheFile.existsSync(), isTrue);

      startSession((_) async => throw const SocketException('Offline'));
      final saved = await VietnamAddresses.load();
      expect(saved.wards(province, null), contains('Phường kiểm thử'));
      expect(saved.provinces(true), book.provinces(true));
      await VietnamAddresses.prefetch();
      expect(await VietnamAddresses.load(), same(saved));

      final cacheBefore = await cacheFile.readAsString();
      for (final tag in ['v5.2.0', 'v5.10.0', 'v5.11.0-beta', 'v5.11.0']) {
        var requests = 0;
        startSession((uri) async {
          requests++;
          if (uri.host == 'api.github.com') return encode({'tag_name': tag});
          return encode(updated.skip(1).toList());
        });
        await VietnamAddresses.prefetch();
        expect(requests, tag == 'v5.11.0' ? 2 : 1);
        expect(await cacheFile.readAsString(), cacheBefore);
      }
    },
  );

  test('Cache lỗi hoặc cũ và bản tải hỏng đều giữ dữ liệu đi kèm', () async {
    await cacheFile.parent.create(recursive: true);
    for (final value in [
      '{corrupt-json',
      jsonEncode({
        'versions': {'current': 'v5.3.0'},
        'current': {'X': []},
      }),
      jsonEncode({
        'versions': {'current': 'v5.1.0'},
        'current': ref['current'],
      }),
    ]) {
      await cacheFile.writeAsString(value);
      startSession(
        (uri) async => uri.host == 'api.github.com'
            ? encode({'tag_name': 'v5.3.0'})
            : encode([]),
      );
      await VietnamAddresses.prefetch();
      expectMatchesRef1To1(await VietnamAddresses.load());
      expect(await cacheFile.readAsString(), value);
    }
  });

  test('Kiểm tra nguồn thực và đối chiếu bản 2 cấp đi kèm', () async {
    final latest = Uri.parse(
      'https://api.github.com/repos/thanglequoc/vietnamese-provinces-database/releases/latest',
    );
    final release = jsonDecode(utf8.decode(await _realFetch(latest)));
    expect(release['tag_name'], matches(RegExp(r'^v\d+\.\d+\.\d+$')));
    final tag = ref['versions']['current'];
    final uri = Uri.parse(
      'https://raw.githubusercontent.com/thanglequoc/vietnamese-provinces-database/$tag/json/vn_only_simplified_json_generated_data_vn_units_minified.json',
    );
    final provinces = jsonDecode(utf8.decode(await _realFetch(uri))) as List;
    final current = {
      for (final province in provinces)
        province['FullName']: [
          for (final ward in province['Wards'] ?? province['Ward'])
            ward['FullName'],
        ],
    };
    expect(current, ref['current']);
  }, skip: !const bool.fromEnvironment('LIVE_ADDRESS_TEST'));
}
