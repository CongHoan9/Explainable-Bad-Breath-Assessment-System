import 'dart:math' as math;
import 'dart:typed_data';

import 'vision_preprocessing.dart';
import 'vision_types.dart';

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
    final detections = decode(result, input.geometry, confidence);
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

class QualityCalibration {
  final List<double> thresholds;
  final double margin;
  final bool calibrated;
  final Map<String, double> technicalLimits;

  QualityCalibration({
    required this.thresholds,
    required this.margin,
    required this.calibrated,
    this.technicalLimits = const <String, double>{},
  }) {
    if (thresholds.length != 5 || margin < 0.0 || margin > 0.25) {
      throw ArgumentError('Invalid QualityCalibration parameters');
    }
  }
}

class MobileNetV3SmallTongueQuality implements TongueImageQuality {
  final TensorRunner runner;
  final QualityCalibration calibration;
  final int size;

  MobileNetV3SmallTongueQuality({
    required this.runner,
    required this.calibration,
    this.size = 224,
  });

  static const Set<String> _requiredKeys = <String>{
    'blur_laplacian',
    'dark_fraction',
    'bright_fraction',
    'highlight_fraction',
    'min_side',
  };

  static const List<String> _messages = <String>[
    'Không thấy lưỡi',
    'Lưỡi chưa nằm trọn trong ảnh',
    'Tư thế lưỡi chưa đúng',
    'Lưỡi bị che khuất',
  ];

  @override
  Future<QualityResult> assess(RgbImage image) async {
    if (!calibration.calibrated) {
      return const QualityResult(
        decision: QualityDecision.uncertain,
        reasons: <String>['Chưa có ngưỡng chất lượng đã được kiểm chứng'],
      );
    }
    if (calibration.technicalLimits.keys
            .toSet()
            .difference(_requiredKeys)
            .isNotEmpty ||
        calibration.technicalLimits.length != _requiredKeys.length) {
      return const QualityResult(
        decision: QualityDecision.uncertain,
        reasons: <String>[
          'Chưa có ngưỡng kiểm tra độ nét và ánh sáng đã được kiểm chứng',
        ],
      );
    }

    final input = VisionPreprocessing.letterbox(image, size, imagenet: true);
    final result = await runner.run(
      input.values,
      Int32List.fromList(<int>[1, 3, size, size]),
    );
    if (result.values.length != 5) {
      throw ArgumentError('Expected 5 quality logits');
    }

    final p = List<double>.generate(
      5,
      (i) => 1.0 / (1.0 + math.exp(-result.values[i])),
      growable: false,
    );

    final reasons = <String>[];
    for (var i = 0; i < 4; i++) {
      if (p[i] >= calibration.thresholds[i]) {
        reasons.add(_messages[i]);
      }
    }
    if (p[4] < calibration.thresholds[4]) {
      reasons.add('Ảnh chưa đạt điều kiện phân tích');
    }

    final features = TechnicalPhotoQuality.features(image);
    calibration.technicalLimits.forEach((key, limit) {
      final val = features[key]!;
      final failed = (key == 'blur_laplacian' || key == 'min_side')
          ? val < limit
          : val > limit;
      if (failed) {
        switch (key) {
          case 'blur_laplacian':
            reasons.add('Ảnh chưa đủ nét');
            break;
          case 'min_side':
            reasons.add('Ảnh quá nhỏ');
            break;
          case 'dark_fraction':
            reasons.add('Ảnh có nhiều vùng tối');
            break;
          default:
            reasons.add('Ảnh có vùng quá sáng hoặc phản chiếu');
        }
      }
    });

    var borderline = false;
    for (var i = 0; i < p.length; i++) {
      if ((p[i] - calibration.thresholds[i]).abs() < calibration.margin) {
        borderline = true;
        break;
      }
    }

    return QualityResult(
      decision: borderline
          ? QualityDecision.uncertain
          : (reasons.isNotEmpty
                ? QualityDecision.reject
                : QualityDecision.accept),
      reasons: reasons,
      probabilities: p,
    );
  }

  @override
  void close() => runner.close();
}

/// Scalar QC; identical formulas to Kotlin/Python TechnicalPhotoQuality.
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

class MobileUNetSegmenter implements TongueSegmenter {
  final TensorRunner runner;
  final int size;

  final int classes;

  MobileUNetSegmenter({
    required this.runner,
    this.size = 320,
    this.classes = 3,
  });

  @override
  Future<TongueMasks> segment(RgbImage image) async {
    final input = VisionPreprocessing.letterbox(image, size, imagenet: true);
    return _restore(await _run(input.values), input.geometry);
  }

  Future<(TongueMasks, TongueMasks?)> segmentWithHorizontalFlip(
    RgbImage image,
  ) async {
    final input = VisionPreprocessing.letterbox(image, size, imagenet: true);
    final logits = await _run(input.values);
    final original = _restore(logits, input.geometry);
    try {
      final mirror = await _run(_flipContent(input.values, input.geometry, 3));
      if (mirror.values.length != logits.values.length) {
        return (original, null);
      }
      final combined = _flipContent(mirror.values, input.geometry, classes);
      for (var i = 0; i < combined.length; i++) {
        combined[i] = (combined[i] + logits.values[i]) * .5;
      }
      return (
        original,
        _restore(
          TensorData(values: combined, shape: mirror.shape),
          input.geometry,
        ),
      );
    } catch (_) {
      // The first pass still provides a valid surface if the second pass fails.
      return (original, null);
    }
  }

  Future<TensorData> _run(Float32List values) =>
      runner.run(values, Int32List.fromList(<int>[1, 3, size, size]));

