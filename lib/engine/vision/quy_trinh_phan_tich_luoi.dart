import 'dart:typed_data';

import 'do_phu_reu/do_phu_theo_vung.dart';
import 'hinh_hoc_luoi.dart';
import 'phan_doan_luoi/mobile_unet.dart';
import 'tien_xu_ly_anh_thi_giac.dart';
import 'kieu_du_lieu_thi_giac.dart';

/// Tìm viền lưỡi bằng ONNX và dùng mô hình ba lớp khi cần.
class ThreeModelTonguePipeline {
  static const minimumContourBoxIoU = 0.45;

  final TongueDetector detector;
  final TongueImageQuality quality;
  final TongueSegmenter segmenter;
  final TongueSegmenter? wholeTongueSegmenter;
  final bool segmentationUsesRoi;
  final double padding;
  final String modelReference;

  ThreeModelTonguePipeline({
    required this.detector,
    required this.quality,
    required this.segmenter,
    this.wholeTongueSegmenter,
    this.segmentationUsesRoi = true,
    this.padding = 0.08,
    this.modelReference = 'confirmed_only',
  });

  Future<(Detection, TongueMasks)?> localizeVerifiedTongue(
    RgbImage image,
    Detection verified, {
    bool refineContour = true,
  }) async {
    final model = wholeTongueSegmenter;
    if (model == null) return null;
    try {
      final (
        original,
        combined,
      ) = refineContour && model is MobileUNetSegmenter && model.classes == 2
          ? await model.segmentWithHorizontalFlip(image)
          : (await model.segment(image), null);
      var masks = TongueGeometry.clean(original, preferredBox: verified.box);
      final initialBounds = TongueGeometry.bounds(masks);
      if (initialBounds == null ||
          initialBounds.iou(verified.box) < minimumContourBoxIoU) {
        return null;
      }
      PixelBox bounds = initialBounds;
      if (combined != null && combined.labels.any((label) => label > 0)) {
        final candidate = TongueGeometry.clean(
          combined,
          preferredBox: verified.box,
        );
        final candidateBounds = TongueGeometry.bounds(candidate)!;
        if (_preservesExtent(bounds, candidateBounds) &&
            candidateBounds.iou(verified.box) >= minimumContourBoxIoU) {
          masks = candidate;
          bounds = candidateBounds;
        }
      }
      // Refine from a padded crop, retaining the full base-to-tip extent.
      for (var pass = 0; refineContour && pass < 2; pass++) {
        TongueMasks candidate;
        try {
          final (crop, roi) = VisionPreprocessing.crop(image, bounds, 0.18);
          final part = TongueGeometry.clean(await model.segment(crop));
          final restored = Uint8List(image.width * image.height);
          for (var y = 0; y < part.height; y++) {
            final start = (roi.top + y) * image.width + roi.left;
            restored.setRange(
              start,
              start + part.width,
              part.labels,
              y * part.width,
            );
          }
          candidate = TongueGeometry.clean(
            TongueMasks(
              width: image.width,
              height: image.height,
              labels: restored,
            ),
          );
        } catch (_) {
          // A failed refinement preserves the preceding full-length surface mask.
          break;
        }
        final refined = TongueGeometry.bounds(candidate);
        if (refined == null) break;
        var originalPixels = 0;
        var retainedPixels = 0;
        for (var i = 0; i < masks.labels.length; i++) {
          if (masks.labels[i] == 0) continue;
          originalPixels++;
          if (candidate.labels[i] > 0) retainedPixels++;
        }
        if (retainedPixels < originalPixels * 0.98 ||
            !_preservesExtent(bounds, refined) ||
            refined.iou(verified.box) < minimumContourBoxIoU) {
          break;
        }
        final stable = refined.iou(bounds) >= 0.98;
        masks = candidate;
        bounds = refined;
        if (stable) break;
      }
      return (Detection(box: bounds, confidence: verified.confidence), masks);
    } catch (_) {
      return null;
    }
  }

  bool _preservesExtent(PixelBox original, PixelBox candidate) =>
      candidate.width >= original.width * .98 &&
      candidate.height >= original.height * .98;

