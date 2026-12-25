import 'dart:math' as math;
import 'dart:typed_data';

import 'kieu_du_lieu_thi_giac.dart';

class LetterboxGeometry {
  final int sourceWidth;
  final int sourceHeight;
  final int size;
  final int x;
  final int y;
  final int width;
  final int height;

  const LetterboxGeometry({
    required this.sourceWidth,
    required this.sourceHeight,
    required this.size,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });
}

class PreparedTensor {
  final Float32List values;
  final LetterboxGeometry geometry;

  const PreparedTensor({required this.values, required this.geometry});
}

/// Chuẩn bị ảnh đầu vào đúng kích thước và thứ tự kênh của mô hình.
class VisionPreprocessing {
  const VisionPreprocessing._();

  static const List<double> _mean = <double>[0.485, 0.456, 0.406];
  static const List<double> _std = <double>[0.229, 0.224, 0.225];
  static final _unit = Float32List.fromList(
    List.generate(256, (i) => i / 255.0),
  );
  static final _normalized = List.generate(
    3,
    (c) => Float32List.fromList(
      List.generate(256, (i) => (i / 255.0 - _mean[c]) / _std[c]),
    ),
  );

  @pragma('vm:prefer-inline')
  static int _rint(double v) {
    // Kích thước và giá trị màu không âm, làm tròn về số chẵn khi ở giữa.
    final lower = v.toInt();
    final fraction = v - lower;
    return fraction > .5 || (fraction == .5 && lower.isOdd) ? lower + 1 : lower;
  }

  static PreparedTensor letterbox(
    RgbImage image,
    int size, {
    required bool imagenet,
    int padding = 0,
    int? rgbPadding,
    bool channelsLast = false,
    bool samCrop = false,
  }) {
    if (size < 32 || size > 1024) {
      throw ArgumentError('Letterbox size out of range [32..1024]: $size');
    }
    final scale = math.min(size / image.width, size / image.height);
    final nw = math.max(
      1,
      samCrop ? (image.width * scale).round() : _rint(image.width * scale),
    );
    final nh = math.max(
      1,
      samCrop ? (image.height * scale).round() : _rint(image.height * scale),
    );
    final ox = samCrop ? 0 : (size - nw) ~/ 2;
    final oy = samCrop ? 0 : (size - nh) ~/ 2;
    final plane = size * size;
    final values = Float32List(3 * plane);

    for (var c = 0; !samCrop && c < 3; c++) {
      final channelPadding = rgbPadding == null
          ? padding
          : (rgbPadding >> ((2 - c) * 8)) & 0xff;
      final rawVal = channelPadding / 255.0;
      final fillVal = imagenet ? (rawVal - _mean[c]) / _std[c] : rawVal;
      if (channelsLast) {
        for (var i = c; i < values.length; i += 3) {
          values[i] = fillVal;
        }
      } else {
        values.fillRange(c * plane, (c + 1) * plane, fillVal);
      }
    }

    final rgbOut = Int32List(3);
    final sameExtent = nw == image.width && nh == image.height;
    // Camera 384 → 320: mỗi điểm đích chỉ giao với 2 × 2 điểm nguồn.
    final sixToFive =
        !samCrop && image.width * 5 == nw * 6 && image.height * 5 == nh * 6;
    final weights = sixToFive ? _areaWeights(math.max(nw, nh)) : null;
    final red = imagenet ? _normalized[0] : _unit;
    final green = imagenet ? _normalized[1] : _unit;
    final blue = imagenet ? _normalized[2] : _unit;
    final stride = channelsLast ? 1 : plane;
    for (var y = 0; y < nh; y++) {
      final outRow = (y + oy) * size + ox;
      final sourceRow = (y + y ~/ 5) * image.width;
      for (var x = 0; x < nw; x++) {
        if (sameExtent) {
          final pixel = image.pixels[y * nw + x];
          rgbOut[0] = (pixel >> 16) & 255;
          rgbOut[1] = (pixel >> 8) & 255;
          rgbOut[2] = pixel & 255;
        } else if (samCrop) {
          _bilinearPixelInPlace(image, x, y, nw, nh, rgbOut);
        } else if (weights != null) {
          _areaSixToFive(image, sourceRow, x, y, weights, rgbOut);
        } else {
          _areaPixelInPlace(image, x, y, nw, nh, rgbOut);
        }
        final pixel = channelsLast ? (outRow + x) * 3 : outRow + x;
        values[pixel] = red[rgbOut[0]];
        values[pixel + stride] = green[rgbOut[1]];
        values[pixel + 2 * stride] = blue[rgbOut[2]];
      }
    }

    return PreparedTensor(
      values: values,
      geometry: LetterboxGeometry(
        sourceWidth: image.width,
        sourceHeight: image.height,
        size: size,
        x: ox,
        y: oy,
        width: nw,
        height: nh,
      ),
    );
  }

