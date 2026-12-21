import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'diem_goi_y_reu_luoi_litert.dart';
import 'kiem_tra_goi_mo_hinh.dart';
import 'hinh_hoc_luoi.dart';
import 'bo_chuyen_doi_mo_hinh_luoi.dart';
import 'tien_xu_ly_anh_thi_giac.dart';
import 'kieu_du_lieu_thi_giac.dart';

/// Gọi LiteRT trên Android để phân vùng lưỡi và ước tính rêu.
class LiteRtMobileSamPipeline {
  static const _channel = MethodChannel('com.example.mobileapp/litert_runtime');
  static const _inputSize = 1024;
  static const _maskSize = 256;
  static const _threshold = 0.4;
  static const _bundleReference = ModelBundlePolicy.litertMobileSam;
  static const _qualityThresholds = [0.5, 0.9, 0.5, 0.5, 0.3, 0.5, 0.5, 0.5];

  const LiteRtMobileSamPipeline();

  /// Bật localizationOnly để xem đường viền trước khi đo rêu.
  Future<TongueAnalysis> analyze(
    RgbImage image, {
    TongueLandmarks? landmarks,
    bool importedPhoto = false,
    bool localizationOnly = false,
    bool independentlyVerified = false,
    (Detection, TongueMasks)? localizedTongue,
    double localizationMs = 0,
  }) async {
    final timings = <String, double>{};
    QualityResult? quality;
    Detection? detection;
    TongueMasks? masks;
    try {
      final stopwatch = Stopwatch()..start();
      if (!localizationOnly) {
        quality = await _assessQuality(image);
        timings['MobileNetV3-Small (IQA)'] =
            stopwatch.elapsedMicroseconds / 1000.0;
        stopwatch.reset();
      }

      // Dùng lại vùng lưỡi đã xác định để tránh chạy mô hình lần nữa.
      if (localizedTongue != null) {
        (detection, masks) = localizedTongue;
        timings['Mobile U-Net (tongue)'] = localizationMs;
      } else {
        final input = VisionPreprocessing.letterbox(
          image,
          _inputSize,
          imagenet: true,
          channelsLast: true,
        );
        final probabilities = await _channel.invokeMethod<Float32List>(
          'detectTongue',
          {'values': input.values},
        );
        if (probabilities == null ||
            probabilities.length != _maskSize * _maskSize ||
            probabilities.any((value) => !value.isFinite)) {
          throw StateError('Invalid MobileSAMv2 probability map');
        }

        (detection, masks) = _restoreMask(image, input.geometry, probabilities);
        timings['MobileSAMv2 (LiteRT)'] =
            stopwatch.elapsedMicroseconds / 1000.0;
      }
      if (detection == null || masks == null) {
        return TongueAnalysis(
          status: AnalysisStatus.rejected,
          message:
              'Không xác định được lưỡi trong ảnh. Hãy chụp rõ toàn bộ lưỡi.',
          quality: quality,
          modelReference: _bundleReference,
          timingsMs: timings,
        );
      }
      if (importedPhoto && quality != null) {
        stopwatch.reset();
        quality = await _assessImportedPhoto(
          image,
          masks,
          detection,
          quality,
          independentlyVerified: independentlyVerified,
        );
        timings['Kiểm tra vùng lưỡi'] = stopwatch.elapsedMicroseconds / 1000.0;
      }
      if (quality != null && quality.decision != QualityDecision.accept) {
        return TongueAnalysis(
          status: quality.decision == QualityDecision.reject
              ? AnalysisStatus.rejected
              : AnalysisStatus.uncertain,
          message: quality.reasons.join('. '),
          quality: quality,
          detection: detection,
          masks: masks,
          modelReference: _bundleReference,
          timingsMs: timings,
        );
      }
      final analysis = TongueAnalysis(
        status: AnalysisStatus.needsLandmarks,
        message: 'Đã nhận diện lưỡi. Hãy xác nhận hai mốc gốc và đầu lưỡi.',
        detection: detection,
        quality: quality,
        masks: masks,
        modelReference: _bundleReference,
        timingsMs: timings,
      );
      if (localizationOnly) return analysis;
      final coated = await analyzeCoating(image, analysis);
      return landmarks?.confirmed == true
          ? complete(coated, landmarks!)
          : coated;
    } on MissingPluginException {
      return _unavailable;
    } on PlatformException catch (error) {
      if (error.code == 'TONGUE_RUNTIME_UNAVAILABLE') return _unavailable;
      return _failed(quality, detection, masks, timings);
    } on StateError {
      return _failed(quality, detection, masks, timings);
    }
  }

