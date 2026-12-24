import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../../model/du_lieu_bang_hoi.dart';
import '../giao_dien_bo_phan_tich.dart';
import '../danh_gia_nhanh_chat_luong_anh.dart';
import 'chay_mo_hinh_onnx.dart';
import 'hinh_hoc_luoi.dart';
import 'hien_thi_mat_na_luoi.dart';
import 'bo_chuyen_doi_mo_hinh_luoi.dart';
import 'xem_truoc_anh_luoi.dart';
import 'can_chinh_anh_luoi.dart';
import 'phan_loai_mau_reu_luoi.dart';
import 'kieu_du_lieu_thi_giac.dart';

typedef TongueRecognition = ({
  RecognizedTongueCapture? capture,
  String? message,
});

/// Kết quả kiểm tra ảnh trước khi xác nhận trục lưỡi.
class PostCaptureOnnxEvaluation {
  final CapturedTongueAnalysis snapshot;
  final EvaluationResult evaluation;
  final TongueLandmarks? suggestedLandmarks;
  final ContourExtraction? contour;
  final PartitionResult? previewPartition;
  final RegionDividerGeometry? previewDividers;
  final ui.Image? coatingOverlayImage;
  final bool isExperimental;
  final Map<String, double> technicalFeatures;

  const PostCaptureOnnxEvaluation({
    required this.snapshot,
    required this.evaluation,
    required this.suggestedLandmarks,
    required this.contour,
    required this.previewPartition,
    required this.previewDividers,
    required this.coatingOverlayImage,
    required this.isExperimental,
    required this.technicalFeatures,
  });

  void dispose() {
    snapshot.uiImage?.dispose();
    coatingOverlayImage?.dispose();
  }
}

/// Ảnh đã nhận diện kèm bản xem trước để chỉnh mốc.
class RecognizedTongueCapture {
  final CapturedTongueAnalysis snapshot;
  final ContourExtraction contour;
  final TongueLandmarks landmarks;
  final TonguePhotoPreview? preview;
  final bool directionDetected;

  const RecognizedTongueCapture({
    required this.snapshot,
    required this.contour,
    required this.landmarks,
    this.preview,
    this.directionDetected = false,
  });

  ui.Image? get capturedImage => snapshot.uiImage;

  bool containsTonguePoint(PixelPoint point) {
    final masks = snapshot.analysis.masks;
    if (masks == null ||
        !point.x.isFinite ||
        !point.y.isFinite ||
        point.x < 0 ||
        point.y < 0 ||
        point.x >= masks.width ||
        point.y >= masks.height) {
      return false;
    }
    return masks.labels[point.y.floor() * masks.width + point.x.floor()] > 0;
  }

  /// Luôn xoay từ ảnh gốc để tránh giảm độ nét sau nhiều lần chỉnh.
  Future<RecognizedTongueCapture?> rotatePreview(int degrees) async {
    if (degrees.abs() == 180) {
      return _prepare(
        snapshot,
        contour,
        landmarks.copyWith(base: landmarks.tip, tip: landmarks.base),
      );
    }
    final masks = snapshot.analysis.masks!;
    final grid = TongueGeometry.grid(masks, landmarks);
    final angle = math.atan2(grid.ax, grid.ay) + degrees * math.pi / 180;
    final cx = (landmarks.base.x + landmarks.tip.x) / 2;
    final cy = (landmarks.base.y + landmarks.tip.y) / 2;
    final x = math.sin(angle), y = math.cos(angle);
    // Trục chỉ cho biết hướng. Mặt nạ quyết định hai đầu vùng lưỡi.
    final length =
        math.min(
          math.min(cx, masks.width - cx) / math.max(x.abs(), 1e-9),
          math.min(cy, masks.height - cy) / math.max(y.abs(), 1e-9),
        ) *
        .90;
    if (length < 1) return null;
    return _prepare(
      snapshot,
      contour,
      TongueLandmarks(
        base: PixelPoint(cx - x * length, cy - y * length),
        tip: PixelPoint(cx + x * length, cy + y * length),
        useVisibleLimits: true,
        confirmed: false,
      ),
    );
  }

