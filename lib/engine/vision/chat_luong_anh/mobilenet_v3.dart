import 'dart:math' as math;
import 'dart:typed_data';

import '../kieu_du_lieu_thi_giac.dart';
import '../tien_xu_ly_anh_thi_giac.dart';

/// Phân biệt ảnh có lưỡi và không có lưỡi bằng hai xác suất.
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

/// MobileNetV3 kiểm tra tám nhãn chất lượng ảnh theo ngưỡng riêng.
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
