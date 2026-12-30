import 'dart:typed_data';

import '../kieu_du_lieu_thi_giac.dart';
import '../tien_xu_ly_anh_thi_giac.dart';

class Yolo11nTongueDetector implements TongueDetector {
  final TensorRunner runner;
  final int size;
  final double confidence;
  final double iou;

  Yolo11nTongueDetector({
    required this.runner,
    this.size = 320,
    this.confidence = 0.25,
    this.iou = 0.45,
  });

  @override
  Future<Detection?> detect(
    RgbImage image, {
    bool Function(Detection)? preferred,
    double? candidateThreshold,
  }) async {
    final input = VisionPreprocessing.letterbox(
      image,
      size,
      imagenet: false,
      padding: 114,
    );
    final result = await runner.run(
      input.values,
      Int32List.fromList(<int>[1, 3, size, size]),
    );
    final detections = decode(
      result,
      input.geometry,
      candidateThreshold ?? confidence,
    );
    final kept = suppress(detections, iou);
    if (preferred != null) {
      for (final detection in kept) {
        if (preferred(detection)) return detection;
      }
    }
    return kept.isEmpty ? null : kept.first;
  }

  @override
  void close() => runner.close();

  static List<Detection> decode(
    TensorData result,
    LetterboxGeometry g,
    double threshold,
  ) {
    final shape = result.shape;
    final values = result.values;
    if (shape.length != 3 || shape[0] != 1) {
      throw ArgumentError('YOLO11n shape must be rank-3 with batch 1');
    }
    final raw = shape[1] == 5;
    if (!raw && shape[2] != 6) {
      throw ArgumentError(
        'Chỉ hỗ trợ YOLO11n một lớp tongue: [1,5,N] hoặc NMS [1,N,6]',
      );
    }
    final count = raw ? shape[2] : shape[1];
    final output = <Detection>[];
    final sx = g.sourceWidth / g.width;
    final sy = g.sourceHeight / g.height;

    for (var i = 0; i < count; i++) {
      final score = raw ? values[4 * count + i] : values[i * 6 + 4];
      if (!score.isFinite ||
          score < threshold ||
          score < 0.0 ||
          score > 1.0 ||
          (!raw && values[i * 6 + 5] != 0.0)) {
        continue;
      }

      double x0, y0, x1, y1;
      if (raw) {
        final cx = values[i];
        final cy = values[count + i];
        final w = values[2 * count + i];
        final h = values[3 * count + i];
        x0 = cx - w * 0.5;
        y0 = cy - h * 0.5;
        x1 = cx + w * 0.5;
        y1 = cy + h * 0.5;
      } else {
        x0 = values[i * 6];
        y0 = values[i * 6 + 1];
        x1 = values[i * 6 + 2];
        y1 = values[i * 6 + 3];
      }
      if (!x0.isFinite || !y0.isFinite || !x1.isFinite || !y1.isFinite) {
        continue;
      }

      final box = PixelBox(
        left: ((x0 - g.x) * sx).floor().clamp(0, g.sourceWidth),
        top: ((y0 - g.y) * sy).floor().clamp(0, g.sourceHeight),
        right: ((x1 - g.x) * sx).ceil().clamp(0, g.sourceWidth),
        bottom: ((y1 - g.y) * sy).ceil().clamp(0, g.sourceHeight),
      );
      if (box.width > 0 && box.height > 0) {
        output.add(Detection(box: box, confidence: score));
      }
    }

    output.sort((a, b) => b.confidence.compareTo(a.confidence));
    return output.length > 300 ? output.sublist(0, 300) : output;
  }

  static List<Detection> suppress(List<Detection> boxes, double threshold) {
    final sorted = List<Detection>.from(boxes)
      ..sort((a, b) => b.confidence.compareTo(a.confidence));
    final kept = <Detection>[];
    for (final box in sorted) {
      var overlaps = false;
      for (final other in kept) {
        if (box.box.iou(other.box) > threshold) {
          overlaps = true;
          break;
        }
      }
      if (!overlaps) kept.add(box);
    }
    return kept;
  }
}