  Future<RecognizedTongueCapture?> resetPreview(TongueLandmarks initial) =>
      _prepare(snapshot, contour, initial);

  Future<RecognizedTongueCapture?> withPosteriorLine(
    PixelPoint first,
    PixelPoint second,
    PixelPoint tip,
  ) async {
    if (!containsTonguePoint(first) || !containsTonguePoint(second)) {
      return null;
    }
    final axis = TongueGeometry.fromPosteriorLine(first, second, tip);
    if (axis == null) return null;
    // Đường nối hai đầu rãnh có thể đi qua phần lõm ở cuống.
    return _adjust(axis);
  }

  Future<RecognizedTongueCapture?> withLandmarks(TongueLandmarks axis) async {
    if (!containsTonguePoint(axis.base)) return null;
    return _adjust(axis);
  }

  Future<RecognizedTongueCapture?> _adjust(TongueLandmarks axis) async {
    if (!containsTonguePoint(axis.tip)) {
      return null;
    }
    final dx = axis.tip.x - axis.base.x;
    final dy = axis.tip.y - axis.base.y;
    final length = math.sqrt(dx * dx + dy * dy);
    if (length < 2) return null;

    final masks = snapshot.analysis.masks!;
    var first = double.infinity;
    var last = double.negativeInfinity;
    for (var i = 0; i < masks.labels.length; i++) {
      if (masks.labels[i] == 0) continue;
      final projection =
          ((i % masks.width - axis.base.x) * dx +
              (i ~/ masks.width - axis.base.y) * dy) /
          length;
      first = math.min(first, projection);
      last = math.max(last, projection);
    }
    final endMargin = (last - first) * 0.30;
    if (-first > endMargin || last - length > endMargin) return null;
    return _prepare(snapshot, contour, axis);
  }

  static Future<RecognizedTongueCapture?> _prepare(
    CapturedTongueAnalysis snapshot,
    ContourExtraction contour,
    TongueLandmarks axis, {
    bool directionDetected = false,
  }) async {
    final masks = snapshot.analysis.masks!;
    final (partition, guides) = OnnxTonguePostCaptureEvaluator.recomputePreview(
      masks,
      axis,
    );
    if (partition == null) return null;

    final original = snapshot.uiImage?.clone();
    try {
      return RecognizedTongueCapture(
        snapshot: snapshot.copyWith(uiImage: original),
        contour: contour,
        landmarks: axis,
        directionDetected: directionDetected,
        preview: original == null
            ? null
            : TonguePhotoPreview.fromPhoto(
                original,
                contour,
                axis,
                guides: guides,
              ),
      );
    } catch (_) {
      original?.dispose();
      rethrow;
    }
  }

  void dispose() {
    preview?.dispose();
    capturedImage?.dispose();
  }
}

/// Ảnh, lớp rêu và số đo đã sẵn sàng để hiển thị kết quả.
class ConfirmedTongueCapture {
  final ui.Image? capturedImage;
  final ui.Image? overlayImage;
  final ui.Image? coatingOnlyOverlayImage;
  final TongueSegmentationModelOutput modelOutput;

  const ConfirmedTongueCapture({
    required this.capturedImage,
    required this.overlayImage,
    required this.coatingOnlyOverlayImage,
    required this.modelOutput,
  });

  void dispose() {
    capturedImage?.dispose();
    overlayImage?.dispose();
    coatingOnlyOverlayImage?.dispose();
  }
}

/// Kiểm tra chất lượng ảnh, xác định viền lưỡi và tính độ phủ rêu.
class OnnxTonguePostCaptureEvaluator {
  const OnnxTonguePostCaptureEvaluator._();

  static const double _minMaskCoverage = 0.04;
  static const double _maxMaskCoverage = 0.92;

  static const List<String> _regionLabels = <String>[
    'Vùng A · Cuống lưỡi trái',
    'Vùng B · Cuống lưỡi giữa',
    'Vùng C · Cuống lưỡi phải',
    'Vùng D · Thân/Đầu lưỡi trái',
    'Vùng E · Thân/Đầu lưỡi giữa',
    'Vùng F · Thân/Đầu lưỡi phải',
  ];

