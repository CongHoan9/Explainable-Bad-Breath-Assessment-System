import 'dart:math' as math;
import 'dart:typed_data';

import '../kieu_du_lieu_thi_giac.dart';

/// Chọn điểm gợi ý có và không có rêu cho MobileSAM từ màu ảnh.
class LiteRtCoatingPrompts {
  final int width;
  final Uint8List tongue;
  final Uint8List evidence;
  final Uint8List glare;
  final List<int> positive;
  final List<int> negative;

  const LiteRtCoatingPrompts._(
    this.width,
    this.tongue,
    this.evidence,
    this.glare,
    this.positive,
    this.negative,
  );

  static final _linearRgb = List<double>.generate(256, (index) {
    final value = index / 255.0;
    return value <= 0.04045
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  });

  /// Trả về null khi thiếu mô tham chiếu hoặc điểm nghi có rêu.
  static LiteRtCoatingPrompts? fromCrop(RgbImage image, Uint8List tongue) {
    final count = tongue.length;
    // Tách độ sáng và hai trục màu Lab để nhận biết vùng lóa.
    final light = Float32List(count);
    final red = Float32List(count);
    final yellow = Float32List(count);
    final glare = Uint8List(count);
    final histogram = Int32List(256);
    var valid = 0;
    for (var i = 0; i < count; i++) {
      if (tongue[i] == 0) continue;
      final pixel = image.pixels[i];
      final r = _linearRgb[(pixel >> 16) & 255];
      final g = _linearRgb[(pixel >> 8) & 255];
      final b = _linearRgb[pixel & 255];
      final x = _lab((0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047);
      final y = _lab(0.2126729 * r + 0.7151522 * g + 0.0721750 * b);
      final z = _lab((0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883);
      final l = light[i] = 116 * y - 16;
      final a = red[i] = 500 * (x - y);
      final cb = yellow[i] = 200 * (y - z);
      if (l >= 97 || (l >= 91 && a * a + cb * cb < 144)) glare[i] = 1;
      if (l > 17 && l < 93 && glare[i] == 0) {
        histogram[(a.round() + 128).clamp(0, 255)]++;
        valid++;
      }
    }
    if (valid < 100) return null;
    var bin = 0;
    var seen = histogram[bin];
    while (seen < valid * 0.65) {
      seen += histogram[++bin];
    }

    // Lấy màu nền từ phần mô đỏ, đủ sáng trên chính ảnh này.
    final tissue = Uint8List(count);
    var refL = 0.0;
    var refA = 0.0;
    var refB = 0.0;
    var refCount = 0;
    for (var i = 0; i < count; i++) {
      final a = red[i];
      if (glare[i] != 0 ||
          light[i] <= 17 ||
          light[i] >= 93 ||
          a.round() < bin - 128 ||
          a <= 9 ||
          a <= yellow[i] * 0.7) {
        continue;
      }
      tissue[i] = 1;
      refL += light[i];
      refA += a;
      refB += yellow[i];
      refCount++;
    }
    if (refCount < math.max(50, valid * 0.08)) return null;
    refL /= refCount;
    refA /= refCount;
    refB /= refCount;
    final refChroma = math.sqrt(refA * refA + refB * refB) - 2;
    // Tìm vùng ít đỏ và khác màu rõ so với mô tham chiếu.
    final evidence = Uint8List(count);
    for (var i = 0; i < count; i++) {
      if (glare[i] != 0 || light[i] <= 17 || light[i] >= 93) continue;
      final dL = light[i] - refL;
      final da = red[i] - refA;
      final db = yellow[i] - refB;
      if (dL * dL + da * da + db * db >= 64 &&
          da < -3 &&
          (dL >= -8 || (dL >= -18 && db > 3)) &&
          (red[i] * red[i] + yellow[i] * yellow[i] < refChroma * refChroma ||
              db > 2)) {
        evidence[i] = 1;
      }
    }
    final positive = _sampleInterior(evidence, image.width, 8, 5);
    if (positive.isEmpty) return null;
    for (var i = 0; i < count; i++) {
      if (glare[i] != 0) tissue[i] = 1;
    }
    final negative = _sampleInterior(tissue, image.width, 4, 5);
    return LiteRtCoatingPrompts._(
      image.width,
      tongue,
      evidence,
      glare,
      positive,
      negative,
    );
  }

  /// Chấp nhận khe hở một điểm ảnh giữa hai điểm nghi có rêu.
  bool supports(int index) {
    if (evidence[index] != 0) return true;
    final x = index % width;
    final horizontal =
        x > 0 &&
        x < width - 1 &&
        evidence[index - 1] != 0 &&
        evidence[index + 1] != 0;
    final vertical =
        index >= width &&
        index + width < evidence.length &&
        evidence[index - width] != 0 &&
        evidence[index + width] != 0;
    return horizontal || vertical;
  }

  static double _lab(double value) => value > 0.008856
      ? math.pow(value, 1 / 3).toDouble()
      : 7.787 * value + 16 / 116;

  // Chọn các điểm cách xa nhau và tránh sát biên vùng.
  static List<int> _sampleInterior(
    Uint8List mask,
    int width,
    int limit,
    int spacing,
  ) {
    final height = mask.length ~/ width;
    final available = <int>[];
    for (var y = 1; y < height - 1; y += 2) {
      for (var x = 1; x < width - 1; x += 2) {
        final i = y * width + x;
        if (mask[i] != 0 &&
            mask[i - 1] != 0 &&
            mask[i + 1] != 0 &&
            mask[i - width] != 0 &&
            mask[i + width] != 0) {
          available.add(i);
        }
      }
    }
    if (available.length < 5) return const [];
    final selected = [available[available.length ~/ 2]];
    final distances = Int32List(available.length)
      ..fillRange(0, available.length, width * width + height * height);
    while (selected.length < limit) {
      final previous = selected.last;
      var farthest = spacing * spacing;
      var next = -1;
      for (var k = 0; k < available.length; k++) {
        final point = available[k];
        final dx = point % width - previous % width;
        final dy = point ~/ width - previous ~/ width;
        final distance = distances[k] = math.min(
          distances[k],
          dx * dx + dy * dy,
        );
        if (distance > farthest) {
          farthest = distance;
          next = point;
        }
      }
      if (next == -1) break;
      selected.add(next);
    }
    return selected;
  }

  /// Ưu tiên mặt nạ khớp điểm gợi ý, ít lóa và ít tràn ra ngoài lưỡi.
  int? select(Uint8List masks, Float32List scores) {
    final count = tongue.length;
    int? best;
    var bestRank = 1.0;
    for (var candidate = 0; candidate < scores.length; candidate++) {
      final offset = candidate * count;
      var area = 0;
      var supported = 0;
      var outside = 0;
      var reflected = 0;
      for (var i = 0; i < count; i++) {
        if (masks[offset + i] == 0) continue;
        area++;
        supported += evidence[i];
        outside += 1 - tongue[i];
        reflected += glare[i];
      }
      if (area < 20 || supported < 10) continue;
      final positiveHits = positive.where((i) => masks[offset + i] != 0).length;
      if (positiveHits == 0) continue;
      final negativeHits = negative.where((i) => masks[offset + i] != 0).length;
      final rank =
          scores[candidate] +
          1.4 * supported / area +
          0.6 * positiveHits / positive.length -
          1.5 * outside / area -
          reflected / area -
          negativeHits / math.max(1, negative.length);
      if (rank > bestRank) {
        best = candidate;
        bestRank = rank;
      }
    }
    return best;
  }
}