  static Float64List _areaWeights(int count) {
    final weights = Float64List(count * 2);
    for (var i = 0; i < count; i++) {
      final edge = i + i ~/ 5 + 1;
      weights[2 * i] = edge - i * 6 / 5;
      weights[2 * i + 1] = (i + 1) * 6 / 5 - edge;
    }
    return weights;
  }

  static void _areaSixToFive(
    RgbImage image,
    int row,
    int x,
    int y,
    Float64List weights,
    Int32List rgb,
  ) {
    final i = row + x + x ~/ 5;
    final a = image.pixels[i];
    final b = image.pixels[i + 1];
    final c = image.pixels[i + image.width];
    final d = image.pixels[i + image.width + 1];
    final left = weights[2 * x];
    final right = weights[2 * x + 1];
    final top = weights[2 * y];
    final bottom = weights[2 * y + 1];
    final wa = left * top;
    final wb = right * top;
    final wc = left * bottom;
    final wd = right * bottom;
    final total = wa + wb + wc + wd;
    for (var channel = 0; channel < 3; channel++) {
      final shift = (2 - channel) * 8;
      final sum =
          ((a >> shift) & 255) * wa +
          ((b >> shift) & 255) * wb +
          ((c >> shift) & 255) * wc +
          ((d >> shift) & 255) * wd;
      rgb[channel] = _rint(sum / total);
    }
  }

  static void _bilinearPixelInPlace(
    RgbImage image,
    int x,
    int y,
    int width,
    int height,
    Int32List outRgb,
  ) {
    final sx = ((x + 0.5) * image.width / width - 0.5).clamp(
      0.0,
      image.width - 1.0,
    );
    final sy = ((y + 0.5) * image.height / height - 0.5).clamp(
      0.0,
      image.height - 1.0,
    );
    final x0 = sx.floor();
    final y0 = sy.floor();
    final x1 = math.min(x0 + 1, image.width - 1);
    final y1 = math.min(y0 + 1, image.height - 1);
    final wx = sx - x0;
    final wy = sy - y0;
    final p00 = image.pixels[y0 * image.width + x0];
    final p10 = image.pixels[y0 * image.width + x1];
    final p01 = image.pixels[y1 * image.width + x0];
    final p11 = image.pixels[y1 * image.width + x1];
    for (var channel = 0; channel < 3; channel++) {
      final shift = (2 - channel) * 8;
      final top =
          ((p00 >> shift) & 255) * (1 - wx) + ((p10 >> shift) & 255) * wx;
      final bottom =
          ((p01 >> shift) & 255) * (1 - wx) + ((p11 >> shift) & 255) * wx;
      outRgb[channel] = _rint(top * (1 - wy) + bottom * wy);
    }
  }

  @pragma('vm:prefer-inline')
  static void _areaPixelInPlace(
    RgbImage image,
    int tx,
    int ty,
    int width,
    int height,
    Int32List outRgb,
  ) {
    final x0 = tx * image.width / width;
    final x1 = (tx + 1.0) * image.width / width;
    final y0 = ty * image.height / height;
    final y1 = (ty + 1.0) * image.height / height;

    var sumR = 0.0;
    var sumG = 0.0;
    var sumB = 0.0;
    var weightSum = 0.0;

    final syStart = y0.floor();
    final syEnd = y1.ceil();
    final sxStart = x0.floor();
    final sxEnd = x1.ceil();
    final maxY = image.height - 1;
    final maxX = image.width - 1;

    for (var sy = syStart; sy < syEnd; sy++) {
      final cy = sy < 0 ? 0 : (sy > maxY ? maxY : sy);
      final wy = math.max(
        0.0,
        math.min(y1, sy + 1.0) - math.max(y0, sy.toDouble()),
      );
      final rowOffset = cy * image.width;
      for (var sx = sxStart; sx < sxEnd; sx++) {
        final cx = sx < 0 ? 0 : (sx > maxX ? maxX : sx);
        final wx = math.max(
          0.0,
          math.min(x1, sx + 1.0) - math.max(x0, sx.toDouble()),
        );
        final weight = wx * wy;
        final p = image.pixels[rowOffset + cx];
        sumR += ((p >> 16) & 255) * weight;
        sumG += ((p >> 8) & 255) * weight;
        sumB += (p & 255) * weight;
        weightSum += weight;
      }
    }

    if (weightSum <= 0.0) {
      outRgb[0] = 0;
      outRgb[1] = 0;
      outRgb[2] = 0;
      return;
    }

    outRgb[0] = _rint(sumR / weightSum).clamp(0, 255);
    outRgb[1] = _rint(sumG / weightSum).clamp(0, 255);
    outRgb[2] = _rint(sumB / weightSum).clamp(0, 255);
  }

