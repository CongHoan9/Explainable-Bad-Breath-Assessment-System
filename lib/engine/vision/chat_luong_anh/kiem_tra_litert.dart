import 'dart:math' as math;
import 'dart:typed_data';

import '../kenh_litert.dart';
import '../kieu_du_lieu_thi_giac.dart';
import '../tien_xu_ly_anh_thi_giac.dart';
import 'chi_so_ky_thuat.dart';
import 'mobilenet_v3.dart';

abstract final class LiteRtPhotoQuality {
  static const _qualityThresholds = [0.5, 0.9, 0.5, 0.5, 0.3, 0.5, 0.5, 0.5];

  static Future<QualityResult> assess(RgbImage image) async {
    final input = VisionPreprocessing.letterbox(
      image,
      224,
      imagenet: true,
      channelsLast: true,
    );
    final logits = await LiteRtRuntime.channel.invokeMethod<Float32List>(
      'assessQuality',
      {'values': input.values},
    );
    if (logits == null ||
        logits.length != 8 ||
        logits.any((value) => !value.isFinite)) {
      throw StateError('Invalid photo quality logits');
    }
    return MobileNetV3AutoQuality.evaluateLogits(logits, _qualityThresholds);
  }

  // Kiểm tra riêng độ nét và ánh sáng trên bề mặt lưỡi.
  static Future<QualityResult> assessImportedPhoto(
    RgbImage image,
    TongueMasks masks,
    Detection detection,
    QualityResult wholePhoto, {
    required bool independentlyVerified,
  }) async {
    final box = detection.box;
    final features = TechnicalPhotoQuality.features(image, tongue: masks);
    final issues = <String>[
      if (math.min(box.width, box.height) < 64)
        'Vùng lưỡi quá nhỏ để phân tích rêu.',
      if (features['blur_laplacian']! < TechnicalPhotoQuality.minSharpness)
        'Bề mặt lưỡi chưa đủ nét để phân tích rêu.',
      if (!TechnicalPhotoQuality.hasUsableLighting(features))
        'Vùng lưỡi quá tối hoặc bị lóa. Hãy chọn ảnh có ánh sáng đều.',
    ];
    if (issues.isNotEmpty) {
      return QualityResult(decision: QualityDecision.reject, reasons: issues);
    }
    // Khi đã xác nhận có lưỡi, bỏ qua cảnh báo do nền ảnh.
    if (independentlyVerified) {
      return const QualityResult(decision: QualityDecision.accept, reasons: []);
    }
    if (wholePhoto.decision == QualityDecision.accept) return wholePhoto;

    final (crop, _) = VisionPreprocessing.crop(image, box, 0.24);
    final corrected = VisionPreprocessing.balanceExposure(
      crop,
      features['mean_brightness']!,
    );
    final reviewed = await assess(corrected);
    if (reviewed.decision == QualityDecision.accept) return reviewed;

    // Ảnh cắt dễ bị báo sai khung. Vẫn kiểm tra lỗi bề mặt ở cả hai lượt.
    final framingOnly = [wholePhoto, reviewed].every((result) {
      final p = result.probabilities;
      return p[3] < _qualityThresholds[3] &&
          p[4] < _qualityThresholds[4] &&
          p[5] < _qualityThresholds[5] &&
          p[6] < _qualityThresholds[6];
    });
    if (wholePhoto.decision == QualityDecision.uncertain &&
        framingOnly &&
        detection.confidence >= 0.8) {
      return QualityResult(
        decision: QualityDecision.accept,
        reasons: const [],
        probabilities: reviewed.probabilities,
      );
    }
    if (reviewed.decision != QualityDecision.reject &&
        wholePhoto.decision == QualityDecision.reject) {
      return wholePhoto;
    }
    return reviewed;
  }
}