  TongueMasks _restore(TensorData output, LetterboxGeometry geometry) =>
      VisionPreprocessing.restoreLabels(output, geometry, classes: classes);

  // Reflect the content about its own center. Uneven padding stays in place.
  Float32List _flipContent(
    Float32List values,
    LetterboxGeometry geometry,
    int channels,
  ) {
    final reflected = Float32List.fromList(values);
    final plane = size * size;
    for (var c = 0; c < channels; c++) {
      for (var y = geometry.y; y < geometry.y + geometry.height; y++) {
        final start = c * plane + y * size + geometry.x;
        for (var x = 0; x < geometry.width; x++) {
          reflected[start + x] = values[start + geometry.width - 1 - x];
        }
      }
    }
    return reflected;
  }

  @override
  void close() => runner.close();
}

/// Binary tongue verification only (stable two-class softmax).
class MobileNetV3SmallTongueVerifier implements TongueImageQuality {
  final TensorRunner runner;
  final double threshold;
  final double uncertainMargin;
  final int size;

  MobileNetV3SmallTongueVerifier({
    required this.runner,
    required this.threshold,
    required this.uncertainMargin,
    this.size = 224,
  }) {
    if (!threshold.isFinite ||
        threshold < 0.0 ||
        threshold > 1.0 ||
        uncertainMargin < 0.0 ||
        uncertainMargin > 0.25) {
      throw ArgumentError('Invalid verifier threshold/margin');
    }
  }

  @override
  Future<QualityResult> assess(RgbImage image) async {
    final input = VisionPreprocessing.letterbox(image, size, imagenet: true);
    final output = await runner.run(
      input.values,
      Int32List.fromList(<int>[1, 3, size, size]),
    );
    if (output.values.length != 2) {
      throw ArgumentError('Expected [1,2] verifier logits');
    }
    final difference = (output.values[0] - output.values[1]).clamp(
      -700.0,
      700.0,
    );
    final tongue = 1.0 / (1.0 + math.exp(difference));
    final QualityDecision decision;
    if ((tongue - threshold).abs() < uncertainMargin) {
      decision = QualityDecision.uncertain;
    } else if (tongue >= threshold) {
      decision = QualityDecision.accept;
    } else {
      decision = QualityDecision.reject;
    }

    final reasons = switch (decision) {
      QualityDecision.accept => const <String>[],
      QualityDecision.reject => const <String>[
        'Ảnh có vẻ là răng hoặc không thấy lưỡi rõ. Hãy chụp lại lưỡi.',
      ],
      QualityDecision.uncertain => const <String>[
        'Chưa chắc đây là ảnh lưỡi. Hãy chụp rõ toàn bộ lưỡi.',
      ],
    };

    return QualityResult(
      decision: decision,
      reasons: reasons,
      probabilities: <double>[1.0 - tongue, tongue],
    );
  }

  @override
  void close() => runner.close();
}

/// 8-class automated IQA model based on MobileNetV3-Small (available_labels_001 run).
/// Evaluates multi-label Sigmoid predictions against calibrated thresholds.
class MobileNetV3AutoQuality implements TongueImageQuality {
  final TensorRunner runner;
  final List<double> thresholds;
  final int size;

  MobileNetV3AutoQuality({
    required this.runner,
    required this.thresholds,
    this.size = 224,
  });

  static const List<String> classNames = <String>[
    'no_tongue',
    'incomplete_tongue',
    'tilted_image',
    'occluded',
    'blurred',
    'underexposed',
    'overexposed',
    'good_quality',
  ];

  static const List<String> _rejectionMessages = <String>[
    'Không phát hiện lưỡi rõ ràng',
    'Lưỡi chưa nằm trọn trong khung hình',
    'Ảnh bị nghiêng hoặc sai hướng',
    'Lưỡi bị che khuất bởi răng hoặc môi',
    'Ảnh bị mờ nhoè, hãy giữ chắc tay khi chụp',
    'Ảnh bị thiếu sáng, quá tối',
    'Ảnh bị chói hoặc lóa sáng',
  ];

  @override
  Future<QualityResult> assess(RgbImage image) async {
    final input = VisionPreprocessing.letterbox(image, size, imagenet: true);
    final output = await runner.run(
      input.values,
      Int32List.fromList(<int>[1, 3, size, size]),
    );
    return evaluateLogits(output.values, thresholds);
  }

  static QualityResult evaluateLogits(
    Float32List logits,
    List<double> thresholds,
  ) {
    if (logits.length != 8 || logits.any((value) => !value.isFinite)) {
      throw ArgumentError('Expected eight finite image-quality logits');
    }

    final p = List<double>.generate(
      8,
      (i) => 1.0 / (1.0 + math.exp(-logits[i].clamp(-50.0, 50.0))),
      growable: false,
    );

    final flags = List<bool>.generate(
      8,
      (i) => p[i] >= (i < thresholds.length ? thresholds[i] : 0.5),
      growable: false,
    );

    final reasons = <String>[];
    for (var i = 0; i < 7; i++) {
      if (flags[i]) {
        reasons.add(_rejectionMessages[i]);
      }
    }

    // Good quality flag is at index 7.
    final isGood = flags[7] && reasons.isEmpty;
    final QualityDecision decision;
    if (isGood) {
      decision = QualityDecision.accept;
    } else if (reasons.isNotEmpty) {
      decision = QualityDecision.reject;
    } else {
      decision = QualityDecision.uncertain;
      reasons.add('Ảnh chưa đạt điều kiện đánh giá chất lượng tự động');
    }

    return QualityResult(
      decision: decision,
      reasons: reasons,
      probabilities: p,
    );
  }

  @override
  void close() => runner.close();
}
