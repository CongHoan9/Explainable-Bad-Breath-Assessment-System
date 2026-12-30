import 'dart:math' as math;
import 'dart:typed_data';

import '../hinh_hoc_luoi.dart';
import '../kenh_litert.dart';
import '../kieu_du_lieu_thi_giac.dart';
import '../tien_xu_ly_anh_thi_giac.dart';

/// Nhánh dự phòng khi chưa có mặt nạ toàn lưỡi từ Mobile U-Net.
abstract final class MobileSamV2Tongue {
  static const _maskSize = 256;
  static const _threshold = 0.4;

  static Future<(Detection?, TongueMasks?)> detect(RgbImage image) async {
    final input = VisionPreprocessing.letterbox(
      image,
      LiteRtRuntime.encoderSize,
      imagenet: true,
      channelsLast: true,
    );
    final probabilities = await LiteRtRuntime.channel.invokeMethod<Float32List>(
      'detectTongue',
      {'values': input.values},
    );
    if (probabilities == null ||
        probabilities.length != _maskSize * _maskSize ||
        probabilities.any((value) => !value.isFinite)) {
      throw StateError('Invalid MobileSAMv2 probability map');
    }

    return _restoreMask(image, input.geometry, probabilities);
  }

  // Loại phần đệm và đưa mặt nạ về tọa độ ảnh gốc.
  static (Detection?, TongueMasks?) _restoreMask(
    RgbImage image,
    LetterboxGeometry geometry,
    Float32List probabilities,
  ) {
    const cellSize = LiteRtRuntime.encoderSize ~/ _maskSize;
    final foreground = Uint8List(probabilities.length);
    var hasForeground = false;
    for (var y = 0; y < _maskSize; y++) {
      final centerY = (y + 0.5) * cellSize;
      if (centerY < geometry.y || centerY >= geometry.y + geometry.height) {
        continue;
      }
      for (var x = 0; x < _maskSize; x++) {
        final centerX = (x + 0.5) * cellSize;
        final index = y * _maskSize + x;
        if (centerX >= geometry.x &&
            centerX < geometry.x + geometry.width &&
            probabilities[index] >= _threshold) {
          foreground[index] = 1;
          hasForeground = true;
        }
      }
    }
    if (!hasForeground) return (null, null);

    final component = TongueGeometry.clean(
      TongueMasks(width: _maskSize, height: _maskSize, labels: foreground),
    ).labels;
    final labels = Uint8List(image.pixels.length);
    var left = image.width;
    var top = image.height;
    var right = 0;
    var bottom = 0;
    var count = 0;
    var confidence = 0.0;
    for (var y = 0; y < image.height; y++) {
      final maskY =
          (geometry.y + y * geometry.height ~/ image.height) ~/ cellSize;
      for (var x = 0; x < image.width; x++) {
        final maskX =
            (geometry.x + x * geometry.width ~/ image.width) ~/ cellSize;
        final maskIndex = maskY * _maskSize + maskX;
        if (component[maskIndex] == 0) continue;

        final index = y * image.width + x;
        labels[index] = 1;
        left = math.min(left, x);
        top = math.min(top, y);
        right = math.max(right, x + 1);
        bottom = math.max(bottom, y + 1);
        confidence = math.max(confidence, probabilities[maskIndex]);
        count++;
      }
    }
    if (count < labels.length * 0.03 || right - left < 2 || bottom - top < 2) {
      return (null, null);
    }

    return (
      Detection(
        box: PixelBox(left: left, top: top, right: right, bottom: bottom),
        confidence: confidence,
      ),
      TongueMasks(width: image.width, height: image.height, labels: labels),
    );
  }
}
