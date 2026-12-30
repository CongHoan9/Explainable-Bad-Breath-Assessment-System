import 'dart:math' as math;
import 'dart:typed_data';

import '../kieu_du_lieu_thi_giac.dart';
import '../tien_xu_ly_anh_thi_giac.dart';

/// Đo chất lượng ảnh theo cùng công thức với bản Kotlin và Python.
class TechnicalPhotoQuality {
  const TechnicalPhotoQuality._();

  static const minSharpness = 20.0;
  static const maxDarkFraction = 0.78;
  static const maxBrightFraction = 0.50;
  static const maxHighlightFraction = 0.35;

  static bool hasUsableLighting(Map<String, double> features) =>
      (features['dark_fraction'] ?? 0) <= maxDarkFraction &&
      (features['bright_fraction'] ?? 0) <= maxBrightFraction &&
      (features['highlight_fraction'] ?? 0) <= maxHighlightFraction;

  static Map<String, double> features(RgbImage image, {TongueMasks? tongue}) {
    final size = math
        .min(512, math.max(image.width, image.height))
        .clamp(32, 512);
    final prepared = VisionPreprocessing.letterbox(
      image,
      size,
      imagenet: false,
    );
    final g = prepared.geometry;
    final w = g.width;
    final h = g.height;
    final plane = size * size;
    final gray = Float64List(w * h);
    final inside = tongue == null ? null : Uint8List(w * h);

    var dark = 0;
    var bright = 0;
    var highlight = 0;
    var sampleCount = 0;
    var brightness = 0.0;

    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final position = y * w + x;
        if (tongue != null) {
          final maskX = x * tongue.width ~/ w;
          final maskY = y * tongue.height ~/ h;
          if (tongue.labels[maskY * tongue.width + maskX] == 0) continue;
          inside![position] = 1;
        }
        final i = (g.y + y) * size + g.x + x;
        final r = prepared.values[i] * 255.0;
        final green = prepared.values[plane + i] * 255.0;
        final b = prepared.values[2 * plane + i] * 255.0;
        final value = (0.299 * r + 0.587 * green + 0.114 * b).roundToDouble();
        gray[position] = value;
        brightness += value;
        sampleCount++;

        if (value < 25) dark++;
        if (value > 240) bright++;
        final maximum = math.max(r, math.max(green, b));
        final minimum = math.min(r, math.min(green, b));
        final saturation = maximum > 0
            ? 255.0 * (maximum - minimum) / maximum
            : 0.0;
        if (maximum > 240 && saturation < 35) highlight++;
      }
    }

    double at(int x, int y) {
      final rx = w == 1 ? 0 : (x < 0 ? 1 : (x >= w ? w - 2 : x));
      final ry = h == 1 ? 0 : (y < 0 ? 1 : (y >= h ? h - 2 : y));
      return gray[ry * w + rx];
    }

    var sum = 0.0;
    var square = 0.0;
    var sharpnessCount = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x;
        if (inside != null &&
            (x == 0 ||
                x == w - 1 ||
                y == 0 ||
                y == h - 1 ||
                inside[i] == 0 ||
                inside[i - 1] == 0 ||
                inside[i + 1] == 0 ||
                inside[i - w] == 0 ||
                inside[i + w] == 0)) {
          continue;
        }
        final lap =
            at(x - 1, y) +
            at(x + 1, y) +
            at(x, y - 1) +
            at(x, y + 1) -
            4.0 * at(x, y);
        sum += lap;
        square += lap * lap;
        sharpnessCount++;
      }
    }

    final mean = sum / math.max(1, sharpnessCount);
    final samples = math.max(1, sampleCount);
    return <String, double>{
      'blur_laplacian': math.max(
        0.0,
        square / math.max(1, sharpnessCount) - mean * mean,
      ),
      'dark_fraction': dark / samples,
      'bright_fraction': bright / samples,
      'highlight_fraction': highlight / samples,
      'mean_brightness': brightness / samples,
      'min_side': math.min(image.width, image.height).toDouble(),
    };
  }
}