  /// Ghi nhãn rêu trên bản sao để giữ nguyên mặt nạ ban đầu.
  Future<TongueAnalysis> analyzeCoating(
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

  static Future<QualityResult> _assessQuality(RgbImage image) async {
    final input = VisionPreprocessing.letterbox(
      image,
      224,
      imagenet: true,
      channelsLast: true,
    );
    final logits = await _channel.invokeMethod<Float32List>('assessQuality', {
      'values': input.values,
    });
    if (logits == null ||
        logits.length != 8 ||
        logits.any((value) => !value.isFinite)) {
      throw StateError('Invalid photo quality logits');
    }
    return MobileNetV3AutoQuality.evaluateLogits(logits, _qualityThresholds);
  }

  // Kiểm tra riêng độ nét và ánh sáng trên bề mặt lưỡi.
  static Future<QualityResult> _assessImportedPhoto(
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
    final reviewed = await _assessQuality(corrected);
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

  static const _unavailable = TongueAnalysis(
    status: AnalysisStatus.modelsUnavailable,
    message: 'Chưa thể kiểm tra ảnh lưỡi trên thiết bị này.',
    modelReference: _bundleReference,
  );

  static TongueAnalysis _failed(
    QualityResult? quality,
    Detection? detection,
    TongueMasks? masks,
    Map<String, double> timings,
  ) => TongueAnalysis(
    status: AnalysisStatus.error,
    message: masks == null
        ? 'Chưa phân tích được ảnh này. Hãy thử với ảnh khác.'
        : 'Đã xác định được lưỡi nhưng chưa phân tích được vùng rêu. Hãy thử lại.',
    quality: quality,
    detection: detection,
    masks: masks,
    modelReference: _bundleReference,
    timingsMs: timings,
  );

  // Loại phần đệm và đưa mặt nạ về tọa độ ảnh gốc.
  static (Detection?, TongueMasks?) _restoreMask(
    RgbImage image,
    LetterboxGeometry geometry,
    Float32List probabilities,
  ) {
    const cellSize = _inputSize ~/ _maskSize;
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
      _inputSize,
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

    final output = await _channel.invokeMapMethod<String, Object>(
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

  /// Chia sáu vùng theo mốc đã chọn, yêu cầu chọn lại nếu lưới không hợp lệ.
  TongueAnalysis complete(TongueAnalysis analysis, TongueLandmarks landmarks) {
    final masks = analysis.masks;
    if (masks == null ||
        (analysis.status != AnalysisStatus.needsLandmarks &&
            analysis.status != AnalysisStatus.accepted)) {
      return analysis;
    }
    try {
      final confirmed = landmarks.copyWith(confirmed: true);
      return analysis.copyWith(
        status: AnalysisStatus.accepted,
        message: 'Đã phân vùng lưỡi và tính độ phủ rêu A–F.',
        partition: TongueGeometry.partition(masks, confirmed),
        landmarks: confirmed,
      );
    } on ArgumentError catch (error) {
      return analysis.copyWith(
        status: AnalysisStatus.needsLandmarks,
        message:
            error.message?.toString() ??
            'Cần chọn lại hai mốc gốc và đầu lưỡi.',
        clearPartition: true,
        clearLandmarks: true,
      );
    }
  }
}