  /// Bỏ đệm, nội suy về ảnh gốc rồi mới chọn lớp có điểm cao nhất.
  static TongueMasks restoreLabels(
    TensorData output,
    LetterboxGeometry g, {
    int classes = 3,
  }) {
    final shape = output.shape;
    if (classes < 2 ||
        classes > 3 ||
        shape.length != 4 ||
        shape[0] != 1 ||
        shape[1] != classes ||
        shape[2] != g.size ||
        shape[3] != g.size) {
      throw ArgumentError('Invalid tongue segmentation logits shape');
    }
    final plane = g.size * g.size;
    if (output.values.length != classes * plane) {
      throw ArgumentError('Logits size mismatch');
    }

    final v = output.values;
    final labels = Uint8List(g.sourceWidth * g.sourceHeight);

    for (var y = 0; y < g.sourceHeight; y++) {
      final fyRaw = ((y + 0.5) * g.height / g.sourceHeight) - 0.5;
      final fy = fyRaw.clamp(0.0, g.height - 1.0) + g.y;
      final iy = fy.floor();
      final jy = math.min(iy + 1, g.y + g.height - 1);
      final wy = fy - iy;
      final oneMinusWy = 1.0 - wy;
      final dstRow = y * g.sourceWidth;

      for (var x = 0; x < g.sourceWidth; x++) {
        final fxRaw = ((x + 0.5) * g.width / g.sourceWidth) - 0.5;
        final fx = fxRaw.clamp(0.0, g.width - 1.0) + g.x;
        final ix = fx.floor();
        final jx = math.min(ix + 1, g.x + g.width - 1);
        final wx = fx - ix;
        final oneMinusWx = 1.0 - wx;

        var best = -double.infinity;
        var label = 0;
        for (var c = 0; c < classes; c++) {
          final cBase = c * plane;
          final top =
              v[cBase + iy * g.size + ix] * oneMinusWx +
              v[cBase + iy * g.size + jx] * wx;
          final bottom =
              v[cBase + jy * g.size + ix] * oneMinusWx +
              v[cBase + jy * g.size + jx] * wx;
          final score = top * oneMinusWy + bottom * wy;
          if (score > best) {
            best = score;
            label = c;
          }
        }
        labels[dstRow + x] = label;
      }
    }

    return TongueMasks(
      width: g.sourceWidth,
      height: g.sourceHeight,
      labels: labels,
    );
  }

  static (RgbImage, PixelBox) crop(
    RgbImage image,
    PixelBox box,
    double padding,
  ) {
    if (padding < 0.0 || padding > 0.5 || box.width <= 0 || box.height <= 0) {
      throw ArgumentError('Invalid crop parameters');
    }
    final p = math.max(box.width, box.height) * padding;
    final b = PixelBox(
      left: math.max(0, (box.left - p).floor()),
      top: math.max(0, (box.top - p).floor()),
      right: math.min(image.width, (box.right + p).ceil()),
      bottom: math.min(image.height, (box.bottom + p).ceil()),
    );
    if (b.width <= 0 || b.height <= 0) {
      throw ArgumentError('Empty cropped box');
    }
    final pixels = Int32List(b.width * b.height);
    for (var y = 0; y < b.height; y++) {
      final srcStart = (b.top + y) * image.width + b.left;
      pixels.setRange(y * b.width, (y + 1) * b.width, image.pixels, srcStart);
    }
    return (RgbImage(width: b.width, height: b.height, pixels: pixels), b);
  }

  /// Chỉ chỉnh sáng khi kiểm tra lại chất lượng. Bước đo rêu dùng màu gốc.
  static RgbImage balanceExposure(RgbImage image, double tongueBrightness) {
    final gain = (118 / math.max(1, tongueBrightness)).clamp(0.85, 1.2);
    if ((gain - 1).abs() < 0.08) return image;
    final lut = List<int>.generate(256, (value) {
      return (value * gain).round().clamp(0, 255);
    });
    final pixels = Int32List(image.pixels.length);
    for (var i = 0; i < pixels.length; i++) {
      final pixel = image.pixels[i];
      pixels[i] =
          (pixel & 0xFF000000) |
          (lut[(pixel >> 16) & 255] << 16) |
          (lut[(pixel >> 8) & 255] << 8) |
          lut[pixel & 255];
    }
    return RgbImage(width: image.width, height: image.height, pixels: pixels);
  }
}
