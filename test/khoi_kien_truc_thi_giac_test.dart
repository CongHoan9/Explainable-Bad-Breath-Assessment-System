import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileapp/engine/vision/do_phu_reu/do_phu_theo_vung.dart';
import 'package:mobileapp/engine/vision/kieu_du_lieu_thi_giac.dart';
import 'package:mobileapp/engine/vision/phan_vung_litert_mobilesam.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.example.mobileapp/litert_runtime');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const pipeline = LiteRtMobileSamPipeline();
  const size = 96;
  const detection = Detection(
    box: PixelBox(left: 0, top: 0, right: size, bottom: size),
    confidence: .96,
  );

  late RgbImage image;
  late TongueMasks surface;
  late List<String> calls;
  setUp(() {
    calls = [];
    surface = TongueMasks(
      width: size,
      height: size,
      labels: Uint8List(size * size)..fillRange(0, size * size, 1),
    );
    // Ảnh giả lập với một phần ba phía sau nhạt màu hơn mô đỏ.
    image = RgbImage(
      width: size,
      height: size,
      pixels: Int32List(size * size)
        ..fillRange(0, size * size ~/ 3, 0xffcbb9b0)
        ..fillRange(size * size ~/ 3, size * size, 0xffb14259),
    );
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'detectTongue') {
        return Float32List(256 * 256)..fillRange(0, 256 * 256, 1);
      }
      if (call.method == 'segmentCoating') {
        final n = size * size;
        return {
          'masks': Uint8List(3 * n)..fillRange(n, n + n ~/ 3, 1),
          'scores': Float32List.fromList([.9, .95, .8]),
        };
      }
      throw StateError('Unexpected LiteRT call: ${call.method}');
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('Dùng lại mặt nạ U-Net, chỉ gọi MobileSAM ở bước đo rêu', () async {
    final located = await pipeline.analyze(
      image,
      localizationOnly: true,
      localizedTongue: (detection, surface),
    );
    expect(located.status, AnalysisStatus.needsLandmarks);
    expect(calls, isEmpty);
    final result = await pipeline.analyzeCoating(image, located);
    expect(calls, ['segmentCoating']);
    expect(surface.labels, everyElement(1));
    final measured = TongueCoverage.partition(
      result.masks!,
      const TongueLandmarks(
        base: PixelPoint(48, 0),
        tip: PixelPoint(48, 95),
        confirmed: true,
      ),
    );
    expect(measured.coverage, hasLength(6));
    expect(measured.posteriorCoveragePercent, 100);
    expect(measured.total.coveragePercent, closeTo(100 / 3, 1e-6));
    expect(
      measured.coverage.skip(3).map((r) => r.coatingPixels),
      everyElement(0),
    );
  });

  test('Thiếu mặt nạ U-Net thì chỉ gọi đầu tách lưỡi dự phòng', () async {
    final located = await pipeline.analyze(image, localizationOnly: true);
    expect(calls, ['detectTongue']);
    expect(located.status, AnalysisStatus.needsLandmarks);
    expect(located.masks!.labels, everyElement(1));
  });

  test('Ảnh không có điểm gợi ý thì không gọi bộ giải mã rêu', () async {
    image.pixels.fillRange(0, image.pixels.length, 0xffb14259);
    final located = await pipeline.analyze(
      image,
      localizationOnly: true,
      localizedTongue: (detection, surface),
    );
    final coated = await pipeline.analyzeCoating(image, located);
    expect(calls, isEmpty);
    expect(coated.masks!.labels, everyElement(1));
  });
}
