import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'phan_vung_litert_mobilesam.dart';
import 'kiem_tra_goi_mo_hinh.dart';
import 'quy_trinh_phan_tich_luoi.dart';
import 'hinh_hoc_luoi.dart';
import 'bo_chuyen_doi_mo_hinh_luoi.dart';
import 'kieu_du_lieu_thi_giac.dart';

/// Chuyển dữ liệu giữa Dart và ONNX Runtime trên Android.
class MethodChannelOnnxTensorRunner implements TensorRunner {
  static const MethodChannel _channel = MethodChannel(
    'com.example.mobileapp/onnx_runtime',
  );

  final String sessionKey;
  final int inputSize;

  MethodChannelOnnxTensorRunner({
    required this.sessionKey,
    required this.inputSize,
  });

  static Future<bool> isAvailable() async {
    try {
      final res = await _channel.invokeMethod<bool>('ping');
      return res == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<MethodChannelOnnxTensorRunner> loadFromAsset({
    required String assetPath,
    required int inputSize,
  }) async {
    final sessionKey = await _channel.invokeMethod<String>(
      'loadSession',
      <String, Object>{'assetPath': assetPath, 'inputSize': inputSize},
    );
    if (sessionKey == null || sessionKey.isEmpty) {
      throw StateError('Failed to create ONNX session for $assetPath');
    }
    return MethodChannelOnnxTensorRunner(
      sessionKey: sessionKey,
      inputSize: inputSize,
    );
  }

  @override
  Future<TensorData> run(Float32List values, Int32List shape) async {
    final res = await _channel.invokeMapMethod<String, dynamic>(
      'runSession',
      <String, Object>{
        'sessionKey': sessionKey,
        'values': values,
        'shape': shape,
      },
    );
    if (res == null) {
      throw StateError('Empty ONNX inference response for $sessionKey');
    }
    final valuesRaw = res['values'];
    final shapeRaw = res['shape'];
    final outValues = valuesRaw is Float32List
        ? valuesRaw
        : Float32List.fromList(
            (valuesRaw as List).cast<num>().map((v) => v.toDouble()).toList(),
          );
    final outShape = shapeRaw is Int32List
        ? shapeRaw
        : Int32List.fromList(
            (shapeRaw as List).cast<num>().map((v) => v.toInt()).toList(),
          );
    return TensorData(values: outValues, shape: outShape);
  }

  @override
  void close() {
    _channel.invokeMethod<void>('closeSession', <String, Object>{
      'sessionKey': sessionKey,
    });
  }
}

/// Pure-Dart fallback TensorRunner suite so that the 3-model pipeline architecture
/// (YOLO11n -> MobileNetV3-Small -> Mobile U-Net 3-class -> TongueGeometry)
/// executes seamlessly on Windows/Web/iOS/Test when Android native ONNX Runtime is absent.
class FallbackYolo11nRunner implements TensorRunner {
  final int inputSize;
  FallbackYolo11nRunner(this.inputSize);

  @override
  Future<TensorData> run(Float32List values, Int32List shape) async {
    final plane = inputSize * inputSize;
    var minX = inputSize, maxX = -1, minY = inputSize, maxY = -1;
    var count = 0;

    for (var y = 0; y < inputSize; y++) {
      final row = y * inputSize;
      for (var x = 0; x < inputSize; x++) {
        final idx = row + x;
        final r = values[idx] * 255.0;
        final g = values[plane + idx] * 255.0;
        final b = values[2 * plane + idx] * 255.0;
        final lum = 0.299 * r + 0.587 * g + 0.114 * b;
        final isTongue =
            (r >= 85 && r > g + 14 && r > b + 18 && lum >= 42 && lum <= 228) ||
            (lum >= 125 && (r - g).abs() <= 24 && r > b + 12);
        if (isTongue) {
          count++;
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }

    final coverage = count / plane;
    if (coverage < 0.04 || maxX <= minX || maxY <= minY) {
      return TensorData(
        values: Float32List(6),
        shape: Int32List.fromList(<int>[1, 1, 6]),
      );
    }

    final conf = (0.65 + coverage.clamp(0.0, 0.30)).clamp(0.0, 0.98);
    return TensorData(
      values: Float32List.fromList(<double>[
        minX.toDouble(),
        minY.toDouble(),
        maxX.toDouble(),
        maxY.toDouble(),
        conf,
        0.0,
      ]),
      shape: Int32List.fromList(<int>[1, 1, 6]),
    );
  }

  @override
  void close() {}
}

class FallbackMobileNetAutoQualityRunner implements TensorRunner {
  final int inputSize;
  FallbackMobileNetAutoQualityRunner(this.inputSize);

  static const List<double> _mean = <double>[0.485, 0.456, 0.406];
  static const List<double> _std = <double>[0.229, 0.224, 0.225];

  @override
  Future<TensorData> run(Float32List values, Int32List shape) async {
    final plane = inputSize * inputSize;
    var tonguePixels = 0;
    for (var i = 0; i < plane; i++) {
      final r = ((values[i] * _std[0]) + _mean[0]) * 255.0;
      final g = ((values[plane + i] * _std[1]) + _mean[1]) * 255.0;
      final b = ((values[2 * plane + i] * _std[2]) + _mean[2]) * 255.0;
      final lum = 0.299 * r + 0.587 * g + 0.114 * b;
      if ((r >= 85 && r > g + 14 && r > b + 18 && lum >= 42 && lum <= 228) ||
          (lum >= 125 && (r - g).abs() <= 24 && r > b + 12)) {
        tonguePixels++;
      }
    }
    final ratio = tonguePixels / plane;
    final isGood = ratio >= 0.05;
    final logits = Float32List(8);
    logits[0] = isGood ? -5.0 : 4.0;
    logits[1] = -5.0;
    logits[2] = -5.0;
    logits[3] = -5.0;
    logits[4] = -5.0;
    logits[5] = -5.0;
    logits[6] = -5.0;
    logits[7] = isGood ? 4.0 : -4.0;
    return TensorData(values: logits, shape: Int32List.fromList(<int>[1, 8]));
  }

  @override
  void close() {}
}

class FallbackMobileNetVerifierRunner implements TensorRunner {
  final int inputSize;
  FallbackMobileNetVerifierRunner(this.inputSize);

  static const List<double> _mean = <double>[0.485, 0.456, 0.406];
  static const List<double> _std = <double>[0.229, 0.224, 0.225];

  @override
  Future<TensorData> run(Float32List values, Int32List shape) async {
    final plane = inputSize * inputSize;
    var tonguePixels = 0;
    for (var i = 0; i < plane; i++) {
      final r = ((values[i] * _std[0]) + _mean[0]) * 255.0;
      final g = ((values[plane + i] * _std[1]) + _mean[1]) * 255.0;
      final b = ((values[2 * plane + i] * _std[2]) + _mean[2]) * 255.0;
      final lum = 0.299 * r + 0.587 * g + 0.114 * b;
      if ((r >= 85 && r > g + 14 && r > b + 18 && lum >= 42 && lum <= 228) ||
          (lum >= 125 && (r - g).abs() <= 24 && r > b + 12)) {
        tonguePixels++;
      }
    }
    final ratio = tonguePixels / plane;
    final tongueLogit = ratio >= 0.05 ? 3.8 : -3.5;
    final nonTongueLogit = -tongueLogit;
    return TensorData(
      values: Float32List.fromList(<double>[nonTongueLogit, tongueLogit]),
      shape: Int32List.fromList(<int>[1, 2]),
    );
  }

  @override
  void close() {}
}

class FallbackMobileUNetRunner implements TensorRunner {
  final int inputSize;
  FallbackMobileUNetRunner(this.inputSize);

  static const List<double> _mean = <double>[0.485, 0.456, 0.406];
  static const List<double> _std = <double>[0.229, 0.224, 0.225];

  @override
  Future<TensorData> run(Float32List values, Int32List shape) async {
    final plane = inputSize * inputSize;
    final out = Float32List(3 * plane);

    for (var i = 0; i < plane; i++) {
      final r = ((values[i] * _std[0]) + _mean[0]) * 255.0;
      final g = ((values[plane + i] * _std[1]) + _mean[1]) * 255.0;
      final b = ((values[2 * plane + i] * _std[2]) + _mean[2]) * 255.0;
      final lum = 0.299 * r + 0.587 * g + 0.114 * b;
      final isPinkBody =
          r >= 85 && r > g + 15 && r > b + 18 && lum >= 40 && lum <= 225;
      final isCoating =
          lum >= 120 && (r - g).abs() <= 28 && r > b + 10 && g > b + 4;

      if (isCoating) {
        out[i] = -2.0;
        out[plane + i] = 0.2;
        out[2 * plane + i] = 3.0;
      } else if (isPinkBody) {
        out[i] = -2.0;
        out[plane + i] = 3.0;
        out[2 * plane + i] = -0.5;
      } else {
        out[i] = 3.0;
        out[plane + i] = -2.0;
        out[2 * plane + i] = -2.0;
      }
    }

    return TensorData(
      values: out,
      shape: Int32List.fromList(<int>[1, 3, inputSize, inputSize]),
    );
  }

  @override
  void close() {}
}

class CapturedTongueAnalysis {
  final ui.Image? uiImage;
  final RgbImage image;
  final TongueAnalysis analysis;

  const CapturedTongueAnalysis({
    required this.uiImage,
    required this.image,
    required this.analysis,
  });

  CapturedTongueAnalysis copyWith({
    ui.Image? uiImage,
    RgbImage? image,
    TongueAnalysis? analysis,
  }) {
    return CapturedTongueAnalysis(
      uiImage: uiImage ?? this.uiImage,
      image: image ?? this.image,
      analysis: analysis ?? this.analysis,
    );
  }
}

/// Tải và dùng lại các mô hình ONNX và LiteRT trong ứng dụng.
class TonguePipelineRepository {
  const TonguePipelineRepository._();

  // Chỉ xét khung điểm thấp trên ảnh tĩnh nếu U-Net xác nhận cùng vị trí.
  static const _photoCandidateThreshold = .05;
  static const _requiredSurfaceIoU = .70;

  static ThreeModelTonguePipeline? _pipeline;
  static const _liteRtPipeline = LiteRtMobileSamPipeline();
  static Future<ThreeModelTonguePipeline?>? _pipelineLoad;
  static Future<Yolo11nTongueDetector>? _detectorLoad;
  static Future<Map<String, dynamic>>? _manifestLoad;
  static Yolo11nTongueDetector? _detector;
  static int _generation = 0;
  static bool _isExperimental = true;
  static bool _usingNativeOnnx = false;
  static String _activeBundleId = ModelBundlePolicy.litertMobileSam;

  static bool get isExperimentalBundle =>
      _activeBundleId == ModelBundlePolicy.litertMobileSam || _isExperimental;
  static bool get isUsingNativeOnnx => _usingNativeOnnx;
  static String get activeBundleId => _activeBundleId;

  static void selectBundle(String bundleId) {
    if (_activeBundleId != bundleId) {
      _activeBundleId = bundleId;
      reset();
    }
  }

  static void reset() {
    _generation++;
    _pipeline?.close(closeDetector: false);
    _pipeline = null;
    _pipelineLoad = null;
    _detector?.close();
    _detector = null;
    _detectorLoad = null;
    _manifestLoad = null;
    _usingNativeOnnx = false;
  }

  static Future<Map<String, dynamic>> _readManifest() async {
    final manifestText = await rootBundle.loadString(
      'assets/models/compact/tongue_pipeline.json',
    );
    final manifest = jsonDecode(manifestText) as Map<String, dynamic>;
    final schemaVersion = manifest['schema_version'] as int? ?? 0;
    if (schemaVersion != 1) {
      throw StateError(
        'Unsupported tongue_pipeline.json schema $schemaVersion',
      );
    }
    return manifest;
  }

  static Future<Yolo11nTongueDetector> _loadDetector(int generation) async {
    try {
      final manifest = await (_manifestLoad ??= _readManifest());
      final mode = manifest['bundle_mode'] as String? ?? 'confirmed';
      final spec = manifest['detection'] as Map<String, dynamic>;
      if (!ModelBundlePolicy.accepts(
        mode,
        'detection',
        spec['label_reference'] as String,
      )) {
        throw StateError('Detector provenance mismatch');
      }
      if (!await MethodChannelOnnxTensorRunner.isAvailable()) {
        throw StateError('Native ONNX runtime unavailable');
      }
      final size = spec['input_size'] as int;
      final confidence = (spec['confidence'] as num).toDouble();
      final runner = await MethodChannelOnnxTensorRunner.loadFromAsset(
        assetPath: "assets/${spec['asset']}",
        inputSize: size,
      );
      if (generation != _generation) {
        runner.close();
        throw StateError('ONNX session was reset');
      }
      _isExperimental = mode == 'experimental';
      _usingNativeOnnx = true;
      return _detector = Yolo11nTongueDetector(
        runner: runner,
        size: size,
        confidence: confidence,
      );
    } catch (_) {
      if (generation == _generation) _detectorLoad = null;
      rethrow;
    }
  }

  static Future<ThreeModelTonguePipeline> _buildPipeline(int generation) async {
    final detector = await (_detectorLoad ??= _loadDetector(generation));
    if (generation != _generation) throw StateError('ONNX session was reset');
    final manifest = await _manifestLoad!;
    final mode = manifest['bundle_mode'] as String? ?? 'confirmed';
    final bundleRef =
        manifest['bundle_reference'] as String? ??
        ModelBundlePolicy.confirmedOnly;

    final qSpec = manifest['quality'] as Map<String, dynamic>;
    final sSpec = manifest['segmentation'] as Map<String, dynamic>;
    final wholeTongueSpec = manifest['whole_tongue'] as Map<String, dynamic>?;

    if (!ModelBundlePolicy.accepts(
          mode,
          'quality',
          qSpec['label_reference'] as String,
        ) ||
        !ModelBundlePolicy.accepts(
          mode,
          'segmentation',
          sSpec['label_reference'] as String,
        )) {
      throw StateError('Model bundle provenance mismatch');
    }

    final qSize = qSpec['input_size'] as int;
    final sSize = sSpec['input_size'] as int;
    final qTask = qSpec['task'] as String? ?? 'tongue_verification';
    final qClasses = (qSpec['classes'] as List?)?.cast<String>() ?? <String>[];
    final isAutoIqa = qTask == 'tongue_quality_auto' || qClasses.length == 8;

    final runners = <TensorRunner>[];
    Future<TensorRunner> load(Map<String, dynamic> spec, int size) async {
      final runner = await MethodChannelOnnxTensorRunner.loadFromAsset(
        assetPath: "assets/${spec['asset']}",
        inputSize: size,
      );
      runners.add(runner);
      return runner;
    }

    try {
      final qRunner = await load(qSpec, qSize);
      final sRunner = await load(sSpec, sSize);

      final TongueImageQuality qualityEngine;
      if (isAutoIqa) {
        final thresholds =
            (qSpec['thresholds'] as List?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            List<double>.filled(8, 0.5);
        qualityEngine = MobileNetV3AutoQuality(
          runner: qRunner,
          thresholds: thresholds,
          size: qSize,
        );
      } else {
        final cal =
            qSpec['calibration'] as Map<String, dynamic>? ??
            <String, dynamic>{};
        qualityEngine = MobileNetV3SmallTongueVerifier(
          runner: qRunner,
          threshold: (cal['threshold'] as num?)?.toDouble() ?? 0.5,
          uncertainMargin:
              (cal['uncertain_margin'] as num?)?.toDouble() ?? 0.05,
          size: qSize,
        );
      }

      MobileUNetSegmenter? wholeTongue;
      if (wholeTongueSpec != null) {
        final size = wholeTongueSpec['input_size'] as int;
        try {
          wholeTongue = MobileUNetSegmenter(
            runner: await load(wholeTongueSpec, size),
            size: size,
            classes: 2,
          );
        } catch (_) {
          // LiteRT vẫn có thể tách lưỡi nếu không tải được mô hình tùy chọn.
        }
      }

      return ThreeModelTonguePipeline(
        wholeTongueSegmenter: wholeTongue,
        detector: detector,
        quality: qualityEngine,
        segmenter: MobileUNetSegmenter(runner: sRunner, size: sSize),
        segmentationUsesRoi: (sSpec['input_space'] as String) == 'detector_roi',
        modelReference: bundleRef,
      );
    } catch (_) {
      for (final runner in runners) {
        runner.close();
      }
      rethrow;
    }
  }

  static Future<ThreeModelTonguePipeline?> _loadOnnx() async {
    final generation = _generation;
    try {
      final pipeline = await _buildPipeline(generation);
      if (generation != _generation) {
        pipeline.close(closeDetector: false);
        return null;
      }
      _pipeline = pipeline;
      _usingNativeOnnx = true;
      return pipeline;
    } catch (_) {
      if (generation == _generation) _pipelineLoad = null;
      return null;
    }
  }

  /// Dùng chung phiên ONNX với lúc quét để không nạp U-Net ngay trước khi chụp.
  static Future<void> prepareLiveScan() async {
    await (_pipelineLoad ??= _loadOnnx());
  }

  static Future<Detection?> detectLiveTongue(
    RgbImage image, {
    bool Function(Detection)? preferred,
  }) async {
    final detector = await (_detectorLoad ??= _loadDetector(_generation));
    return detector.detect(image, preferred: preferred);
  }

  static Future<Detection?> confirmLiveTongue(
    RgbImage image,
    Detection detection,
  ) async {
    final pipeline = await (_pipelineLoad ??= _loadOnnx());
    if (pipeline?.wholeTongueSegmenter == null) {
      throw StateError('Tongue surface model unavailable');
    }
    final localized = await pipeline!.localizeVerifiedTongue(
      image,
      detection,
      refineContour: false,
    );
    return localized?.$1;
  }

  /// Kiểm tra vị trí lưỡi trước khi chọn mô hình phân vùng.
  static Future<CapturedTongueAnalysis> analyzeRgbImage(
    RgbImage image, {
    ui.Image? uiImage,
    bool importedPhoto = false,
    bool verifyTongue = false,
    bool localizationOnly = false,
  }) async {
    CapturedTongueAnalysis snapshot(TongueAnalysis analysis) =>
        CapturedTongueAnalysis(
          uiImage: uiImage,
          image: image,
          analysis: analysis,
        );

    const unavailable = TongueAnalysis(
      status: AnalysisStatus.modelsUnavailable,
      message: 'Chưa thể kiểm tra ảnh lưỡi trên thiết bị này. Hãy thử mở lại ứng dụng.',
    );
    final useLiteRt = _activeBundleId == ModelBundlePolicy.litertMobileSam;
    var needsSurfaceCheck = false;
    Detection? verifiedDetection;
    ThreeModelTonguePipeline? onnx;
    if (verifyTongue) {
      try {
        final detector = await (_detectorLoad ??= _loadDetector(_generation));
        final allowCandidate = useLiteRt && importedPhoto && localizationOnly;
        verifiedDetection = await detector.detect(
          image,
          candidateThreshold: allowCandidate ? _photoCandidateThreshold : null,
        );
        needsSurfaceCheck = verifiedDetection != null &&
            verifiedDetection.confidence < detector.confidence;
      } catch (_) {
        return snapshot(unavailable);
      }
      if (verifiedDetection == null) {
        return snapshot(
          const TongueAnalysis(
            status: AnalysisStatus.rejected,
            message: 'Không xác định được lưỡi trong ảnh. Hãy chụp hoặc chọn ảnh khác.',
          ),
        );
      }
      onnx = await (_pipelineLoad ??= _loadOnnx());
    }

    final maskTimer = Stopwatch()..start();
    final localizedTongue = useLiteRt && verifiedDetection != null
        ? await onnx?.localizeVerifiedTongue(
            image,
            verifiedDetection,
            refineContour: !needsSurfaceCheck,
          )
        : null;
    maskTimer.stop();
    // Dùng mặt nạ toàn ảnh để đối chiếu trước khi cắt theo khung YOLO.
    if (needsSurfaceCheck &&
        (localizedTongue == null ||
            localizedTongue.$1.box.iou(verifiedDetection!.box) <
                _requiredSurfaceIoU)) {
      return snapshot(
        const TongueAnalysis(
          status: AnalysisStatus.rejected,
          message: 'Chưa xác định chính xác vùng lưỡi. Hãy chụp hoặc chọn ảnh khác.',
        ),
      );
    }
    final primary = useLiteRt
        ? await _liteRtPipeline.analyze(
            image,
            importedPhoto: importedPhoto,
            localizationOnly: localizationOnly,
            independentlyVerified: verifiedDetection != null,
            localizedTongue: localizedTongue,
            localizationMs: maskTimer.elapsedMicroseconds / 1000,
          )
        : null;
    var result = primary;
    final primaryDetection = primary?.detection;
    // Đối chiếu vị trí dự đoán để phát hiện mặt nạ lệch khỏi khung lưỡi.
    final disagrees =
        verifiedDetection != null &&
        primaryDetection != null &&
        localizedTongue == null &&
        (onnx?.wholeTongueSegmenter != null
            ? verifiedDetection.box.iou(primaryDetection.box) <
                  ThreeModelTonguePipeline.minimumContourBoxIoU
            : !_consistentLocation(
                verifiedDetection.box,
                primaryDetection.box,
              ));
    if (primary == null ||
        primaryDetection == null ||
        disagrees ||
        primary.status == AnalysisStatus.error ||
        primary.status == AnalysisStatus.modelsUnavailable) {
      onnx ??= await (_pipelineLoad ??= _loadOnnx());
      final alternate = await onnx?.analyze(
        image,
        verifiedDetection: verifiedDetection,
        localizationOnly: localizationOnly,
      );
      if (primary == null ||
          disagrees ||
          alternate?.status == AnalysisStatus.needsLandmarks ||
          alternate?.status == AnalysisStatus.accepted) {
        result = alternate;
      }
    }

    final fallbackMasks = localizedTongue == null || !identical(result, primary)
        ? result?.masks
        : null;
    if (fallbackMasks != null &&
        verifiedDetection != null &&
        onnx?.wholeTongueSegmenter != null) {
      final bounds = TongueGeometry.bounds(fallbackMasks);
      if (bounds == null ||
          bounds.iou(verifiedDetection.box) <
              ThreeModelTonguePipeline.minimumContourBoxIoU) {
        return snapshot(
          const TongueAnalysis(
            status: AnalysisStatus.rejected,
            message: 'Chưa xác định chính xác vùng lưỡi. Hãy chụp hoặc chọn ảnh khác.',
          ),
        );
      }
    }
    return snapshot(result ?? unavailable);
  }

  static bool _consistentLocation(PixelBox a, PixelBox b) {
    bool containsCenter(PixelBox outer, PixelBox inner) {
      final x = (inner.left + inner.right) ~/ 2;
      final y = (inner.top + inner.bottom) ~/ 2;
      return x >= outer.left &&
          x < outer.right &&
          y >= outer.top &&
          y < outer.bottom;
    }

    return containsCenter(a, b) && containsCenter(b, a);
  }

  static Future<CapturedTongueAnalysis?> analyzeCoating(
    CapturedTongueAnalysis snapshot,
  ) async {
    final localization = snapshot.analysis;
    if (localization.modelReference == ModelBundlePolicy.litertMobileSam) {
      try {
        return snapshot.copyWith(
          analysis: await _liteRtPipeline.analyzeCoating(
            snapshot.image,
            localization,
          ),
        );
      } catch (error) {
        // Dùng ONNX để đo rêu trên đường viền đã xác nhận.
        if (error is! MissingPluginException &&
            error is! PlatformException &&
            error is! StateError) {
          rethrow;
        }
      }
    }
    final pipeline = await (_pipelineLoad ??= _loadOnnx());
    if (pipeline == null) return null;
    return snapshot.copyWith(
      analysis: await pipeline.analyzeCoating(snapshot.image, localization),
    );
  }

  static CapturedTongueAnalysis confirm(
    CapturedTongueAnalysis snapshot,
    TongueLandmarks landmarks,
  ) {
    final TongueAnalysis completed;
    if (snapshot.analysis.modelReference == ModelBundlePolicy.litertMobileSam) {
      completed = _liteRtPipeline.complete(snapshot.analysis, landmarks);
    } else {
      completed =
          _pipeline?.complete(snapshot.analysis, landmarks) ??
          snapshot.analysis;
    }
    return snapshot.copyWith(analysis: completed);
  }

  /// Giải mã ảnh cho giao diện và mô hình, mặc định giới hạn cạnh dài ở 1024 px.
  static Future<(ui.Image, RgbImage)> decodeImageBytes(
    Uint8List bytes, {
    int maxSide = 1024,
  }) async {
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      getTargetSize: (width, height) {
        final longest = math.max(width, height);
        if (longest <= maxSide) return const ui.TargetImageSize();
        return width >= height
            ? ui.TargetImageSize(width: maxSide)
            : ui.TargetImageSize(height: maxSide);
      },
    );
    final ui.Image image;
    try {
      image = (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }

    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) {
      image.dispose();
      throw StateError('Không thể giải mã pixel RGBA từ ảnh');
    }

    final rgba = byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
    final pixelCount = image.width * image.height;
    final argb = Int32List(pixelCount);
    for (var i = 0; i < pixelCount; i++) {
      final off = i << 2;
      final r = rgba[off];
      final g = rgba[off + 1];
      final b = rgba[off + 2];
      final a = rgba[off + 3];
      argb[i] = (a << 24) | (r << 16) | (g << 8) | b;
    }

    return (
      image,
      RgbImage(width: image.width, height: image.height, pixels: argb),
    );
  }
}
