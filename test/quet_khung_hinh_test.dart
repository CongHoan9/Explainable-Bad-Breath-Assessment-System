import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobileapp/engine/vision/kieu_du_lieu_thi_giac.dart';
import 'package:mobileapp/engine/vision/quet_luoi_truc_tiep.dart';

void main() {
  const detection = Detection(
    box: PixelBox(left: 50, top: 60, right: 190, bottom: 260),
    confidence: .95,
  );
  final pixels = Int32List(240 * 320);
  for (var i = 0; i < pixels.length; i++) {
    pixels[i] = ((i ~/ 240) + i).isEven ? 0xff884848 : 0xffcc8888;
  }
  final sharp = RgbImage(width: 240, height: 320, pixels: pixels);
  final blurry = RgbImage(
    width: 240,
    height: 320,
    pixels: Int32List(240 * 320)..fillRange(0, 240 * 320, 0xff884848),
  );
  final calls = <String>[];
  late LiveTongueScanner scanner;
  late Duration now;
  late bool current;
  late Detection? surface;
  late Duration confirmationTime;

  setUp(() {
    calls.clear();
    current = true;
    surface = detection;
    confirmationTime = Duration.zero;
    scanner = LiveTongueScanner(
      elapsed: () => now,
      detect: (image, {preferred}) async {
        calls.add('YOLO');
        expect(preferred!(detection), isTrue);
        return detection;
      },
      confirm: (image, box) async {
        calls.add('U-Net');
        now += confirmationTime;
        return surface;
      },
    );
  });

  Future<LiveScanResult?> scan(int ms, {RgbImage? image}) {
    now = Duration(milliseconds: ms);
    return scanner.scan(
      image ?? sharp,
      viewport: const Size(240, 320),
      mirror: false,
      received: now,
      started: now,
      isCurrent: () => current,
    );
  }

  test('Xác nhận nhanh khung thứ hai, không chạy lại YOLO', () async {
    expect((await scan(10))!.status, LiveTongueStatus.steady);
    final result = await scan(50);
    expect(result!.status, LiveTongueStatus.capture);
    expect(result.captureSince, const Duration(milliseconds: 10));
    expect(calls, ['YOLO', 'U-Net']);
  });

  test('Sau 50 ms cần định vị lại và chờ U-Net xác nhận', () async {
    await scan(0);
    surface = null;
    final result = await scan(80);
    expect(calls, ['YOLO', 'YOLO', 'U-Net']);
    expect(result!.captureSince, isNull);
    expect(result.status, LiveTongueStatus.searching);
    expect(scanner.progress, 0);
  });

  test('Khung mờ không kích hoạt chụp dù đã xác nhận vị trí', () async {
    await scan(0);
    final result = await scan(40, image: blurry);
    expect(result!.status, LiveTongueStatus.blurry);
    expect(result.captureSince, isNull);
    expect(scanner.progress, 0);
    expect((await scan(60))!.status, LiveTongueStatus.steady);
    expect(calls, ['YOLO', 'U-Net', 'YOLO']);
  });

  test('Bỏ kết quả xác nhận trả về sau khi đổi phiên camera', () async {
    await scan(0);
    final pending = scan(30);
    current = false;
    expect(await pending, isNull);
  });

  test('Bỏ xác nhận quá hạn và xóa mốc ổn định', () async {
    await scan(0);
    confirmationTime = const Duration(milliseconds: 951);
    expect(await scan(70), isNull);
    expect(scanner.progress, 0);
  });
}
