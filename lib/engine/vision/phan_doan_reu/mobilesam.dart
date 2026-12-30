import 'dart:math' as math;
import 'dart:typed_data';

import '../kenh_litert.dart';
import '../kieu_du_lieu_thi_giac.dart';
import '../tien_xu_ly_anh_thi_giac.dart';
import 'goi_y_cielab.dart';

/// Dự đoán lớp rêu trên bản sao mặt nạ, giữ nguyên ảnh đã xác nhận.
abstract final class MobileSamCoating {
  static Future<TongueAnalysis> analyzeCoating(
    RgbImage image,
    TongueAnalysis localization,
  ) async {
    final existing = localization.masks!;
    final masks = TongueMasks(
      width: existing.width,
      height: existing.height,
      labels: Uint8List.fromList(existing.labels),
    );
    final stopwatch = Stopwatch()..start();
    await _applyCoating(image, masks, localization.detection!.box);
    return localization.copyWith(
      masks: masks,
      timingsMs: {
        ...localization.timingsMs,
        'MobileSAM (coating)': stopwatch.elapsedMicroseconds / 1000.0,
      },
    );
  }

  static Future<void> _applyCoating(
    RgbImage image,
    TongueMasks masks,
    PixelBox box,
  ) async {
    final (crop, bounds) = VisionPreprocessing.crop(image, box, 0.06);
    final tongue = Uint8List(crop.pixels.length);
    for (var y = 0; y < crop.height; y++) {
      final start = (bounds.top + y) * image.width + bounds.left;
      tongue.setRange(
        y * crop.width,
        (y + 1) * crop.width,
        masks.labels,
        start,
      );
    }
    final prompts = LiteRtCoatingPrompts.fromCrop(crop, tongue);
    if (prompts == null) return;

    final input = VisionPreprocessing.letterbox(
      crop,
      LiteRtRuntime.encoderSize,
      imagenet: true,
      channelsLast: true,
      samCrop: true,
    );
    final points = [...prompts.positive, ...prompts.negative];
    // Hai điểm cuối là hai góc đối diện của khung bao vùng nghi có rêu.
    final count = points.length + 2;
    // Mô hình nhận toàn bộ tọa độ x trước, sau đó đến y.
    final coords = Float32List(2 * count);
    final labels = Float32List(count);
    final scaleX = input.geometry.width / crop.width;
    final scaleY = input.geometry.height / crop.height;
    for (var i = 0; i < points.length; i++) {
      coords[i] = (points[i] % crop.width) * scaleX;
      coords[i + count] = (points[i] ~/ crop.width) * scaleY;
      labels[i] = i < prompts.positive.length ? 1 : 0;
    }
    final positiveX = prompts.positive.map((i) => i % crop.width);
    final positiveY = prompts.positive.map((i) => i ~/ crop.width);
    final left = positiveX.reduce(math.min);
    final right = positiveX.reduce(math.max);
    final top = positiveY.reduce(math.min);
    final bottom = positiveY.reduce(math.max);
    final pad = math.max(
      4,
      (0.15 * math.max(right - left, bottom - top)).round(),
    );
    coords[count - 2] = math.max(0, left - pad) * scaleX;
    coords[2 * count - 2] = math.max(0, top - pad) * scaleY;
    coords[count - 1] = math.min(crop.width - 1, right + pad) * scaleX;
    coords[2 * count - 1] = math.min(crop.height - 1, bottom + pad) * scaleY;
    labels[count - 2] = 2;
    labels[count - 1] = 3;

    final output = await LiteRtRuntime.channel.invokeMapMethod<String, Object>(
      'segmentCoating',
      {
        'values': input.values,
        'width': crop.width,
        'height': crop.height,
        'coords': coords,
        'labels': labels,
      },
    );
    final candidates = output?['masks'];
    final scores = output?['scores'];
    if (candidates is! Uint8List ||
        candidates.length != tongue.length * 3 ||
        scores is! Float32List ||
        scores.length != 3 ||
        scores.any((value) => !value.isFinite)) {
      throw StateError('Invalid MobileSAM coating candidates');
    }
    // Chỉ gán nhãn 2 trong lưỡi, nơi màu phù hợp và không bị lóa.
    final best = prompts.select(candidates, scores);
    if (best == null) return;
    final offset = best * tongue.length;
    for (var i = 0; i < tongue.length; i++) {
      if (tongue[i] != 0 &&
          prompts.glare[i] == 0 &&
          prompts.supports(i) &&
          candidates[offset + i] == 1) {
        final x = bounds.left + i % crop.width;
        final y = bounds.top + i ~/ crop.width;
        masks.labels[y * image.width + x] = 2;
      }
    }
  }
}