  Future<TongueAnalysis> analyze(
    RgbImage image, {
    TongueLandmarks? landmarks,
    Detection? verifiedDetection,
    bool localizationOnly = false,
  }) async {
    final timings = <String, double>{};

    Future<T> measured<T>(String name, Future<T> Function() work) async {
      final sw = Stopwatch()..start();
      try {
        return await work();
      } finally {
        sw.stop();
        timings[name] = sw.elapsedMicroseconds / 1000.0;
      }
    }

    try {
      final detection =
          verifiedDetection ??
          await measured('YOLO11n', () => detector.detect(image));
      if (detection == null) {
        return TongueAnalysis(
          status: AnalysisStatus.rejected,
          message:
              'Không xác định được lưỡi trong ảnh. Hãy chụp rõ toàn bộ lưỡi.',
          modelReference: modelReference,
          timingsMs: timings,
        );
      }

      if (detection.box.left < 0 ||
          detection.box.top < 0 ||
          detection.box.right > image.width ||
          detection.box.bottom > image.height ||
          detection.box.width <= 0 ||
          detection.box.height <= 0) {
        throw StateError('Invalid detection bounding box');
      }

      QualityResult? qc;
      if (!localizationOnly) {
        qc = await measured<QualityResult>(
          'MobileNetV3-Small',
          () => quality.assess(image),
        );
        if (qc.decision != QualityDecision.accept) {
          final msg = qc.reasons.join('. ');
          return TongueAnalysis(
            status: qc.decision == QualityDecision.reject
                ? AnalysisStatus.rejected
                : AnalysisStatus.uncertain,
            message: msg.trim().isEmpty ? 'Chưa xác định được ảnh lưỡi' : msg,
            detection: detection,
            quality: qc,
            modelReference: modelReference,
            timingsMs: timings,
          );
        }
      }

      final (Detection, TongueMasks)? localized;
      if (localizationOnly) {
        localized = await measured(
          'Mobile U-Net (tongue)',
          () => localizeVerifiedTongue(image, detection),
        );
        if (localized == null) {
          return TongueAnalysis(
            status: AnalysisStatus.rejected,
            message: 'Chưa xác định chính xác vùng lưỡi. Hãy chụp hoặc chọn ảnh khác.',
            modelReference: modelReference,
            timingsMs: timings,
          );
        }
      } else {
        final masks = await measured(
          'Mobile U-Net 3-class',
          () => _segmentPhoto(image, detection.box),
        );
        localized = (detection, masks);
      }

      final result = TongueAnalysis(
        status: AnalysisStatus.needsLandmarks,
        message: 'Chọn gốc lưỡi rồi chọn đầu lưỡi để xác nhận hướng A–F.',
        detection: localized.$1,
        quality: qc,
        masks: localized.$2,
        modelReference: modelReference,
        timingsMs: timings,
      );
      return !localizationOnly && landmarks != null
          ? complete(result, landmarks)
          : result;
    } catch (e, stack) {
      assert(() {
        // ignore: avoid_print
        print('ThreeModelTonguePipeline error: $e\n$stack');
        return true;
      }());
      return TongueAnalysis(
        status: AnalysisStatus.error,
        message: 'Chưa phân tích được ảnh này. Hãy thử ảnh khác.',
        modelReference: modelReference,
        timingsMs: timings,
      );
    }
  }

  Future<TongueMasks> _segmentPhoto(RgbImage image, PixelBox box) async {
    if (!segmentationUsesRoi) {
      return TongueGeometry.clean(await segmenter.segment(image));
    }
    final (crop, bounds) = VisionPreprocessing.crop(image, box, padding);
    final part = await segmenter.segment(crop);
    final native = Uint8List(image.width * image.height);
    for (var y = 0; y < part.height; y++) {
      final start = (y + bounds.top) * image.width + bounds.left;
      native.setRange(start, start + part.width, part.labels, y * part.width);
    }
    return TongueGeometry.clean(
      TongueMasks(width: image.width, height: image.height, labels: native),
    );
  }

  Future<TongueAnalysis> analyzeCoating(
    RgbImage image,
    TongueAnalysis localization,
  ) async {
    final stopwatch = Stopwatch()..start();
    final segmented = await _segmentPhoto(image, localization.detection!.box);
    final existing = localization.masks!;
    final labels = Uint8List.fromList(existing.labels);
    for (var i = 0; i < labels.length; i++) {
      if (labels[i] != 0 && segmented.labels[i] == 2) labels[i] = 2;
    }
    return localization.copyWith(
      masks: TongueMasks(
        width: existing.width,
        height: existing.height,
        labels: labels,
      ),
      timingsMs: {
        ...localization.timingsMs,
        'Mobile U-Net 3-class': stopwatch.elapsedMicroseconds / 1000.0,
      },
    );
  }

  TongueAnalysis complete(TongueAnalysis result, TongueLandmarks landmarks) {
    if ((result.status != AnalysisStatus.needsLandmarks &&
            result.status != AnalysisStatus.accepted) ||
        result.quality?.decision != QualityDecision.accept ||
        result.masks == null) {
      return result.copyWith(
        status: AnalysisStatus.uncertain,
        message: 'Ảnh chưa qua đầy đủ bước kiểm tra',
      );
    }

    try {
      final sw = Stopwatch()..start();
      final partition = TongueCoverage.partition(result.masks!, landmarks);
      sw.stop();
      final nextTimings = Map<String, double>.from(result.timingsMs)
        ..['Geometric Partitioning + Pixel Counting'] =
            sw.elapsedMicroseconds / 1000.0;
      return result.copyWith(
        status: AnalysisStatus.accepted,
        message: 'Đã phân đoạn và tính độ phủ rêu A–F.',
        partition: partition,
        landmarks: landmarks,
        timingsMs: nextTimings,
      );
    } on ArgumentError catch (e) {
      return result.copyWith(
        status: AnalysisStatus.needsLandmarks,
        message:
            e.message?.toString() ?? 'Cần chọn lại hai mốc gốc và đầu lưỡi',
        clearPartition: true,
        clearLandmarks: true,
      );
    }
  }

  void close({bool closeDetector = true}) {
    try {
      if (closeDetector) detector.close();
    } finally {
      try {
        quality.close();
      } finally {
        try {
          segmenter.close();
        } finally {
          wholeTongueSegmenter?.close();
        }
      }
    }
  }
}
