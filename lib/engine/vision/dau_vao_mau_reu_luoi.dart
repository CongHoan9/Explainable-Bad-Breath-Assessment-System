import 'dart:math' as math;
import 'dart:typed_data';

import 'kieu_du_lieu_thi_giac.dart';

/// Tách lưỡi trên nền đen và thu nhỏ ảnh theo cách nội suy của Pillow.
class TongueCoatingColorInput {
  const TongueCoatingColorInput._();

  static const size = 224;
  static const _mean = [.485, .456, .406];
  static const _std = [.229, .224, .225];
  static const _precision = 1 << 22;

  static Float32List prepare(
    RgbImage image,
    TongueMasks masks, {
    bool cropToTongue = true,
  }) {
    if (image.width != masks.width || image.height != masks.height) {
      throw ArgumentError('Tongue mask and photo dimensions differ');
    }
    var left = image.width, top = image.height, right = 0, bottom = 0;
    var count = 0;
    for (var i = 0; i < masks.labels.length; i++) {
      if (masks.labels[i] == 0) continue;
      final x = i % image.width, y = i ~/ image.width;
      left = math.min(left, x);
      top = math.min(top, y);
      right = math.max(right, x + 1);
      bottom = math.max(bottom, y + 1);
      count++;
    }
    if (count < 64 || right - left < 8 || bottom - top < 8) {
      throw ArgumentError('Insufficient visible tongue for color estimation');
    }
    if (cropToTongue) {
      final padding = (math.max(right - left, bottom - top) * .08).ceil();
      left = math.max(0, left - padding);
      top = math.max(0, top - padding);
      right = math.min(image.width, right + padding);
      bottom = math.min(image.height, bottom + padding);
    } else {
      left = top = 0;
      right = image.width;
      bottom = image.height;
    }
    final width = right - left, height = bottom - top;
    final source = Uint8List(width * height * 3);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final i = (top + y) * image.width + left + x;
        if (masks.labels[i] == 0) continue;
        final pixel = image.pixels[i];
        final output = (y * width + x) * 3;
        source[output] = (pixel >> 16) & 255;
        source[output + 1] = (pixel >> 8) & 255;
        source[output + 2] = pixel & 255;
      }
    }
    final scale = size / math.max(width, height);
    final targetWidth = math.max(1, _roundEven(width * scale));
    final targetHeight = math.max(1, _roundEven(height * scale));
    final resized = _resize(source, width, height, targetWidth, targetHeight);
    final dx = _roundEven((size - targetWidth) / 2);
    final dy = _roundEven((size - targetHeight) / 2);
    const plane = size * size;
    final tensor = Float32List(plane * 3);
    for (var c = 0; c < 3; c++) {
      tensor.fillRange(c * plane, (c + 1) * plane, -_mean[c] / _std[c]);
    }
    for (var y = 0; y < targetHeight; y++) {
      for (var x = 0; x < targetWidth; x++) {
        final sourceIndex = (y * targetWidth + x) * 3;
        final destination = (dy + y) * size + dx + x;
        for (var c = 0; c < 3; c++) {
          tensor[c * plane + destination] =
              (resized[sourceIndex + c] / 255 - _mean[c]) / _std[c];
        }
      }
    }
    return tensor;
  }

  static int _roundEven(double value) {
    final rounded = value.round();
    return (value - rounded).abs() == .5 && rounded.isOdd
        ? rounded - 1
        : rounded;
  }

  static List<(int, List<int>)> _coefficients(int source, int target) {
    final scale = source / target;
    final support = math.max(1.0, scale);
    return List.generate(target, (i) {
      final center = (i + .5) * scale;
      final start = math.max(0, (center - support + .5).toInt());
      final end = math.min(source, (center + support + .5).toInt());
      final weights = [
        for (var j = start; j < end; j++)
          math.max(0.0, 1 - ((j - center + .5) / support).abs()),
      ];
      final total = weights.fold(0.0, (sum, weight) => sum + weight);
      return (
        start,
        weights
            .map((weight) => (weight / total * _precision + .5).toInt())
            .toList(),
      );
    });
  }

  static Uint8List _resize(
    Uint8List input,
    int width,
    int height,
    int tw,
    int th,
  ) {
    var horizontal = input;
    if (width != tw) {
      final coefficients = _coefficients(width, tw);
      horizontal = Uint8List(tw * height * 3);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < tw; x++) {
          final (start, weights) = coefficients[x];
          for (var c = 0; c < 3; c++) {
            var sum = _precision ~/ 2;
            for (var k = 0; k < weights.length; k++) {
              sum += input[(y * width + start + k) * 3 + c] * weights[k];
            }
            horizontal[(y * tw + x) * 3 + c] = (sum >> 22).clamp(0, 255);
          }
        }
      }
    }
    if (height == th) return horizontal;
    final coefficients = _coefficients(height, th);
    final output = Uint8List(tw * th * 3);
    for (var y = 0; y < th; y++) {
      final (start, weights) = coefficients[y];
      for (var x = 0; x < tw; x++) {
        for (var c = 0; c < 3; c++) {
          var sum = _precision ~/ 2;
          for (var k = 0; k < weights.length; k++) {
            sum += horizontal[((start + k) * tw + x) * 3 + c] * weights[k];
          }
          output[(y * tw + x) * 3 + c] = (sum >> 22).clamp(0, 255);
        }
      }
    }
    return output;
  }
}