  static Future<PostCaptureOnnxEvaluation> evaluateAssetImage(
    String assetPath,
  ) async {
    final data = await rootBundle.load(assetPath);
    return evaluateImageBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      importedPhoto: true,
    );
  }

  static Future<PostCaptureOnnxEvaluation> evaluateImageBytes(
    Uint8List bytes, {
    bool importedPhoto = false,
  }) async {
    final (image, rgb) = await TonguePipelineRepository.decodeImageBytes(bytes);
    try {
      return await evaluateRgbImage(
        rgb,
        uiImage: image,
        importedPhoto: importedPhoto,
      );
    } catch (_) {
      image.dispose();
      rethrow;
    }
  }

  /// Bước đầu chỉ nhận diện lưỡi để người dùng kiểm tra hướng.
  static Future<TongueRecognition> recognizePhoto(Uint8List bytes) async {
    final (image, rgb) = await TonguePipelineRepository.decodeImageBytes(bytes);
    try {
      return await recognizeRgb(rgb, uiImage: image);
    } finally {
      image.dispose();
    }
  }

  static Future<TongueRecognition> recognizeRgb(
    RgbImage image, {
    ui.Image? uiImage,
  }) async {
    final snapshot = await TonguePipelineRepository.analyzeRgbImage(
      image,
      uiImage: uiImage,
      importedPhoto: true,
      verifyTongue: true,
      localizationOnly: true,
    );
    final analysis = snapshot.analysis;
    final masks = analysis.masks;
    if (analysis.detection == null ||
        masks == null ||
        !masks.labels.any((label) => label != 0) ||
        (analysis.status != AnalysisStatus.needsLandmarks &&
            analysis.status != AnalysisStatus.accepted)) {
      return (capture: null, message: analysis.message);
    }

    final directed = TongueMaskVisualizer.estimatePortraitLandmarks(
      masks,
      requireDirection: true,
    );
    final landmarks =
        directed ??
        TongueMaskVisualizer.estimatePortraitLandmarks(masks) ??
        TongueMaskVisualizer.suggestDefaultLandmarks(masks);
    final contour = TongueMaskVisualizer.extractTongueContour(masks);
    if (contour.normalizedPoints.length < 3) {
      return (
        capture: null,
        message: 'Chưa thấy rõ hướng của lưỡi. Hãy chọn ảnh thấy toàn bộ lưỡi, từ gốc đến đầu.',
      );
    }

    final capture = await RecognizedTongueCapture._prepare(
      snapshot,
      contour,
      landmarks,
      directionDetected: directed != null,
    );
    return (
      capture: capture,
      message: capture == null
          ? 'Chưa chia được đủ 6 vùng. Hãy chọn ảnh rõ toàn bộ lưỡi.'
          : null,
    );
  }

  /// Phân biệt ảnh cần chụp lại với lỗi có thể thử lại trên cùng ảnh.
  static Future<({ConfirmedTongueCapture? capture, String? retakeReason})>
  analyzeRecognizedCapture(RecognizedTongueCapture capture) async {
    final image = capture.capturedImage?.clone();
    final snapshot = capture.snapshot.copyWith(uiImage: image);
    try {
      final evaluation = evaluateAnalysis(
        snapshot.image,
        snapshot.analysis,
        importedPhoto: true,
      );
      if (!evaluation.isPassed) {
        return (capture: null, retakeReason: evaluation.rejectionReason);
      }
      final ready = snapshot.copyWith(
        analysis: snapshot.analysis.copyWith(
          quality: const QualityResult(
            decision: QualityDecision.accept,
            reasons: [],
          ),
        ),
      );
      final analyzed = await TonguePipelineRepository.analyzeCoating(ready);
      if (analyzed == null) return (capture: null, retakeReason: null);
      return (
        capture: await _completeCapture(
          analyzed,
          capture.landmarks,
          contour: capture.contour,
        ),
        retakeReason: null,
      );
    } finally {
      image?.dispose();
    }
  }

  static Future<PostCaptureOnnxEvaluation> evaluateRgbImage(
    RgbImage rgbImage, {
    ui.Image? uiImage,
    bool importedPhoto = false,
  }) async {
    final snapshot = await TonguePipelineRepository.analyzeRgbImage(
      rgbImage,
      uiImage: uiImage,
      importedPhoto: importedPhoto,
    );
    final experimental = TonguePipelineRepository.isExperimentalBundle;
    final masks = snapshot.analysis.masks;
    final features = TechnicalPhotoQuality.features(
      snapshot.image,
      tongue: importedPhoto ? masks : null,
    );
    final evalResult = evaluateAnalysis(
      snapshot.image,
      snapshot.analysis,
      features: features,
      importedPhoto: importedPhoto,
    );

    if (masks == null) {
      return PostCaptureOnnxEvaluation(
        snapshot: snapshot,
        evaluation: evalResult,
        suggestedLandmarks: null,
        contour: null,
        previewPartition: null,
        previewDividers: null,
        coatingOverlayImage: null,
        isExperimental: experimental,
        technicalFeatures: features,
      );
    }

    final contour = TongueMaskVisualizer.extractTongueContour(masks);
    final suggested = TongueMaskVisualizer.suggestDefaultLandmarks(masks);
    final (previewPartition, previewDividers) = recomputePreview(
      masks,
      suggested,
    );
    final coatingOverlay = uiImage != null && evalResult.isPassed
        ? await TongueMaskVisualizer.renderOverlayImage(
            masks,
            partition: previewPartition,
            showCoatingOverlay: true,
            showRegionTint: false,
          )
        : null;

    return PostCaptureOnnxEvaluation(
      snapshot: snapshot,
      evaluation: evalResult,
      suggestedLandmarks: suggested,
      contour: contour,
      previewPartition: previewPartition,
      previewDividers: previewDividers,
      coatingOverlayImage: coatingOverlay,
      isExperimental: experimental,
      technicalFeatures: features,
    );
  }

  /// Dựng lại lưới A–F khi thay đổi mốc cuống và chóp.
  static (PartitionResult?, RegionDividerGeometry) recomputePreview(
    TongueMasks masks,
    TongueLandmarks landmarks,
  ) {
    PartitionResult? partition;
    try {
      partition = TongueGeometry.partition(
        masks,
        landmarks.copyWith(confirmed: true),
      );
    } on ArgumentError {
      partition = null;
    }
    final dividers = TongueMaskVisualizer.extractRegionDividers(
      masks,
      landmarks,
      partition: partition,
    );
    return (partition, dividers);
  }

  /// Xác nhận mốc và chuẩn bị ảnh cho màn hình kết quả.
  static Future<ConfirmedTongueCapture?> confirmCapture(
    PostCaptureOnnxEvaluation evaluationState,
    TongueLandmarks landmarks,
  ) async {
    if (!evaluationState.evaluation.isPassed) return null;
    return _completeCapture(
      evaluationState.snapshot,
      landmarks,
      contour: evaluationState.contour,
    );
  }

  static Future<ConfirmedTongueCapture?> _completeCapture(
    CapturedTongueAnalysis snapshot,
    TongueLandmarks landmarks, {
    ContourExtraction? contour,
  }) async {
    final confirmedMarks = landmarks.copyWith(confirmed: true);
    final confirmedSnapshot = TonguePipelineRepository.confirm(
      snapshot,
      confirmedMarks,
    );
    final analysis = confirmedSnapshot.analysis;
    final masks = analysis.masks;
    final partition = analysis.partition;
    if (analysis.status != AnalysisStatus.accepted ||
        masks == null ||
        partition == null ||
        partition.coverage.length != 6) {
      return null;
    }
    final dividers = TongueMaskVisualizer.extractRegionDividers(
      masks,
      confirmedMarks,
      partition: partition,
    );
    final colorTimer = Stopwatch()..start();
    final coatingColor = await const TongueCoatingColorModel().estimate(
      confirmedSnapshot.image,
      masks,
      loadModel: () => MethodChannelOnnxTensorRunner.loadFromAsset(
        assetPath: TongueCoatingColorModel.assetPath,
        inputSize: TongueCoatingColorModel.inputSize,
      ),
    );
    colorTimer.stop();
    final expertTimer = Stopwatch()..start();
    // Không ép rêu đen hoặc xám vào một trong ba sắc trắng và vàng.
    final outsidePalette = coatingColor.status == CoatingColorStatus.estimated &&
        coatingColor.colors.any((c) => c == 'black' || c == 'grey');
    final expert = outsidePalette ? null : await TonguExpertModel.estimate(
      confirmedSnapshot.image,
      masks,
      loadModel: () => MethodChannelOnnxTensorRunner.loadFromAsset(
        assetPath: TonguExpertModel.assetPath,
        inputSize: TonguExpertModel.inputSize,
      ),
    );
    expertTimer.stop();
    final modelOutput = buildSegmentationOutput(
      analysis: analysis.copyWith(
        timingsMs: {
          ...analysis.timingsMs,
          'Coating color': colorTimer.elapsedMicroseconds / 1000,
          if (expert != null) 'TonguExpert': expertTimer.elapsedMicroseconds / 1000,
        },
      ),
      masks: masks,
      partition: partition,
      contour: contour ?? TongueMaskVisualizer.extractTongueContour(masks),
      dividers: dividers,
      isExperimental: TonguePipelineRepository.isExperimentalBundle,
      coatingColorEstimate: coatingColor,
      tongueExpert: expert,
    );

    final source = confirmedSnapshot.uiImage;
    ui.Image? capturedImage;
    ui.Image? overlayImage;
    ui.Image? rawOverlay;
    try {
      if (source == null) {
        return ConfirmedTongueCapture(
          capturedImage: null,
          overlayImage: null,
          coatingOnlyOverlayImage: null,
          modelOutput: modelOutput,
        );
      }

      final portrait = TonguePortrait.along(
        source.width,
        source.height,
        confirmedMarks,
        contour: modelOutput.contourPoints,
      );
      final upright = portrait.transform(modelOutput);
      if (!portrait.upright(upright.gridFrame)) return null;
      capturedImage = portrait.render(source);
      rawOverlay = await TongueMaskVisualizer.renderOverlayImage(
        masks,
        partition: partition,
        showCoatingOverlay: true,
        showRegionTint: false,
      );
      overlayImage = portrait.render(rawOverlay, overlay: true);
      return ConfirmedTongueCapture(
        capturedImage: capturedImage,
        overlayImage: overlayImage,
        coatingOnlyOverlayImage: null,
        modelOutput: upright,
      );
    } catch (_) {
      capturedImage?.dispose();
      overlayImage?.dispose();
      rethrow;
    } finally {
      rawOverlay?.dispose();
    }
  }

  /// Chuyển số đo chất lượng thành trạng thái và lý do chụp lại.
  static EvaluationResult evaluateAnalysis(
    RgbImage image,
    TongueAnalysis analysis, {
    Map<String, double>? features,
    bool importedPhoto = false,
  }) {
    final f =
        features ??
        TechnicalPhotoQuality.features(
          image,
          tongue: importedPhoto ? analysis.masks : null,
        );
    final blurLaplacian = f['blur_laplacian'] ?? 0.0;
    final darkFraction = f['dark_fraction'] ?? 0.0;
    final brightFraction = f['bright_fraction'] ?? 0.0;

    final sharpnessUiScore = (blurLaplacian / 2.5).clamp(0.0, 100.0);
    final estBrightness =
        f['mean_brightness'] ??
        ((1.0 - darkFraction) * 140.0 + brightFraction * 115.0).clamp(
          0.0,
          255.0,
        );

    final probabilities = analysis.quality?.probabilities;
    final autoIqa = probabilities != null && probabilities.length == 8
        ? probabilities
        : null;
    final isSharp =
        blurLaplacian >= TechnicalPhotoQuality.minSharpness &&
        (autoIqa?[4] ?? 0) < 0.3;
    final isLightingGood =
        TechnicalPhotoQuality.hasUsableLighting(f) &&
        (autoIqa?[5] ?? 0) < 0.5 &&
        (autoIqa?[6] ?? 0) < 0.5;

    if (analysis.status == AnalysisStatus.modelsUnavailable ||
        analysis.status == AnalysisStatus.error) {
      return EvaluationResult(
        isPassed: false,
        orientation: TongueOrientation.unknown,
        inFrameStatus: InFrameStatus.notDetected,
        alignment: AlignmentStatus.centered,
        completeness: CompletenessStatus.tooFar,
        isTongueDetected: analysis.detection != null && analysis.masks != null,
        isAlignedProperly: false,
        isFullCoverage: false,
        isCorrectOrientation: false,
        isSharp: isSharp,
        isLightingGood: isLightingGood,
        sharpnessScore: sharpnessUiScore,
        brightnessScore: estBrightness,
        coverageRatio: 0.0,
        statusTitle: 'Chưa thể phân tích ảnh',
        rejectionReason: analysis.message,
      );
    }

    if (analysis.masks == null ||
        analysis.detection == null ||
        !analysis.masks!.labels.any((label) => label > 0)) {
      final isUncertain = analysis.status == AnalysisStatus.uncertain;
      return EvaluationResult(
        isPassed: false,
        orientation: TongueOrientation.unknown,
        inFrameStatus: InFrameStatus.notDetected,
        alignment: AlignmentStatus.centered,
        completeness: CompletenessStatus.tooFar,
        isTongueDetected: false,
        isAlignedProperly: false,
        isFullCoverage: false,
        isCorrectOrientation: false,
        isSharp: isSharp,
        isLightingGood: isLightingGood,
        sharpnessScore: sharpnessUiScore,
        brightnessScore: estBrightness,
        coverageRatio: 0.0,
        statusTitle: isUncertain
            ? 'Chưa chắc chắn có lưỡi'
            : 'Không xác định được lưỡi',
        rejectionReason: analysis.message,
      );
    }

    final masks = analysis.masks!;
    final w = masks.width;
    final h = masks.height;
    var tonguePixels = 0;
    var sumX = 0;
    var sumY = 0;
    var minX = w;
    var maxX = 0;
    var minY = h;
    var maxY = 0;
    var leftEdge = 0;
    var rightEdge = 0;
    var topEdge = 0;
    var bottomEdge = 0;

    for (var i = 0; i < masks.labels.length; i++) {
      if (masks.labels[i] > 0) {
        final x = i % w;
        final y = i ~/ w;
        tonguePixels++;
        sumX += x;
        sumY += y;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
        if (x == 0) leftEdge++;
        if (x == w - 1) rightEdge++;
        if (y == 0) topEdge++;
        if (y == h - 1) bottomEdge++;
      }
    }

    final totalPixels = math.max(1, w * h);
    final coverageRatio = tonguePixels / totalPixels;
    final centroidX = tonguePixels > 0 ? (sumX / tonguePixels) / w : 0.5;
    final centroidY = tonguePixels > 0 ? (sumY / tonguePixels) / h : 0.5;
    final maskW = math.max(1, maxX - minX + 1);
    final maskH = math.max(1, maxY - minY + 1);
    final clipped =
        math.max(leftEdge, rightEdge) >= math.max(3, maskH * 0.05) ||
        math.max(topEdge, bottomEdge) >= math.max(3, maskW * 0.05);

    final orientation = maskW > maskH * 1.25
        ? TongueOrientation.rotatedHorizontal
        : TongueOrientation.normal;
    final isOrientationUsable = importedPhoto || (autoIqa?[2] ?? 0) < 0.5;

    final CompletenessStatus completeness;
    if ((importedPhoto && math.min(maskW, maskH) < 64) ||
        (!importedPhoto && coverageRatio < _minMaskCoverage)) {
      completeness = CompletenessStatus.tooFar;
    } else if (!importedPhoto && coverageRatio > _maxMaskCoverage) {
      completeness = CompletenessStatus.tooClose;
    } else {
      completeness = CompletenessStatus.optimalFullCoverage;
    }
    final isFullCoverage =
        completeness == CompletenessStatus.optimalFullCoverage && !clipped;

    final AlignmentStatus alignment;
    if (centroidX < 0.20) {
      alignment = AlignmentStatus.misalignedLeft;
    } else if (centroidX > 0.80) {
      alignment = AlignmentStatus.misalignedRight;
    } else if (centroidY < 0.20) {
      alignment = AlignmentStatus.misalignedTop;
    } else if (centroidY > 0.80) {
      alignment = AlignmentStatus.misalignedBottom;
    } else {
      alignment = AlignmentStatus.centered;
    }

    final isAlignedProperly =
        importedPhoto || alignment == AlignmentStatus.centered;
    final inFrame = isAlignedProperly && !clipped
        ? InFrameStatus.withinFrame
        : InFrameStatus.outOfBounds;

    final qualityPassed =
        analysis.quality?.decision == null ||
        analysis.quality?.decision == QualityDecision.accept;
    final isPassed =
        isFullCoverage &&
        isAlignedProperly &&
        isSharp &&
        isLightingGood &&
        isOrientationUsable &&
        qualityPassed;

    String title;
    String? reason;
    if (clipped) {
      title = 'Lưỡi bị cắt khỏi khung hình';
      reason = 'Hãy lùi camera để thấy trọn đường viền lưỡi rồi chụp lại.';
    } else if (!isFullCoverage && completeness == CompletenessStatus.tooFar) {
      title = 'Vùng lưỡi quá nhỏ';
      reason = importedPhoto
          ? 'Lưỡi quá nhỏ trong ảnh. Hãy chọn ảnh chụp gần hơn.'
          : 'Lưỡi chiếm diện tích quá nhỏ trong ảnh (${(coverageRatio * 100).round()}%). Hãy đưa camera lại gần hơn.';
    } else if (!isFullCoverage && completeness == CompletenessStatus.tooClose) {
      title = 'Chụp quá sát';
      reason = 'Lưỡi chiếm gần trọn khung hình. Hãy lùi camera nhẹ để thấy trọn biên lưỡi.';
    } else if (!isAlignedProperly) {
      title = 'Lưỡi lệch khỏi khung hình';
      reason = 'Vùng lưỡi nằm sát mép khung hình. Vui lòng căn lưỡi vào chính giữa rồi chụp lại.';
    } else if (!qualityPassed) {
      title = 'Đã thấy lưỡi, ảnh cần kiểm tra lại';
      reason = analysis.status == AnalysisStatus.uncertain
          ? 'Chưa đủ căn cứ để đo độ phủ rêu. Hãy chọn ảnh thấy rõ bề mặt lưỡi dưới ánh sáng đều.'
          : analysis.message;
    } else if (!isSharp) {
      title = 'Ảnh chụp bị mờ nét';
      reason =
          'Ảnh lưỡi bị mờ. Hãy giữ yên máy khi chụp lại hoặc chọn ảnh rõ hơn.';
    } else if (!isLightingGood) {
      title = 'Ánh sáng chưa đạt';
      reason = 'Ảnh quá tối hoặc bị lóa sáng mạnh. Hãy hướng về nguồn sáng đều và tránh flash trực diện.';
    } else {
      title = 'Đã nhận diện lưỡi và phân tích vùng rêu';
      reason = null;
    }

    return EvaluationResult(
      isPassed: isPassed,
      orientation: orientation,
      inFrameStatus: inFrame,
      alignment: alignment,
      completeness: completeness,
      isTongueDetected: true,
      isAlignedProperly: isAlignedProperly,
      isFullCoverage: isFullCoverage,
      isCorrectOrientation: isOrientationUsable,
      isSharp: isSharp,
      isLightingGood: isLightingGood,
      sharpnessScore: sharpnessUiScore,
      brightnessScore: estBrightness,
      coverageRatio: coverageRatio,
      centroidX: centroidX,
      centroidY: centroidY,
      statusTitle: title,
      rejectionReason: reason,
    );
  }

  static TongueSegmentationModelOutput buildSegmentationOutput({
    required TongueAnalysis analysis,
    required TongueMasks masks,
    required PartitionResult partition,
    required ContourExtraction contour,
    required RegionDividerGeometry dividers,
    required bool isExperimental,
    TongueCoatingColor? coatingColorEstimate,
    TonguExpertEstimate? tongueExpert,
  }) {
    final regions = List<TongueRegionWTCI>.generate(partition.coverage.length, (
      idx,
    ) {
      final cov = partition.coverage[idx];
      final pct = cov.coveragePercent.clamp(0.0, 100.0);
      return TongueRegionWTCI(
        regionIndex: idx,
        regionName: idx < _regionLabels.length
            ? _regionLabels[idx]
            : 'Vùng ${cov.name}',
        isBackRegion: idx < 3,
        coatingThicknessLevel: coveragePercentToLevel(pct),
        coatingCoveragePercentage: pct,
      );
    }, growable: false);

    final box = analysis.detection?.box;
    final normalizedBox = (box != null && masks.width > 0 && masks.height > 0)
        ? RectFNormalized(
            left: (box.left / masks.width).clamp(0.0, 1.0),
            top: (box.top / masks.height).clamp(0.0, 1.0),
            right: (box.right / masks.width).clamp(0.0, 1.0),
            bottom: (box.bottom / masks.height).clamp(0.0, 1.0),
          )
        : const RectFNormalized();

    final probs = analysis.quality?.probabilities;
    final verifierConf = (probs != null && probs.length == 2) ? probs[1] : null;
    final detConf = analysis.detection?.confidence;
    final combinedConfidence = (verifierConf != null && detConf != null)
        ? math.min(verifierConf, detConf)
        : (verifierConf ?? detConf ?? 0.90);

    var totalScore = 0;
    for (final r in regions) {
      totalScore += r.coatingThicknessLevel;
    }

    return TongueSegmentationModelOutput(
      contourPoints: contour.normalizedPoints,
      svgPath: contour.svgPath,
      boundingBox: normalizedBox,
      regions: regions,
      dividerPolylines: dividers.dividerPolylines,
      gridFrame: dividers.gridFrame,
      regionCentroids: dividers.regionCentroids,
      regionOutlines: TongueMaskVisualizer.extractRegionOutlines(
        masks.width,
        masks.height,
        partition,
      ),
      totalScoreWTCI: totalScore,
      totalCoveragePercent: partition.total.coveragePercent.clamp(0.0, 100.0),
      posteriorCoveragePercent: partition.posteriorCoveragePercent,
      confidenceScore: combinedConfidence,
      isExperimentalModel: isExperimental,
      timingsMs: analysis.timingsMs,
      coatingColorEstimate: coatingColorEstimate,
      tongueExpert: tongueExpert,
    );
  }

  @pragma('vm:prefer-inline')
  static int coveragePercentToLevel(double coveragePercent) {
    if (coveragePercent < 5.0) return 0;
    if (coveragePercent < 33.0) return 1;
    if (coveragePercent < 66.0) return 2;
    return 3;
  }
}

/// Cung cấp kết quả đã xác nhận cho bước đánh giá.
class OnnxTongueAnalyzer extends ITongueAnalyzer {
  @override
  String get modelName => 'BreathCare Tongue Pipeline';

  @override
  bool get isHardwareAccelerated => TonguePipelineRepository.isUsingNativeOnnx;

  @override
  CameraQualityAssessment assessFrameQuality(
    Uint8List frameLuminance,
    int width,
    int height,
  ) {
    return const CameraQualityAssessment(
      isSharp: true,
      sharpnessScore: 90.0,
      isLightingGood: true,
      brightnessScore: 145.0,
      isAlignedProperly: true,
      alignmentMessage: 'Sẵn sàng chụp · Ảnh sẽ được kiểm tra sau khi chụp',
      isStable: true,
    );
  }

  @override
  EvaluationResult assessPostCapture(Int32List pixels, int width, int height) {
    return LightweightTongueQualityModel.evaluatePixels(pixels, width, height);
  }

  @override
  List<TongueRegionWTCI> analyzeTongueCoating(
    Uint8List imageBytes, {
    int width = 512,
    int height = 512,
  }) => const <TongueRegionWTCI>[];
}
