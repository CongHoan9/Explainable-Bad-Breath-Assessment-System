import 'package:flutter/services.dart';

import 'chat_luong_anh/kiem_tra_litert.dart';
import 'do_phu_reu/do_phu_theo_vung.dart';
import 'kiem_tra_goi_mo_hinh.dart';
import 'kieu_du_lieu_thi_giac.dart';
import 'phan_doan_luoi/mobilesam_v2.dart';
import 'phan_doan_reu/mobilesam.dart';

/// Gọi LiteRT trên Android để phân vùng lưỡi và ước tính rêu.
class LiteRtMobileSamPipeline {
  static const _bundleReference = ModelBundlePolicy.litertMobileSam;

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
        quality = await LiteRtPhotoQuality.assess(image);
        timings['MobileNetV3-Small (IQA)'] =
            stopwatch.elapsedMicroseconds / 1000.0;
        stopwatch.reset();
      }

      // Dùng lại vùng lưỡi đã xác định để tránh chạy mô hình lần nữa.
      if (localizedTongue != null) {
        (detection, masks) = localizedTongue;
        timings['Mobile U-Net (tongue)'] = localizationMs;
      } else {
        (detection, masks) = await MobileSamV2Tongue.detect(image);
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
        quality = await LiteRtPhotoQuality.assessImportedPhoto(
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

  Future<TongueAnalysis> analyzeCoating(
    RgbImage image,
    TongueAnalysis localization,
  ) => MobileSamCoating.analyzeCoating(image, localization);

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
        partition: TongueCoverage.partition(masks, confirmed),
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
