import 'dart:math' as math;
import 'dart:typed_data';
import 'lightweight_tongue_quality_model.dart';

/// Dữ liệu kết quả sau khi nén và chuẩn hóa
class PreprocessedModelInput {
  final Int32List modelPixels;
  final int originalWidth;
  final int originalHeight;
  final double memorySavedPercent;
  final double preprocessingTimeMs;

  const PreprocessedModelInput({
    required this.modelPixels,
    required this.originalWidth,
    required this.originalHeight,
    required this.memorySavedPercent,
    required this.preprocessingTimeMs,
  });
}

/// =========================================================================
/// BỘ TIỀN XỬ LÝ & NÉN ẢNH LÂM SÀNG CHỐNG TRÀN BỘ NHỚ (OOM-SAFE PREPROCESSOR)
/// =========================================================================
/// Tuân thủ mục 17.3, 17.4.2 của Đề cương và docs/Gemini.md:
/// - Nén và hạ mẫu an toàn từ ảnh độ phân giải cao về kích thước chuẩn 192x192.
/// - Cắt trung tâm hình vuông (Aspect-Ratio Center Crop).
/// - Chuẩn hóa màu sắc Gray-World Chromatic Normalization (D65) in-place trên mảng phẳng 1D.
class ClinicalImagePreprocessor {
  const ClinicalImagePreprocessor._();

  static const int modelInputWidth = LightweightTongueQualityModel.processWidth;
  static const int modelInputHeight =
      LightweightTongueQualityModel.processHeight;
  static const int displayMaxDimension = 640;

  /// Tiền xử lý mảng pixel phẳng 1D từ kích thước gốc (origW x origH) về 192x192
  static PreprocessedModelInput processRawPixels(
    Int32List sourcePixels,
    int origW,
    int origH,
  ) {
    assert(origW > 0 && origH > 0, 'Kích thước ảnh gốc phải > 0');
    assert(
      sourcePixels.length >= origW * origH,
      'Mảng pixel gốc không đủ kích thước',
    );

    final sw = Stopwatch()..start();

    final edge = math.min(origW, origH);
    final xOffset = (origW - edge) ~/ 2;
    final yOffset = (origH - edge) ~/ 2;

    final outPixels = Int32List(modelInputWidth * modelInputHeight);
    for (var ty = 0; ty < modelInputHeight; ty++) {
      final sy = yOffset + ((ty * edge) ~/ modelInputHeight);
      final rowBase = sy * origW;
      final outRow = ty * modelInputWidth;
      for (var tx = 0; tx < modelInputWidth; tx++) {
        final sx = xOffset + ((tx * edge) ~/ modelInputWidth);
        outPixels[outRow + tx] = sourcePixels[rowBase + sx];
      }
    }

    applyColorNormalization(outPixels, modelInputWidth, modelInputHeight);

    sw.stop();
    final origBytes = origW * origH * 4;
    const modelBytes = modelInputWidth * modelInputHeight * 4;
    final memorySaved = ((origBytes - modelBytes) / origBytes) * 100.0;

    return PreprocessedModelInput(
      modelPixels: outPixels,
      originalWidth: origW,
      originalHeight: origH,
      memorySavedPercent: memorySaved,
      preprocessingTimeMs: sw.elapsedMicroseconds / 1000.0,
    );
  }

  /// Thuật toán Chuẩn hóa màu sắc (Gray-World White Balance Normalization)
  /// Biến đổi trực tiếp In-Place trên Int32List phẳng (Chuẩn Gemini.md Mục 1 & 2)
  @pragma('vm:prefer-inline')
  static void applyColorNormalization(
    Int32List pixels,
    int width,
    int height,
  ) {
    var sumR = 0;
    var sumG = 0;
    var sumB = 0;
    final total = width * height;

    for (var i = 0; i < total; i++) {
      final p = pixels[i];
      sumR += (p >> 16) & 0xFF;
      sumG += (p >> 8) & 0xFF;
      sumB += p & 0xFF;
    }

    if (sumR == 0 || sumG == 0 || sumB == 0) return;

    final avgR = sumR / total;
    final avgG = sumG / total;
    final avgB = sumB / total;
    final avgGray = (avgR + avgG + avgB) / 3.0;

    final scaleR = avgGray / avgR;
    final scaleG = avgGray / avgG;
    final scaleB = avgGray / avgB;

    for (var i = 0; i < total; i++) {
      final p = pixels[i];
      final a = (p >> 24) & 0xFF;
      final r = (((p >> 16) & 0xFF) * scaleR).clamp(0.0, 255.0).toInt();
      final g = (((p >> 8) & 0xFF) * scaleG).clamp(0.0, 255.0).toInt();
      final b = ((p & 0xFF) * scaleB).clamp(0.0, 255.0).toInt();

      pixels[i] = (a << 24) | (r << 16) | (g << 8) | b;
    }
  }
}
