import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileapp/data/history/kho_lich_su.dart';
import 'package:mobileapp/data/doc_goi_cau_hoi.dart';
import 'package:mobileapp/data/kho_cau_hoi.dart';
import 'package:mobileapp/engine/giao_dien_bo_phan_tich.dart';
import 'package:mobileapp/engine/tien_xu_ly_anh_dau_vao.dart';
import 'package:mobileapp/engine/danh_gia_nhanh_chat_luong_anh.dart';
import 'package:mobileapp/engine/vision/phan_vung_litert_mobilesam.dart';
import 'package:mobileapp/engine/vision/ghi_mat_na_png.dart';
import 'package:mobileapp/engine/vision/kiem_tra_goi_mo_hinh.dart';
import 'package:mobileapp/engine/vision/chay_mo_hinh_onnx.dart';
import 'package:mobileapp/engine/vision/danh_gia_anh_sau_chup_onnx.dart';
import 'package:mobileapp/engine/vision/quy_trinh_phan_tich_luoi.dart';
import 'package:mobileapp/engine/vision/hien_thi_mat_na_luoi.dart';
import 'package:mobileapp/engine/vision/bo_chuyen_doi_mo_hinh_luoi.dart';
import 'package:mobileapp/engine/vision/xem_truoc_anh_luoi.dart';
import 'package:mobileapp/engine/vision/kieu_du_lieu_thi_giac.dart';
import 'package:mobileapp/model/du_lieu_bang_hoi.dart';
import 'package:mobileapp/ui/man_hinh_bang_hoi.dart';

class _OffsetTongueMaskRunner implements TensorRunner {
  _OffsetTongueMaskRunner({this.mirroredInput = false});

  final bool mirroredInput;
  int calls = 0;

  @override
  Future<TensorData> run(Float32List values, Int32List shape) async {
    calls++;
    expect(shape, orderedEquals([1, 3, 32, 32]));
    final logits = Float32List(2 * 32 * 32)
      ..fillRange(32 * 32, 2 * 32 * 32, -1);
    var left = 18;
    var right = 29;
    if (mirroredInput) {
      final mirrored = calls == 2;
      expect(values[16 * 32 + (mirrored ? 23 : 7)], greaterThan(2));
      expect(values[16 * 32 + (mirrored ? 7 : 23)], lessThan(0));
      expect(values[16 * 32 + 24], lessThan(0));
      left = mirrored ? 16 : 9;
      right = mirrored ? 22 : 15;
    }
    for (var y = 7; y < 25; y++) {
      logits.fillRange(32 * 32 + y * 32 + left, 32 * 32 + y * 32 + right, 1);
    }
    return TensorData(
      values: logits,
      shape: Int32List.fromList([1, 2, 32, 32]),
    );
  }

  @override
  void close() {}
}

class _MockDeepLearningTongueAnalyzer extends ITongueAnalyzer {
  @override
  String get modelName => 'MobileNetV3-TongueSeg-Int8';

  @override
  bool get isHardwareAccelerated => true;

  @override
  CameraQualityAssessment assessFrameQuality(
    Uint8List frameLuminance,
    int width,
    int height,
  ) {
    return const CameraQualityAssessment(
      isSharp: true,
      sharpnessScore: 99.0,
      isLightingGood: true,
      isAlignedProperly: true,
    );
  }

  @override
  EvaluationResult assessPostCapture(Int32List pixels, int width, int height) {
    return const EvaluationResult(
      isPassed: true,
      sharpnessScore: 99.0,
      brightnessScore: 150.0,
      coverageRatio: 0.5,
      statusTitle: 'Ảnh đạt chuẩn AI',
    );
  }

  @override
  List<TongueRegionWTCI> analyzeTongueCoating(
    Uint8List imageBytes, {
    int width = 512,
    int height = 512,
  }) {
    return List<TongueRegionWTCI>.generate(
      6,
      (index) => TongueRegionWTCI(
        regionIndex: index,
        regionName: 'Vùng AI-$index',
        isBackRegion: index < 3,
        coatingThicknessLevel: 3,
        coatingCoveragePercentage: 95.0,
      ),
    );
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    AIModelRegistry.resetToDefaults();
    AssessmentHistoryRepository.clearAll();
  });

  tearDown(() {
    AIModelRegistry.resetToDefaults();
    AssessmentHistoryRepository.clearAll();
  });

  test('Mobile model assets match both manifests and stay under 30 MB', () async {
    final onnx = jsonDecode(
      await rootBundle.loadString('assets/models/compact/tongue_pipeline.json'),
    ) as Map<String, dynamic>;
    final lite = jsonDecode(
      await rootBundle.loadString('assets/models/litert/manifest.json'),
    ) as Map<String, dynamic>;
    final hashes = <String, String>{
      for (final key in ['detection', 'quality', 'segmentation', 'whole_tongue'])
        'assets/${onnx[key]['asset']}': onnx[key]['sha256'] as String,
      for (final model in lite['models'] as List)
        'assets/models/litert/${model['path']}': model['sha256'] as String,
    };
    final assets = await AssetManifest.loadFromAssetBundle(rootBundle);
    final models = assets.listAssets().where(
      (path) => path.endsWith('.onnx') || path.endsWith('.tflite'),
    );
    expect(hashes, hasLength(8));
    expect(models, unorderedEquals(hashes.keys));
    var total = 0;
    for (final path in models) {
      final bytes = Uint8List.sublistView(await rootBundle.load(path));
      expect(sha256.convert(bytes).toString(), hashes[path], reason: path);
      total += bytes.length;
    }
    expect(total, onnx['model_bytes_including_litert']);
    expect(total, lessThan(30000000));
  });

  test('Bundled tongue detector matches the ONNX manifest', () async {
    final manifest = jsonDecode(
      await rootBundle.loadString('assets/models/compact/tongue_pipeline.json'),
    ) as Map<String, dynamic>;
    final detector = manifest['detection'] as Map<String, dynamic>;
    final data = await rootBundle.load('assets/${detector['asset']}');
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    expect(sha256.convert(bytes).toString(), detector['sha256']);
    expect(detector['classes'], ['tongue']);
    expect(detector['input_size'], 320);
    expect(detector['confidence'], 0.15);
  });

  test('Weak photo detections require matching full-image U-Net evidence', () async {
    const channel = MethodChannel('com.example.mobileapp/onnx_runtime');
    const side = 320;
    final rgb = RgbImage(
      width: side,
      height: side,
      pixels: Int32List(side * side),
    );
    var score = .10;
    var shift = 0;
    var surfaceCalls = 0;
    TonguePipelineRepository.reset();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'ping') return true;
      if (call.method == 'closeSession') return null;
      final args = call.arguments as Map;
      if (call.method == 'loadSession') return args['assetPath'];
      final key = args['sessionKey'] as String;
      if (key.contains('yolo11n')) {
        return {
          'shape': [1, 5, 1],
          'values': [160.0, 160.0, 100.0, 160.0, score],
        };
      }
      expect(key, endsWith('mobile_unet_capture_v4.onnx'));
      surfaceCalls++;
      final logits = Float32List(2 * side * side);
      for (var y = 80; y < 240; y++) {
        final start = side * side + y * side + 110 + shift;
        logits.fillRange(start, start + 100, 1);
      }
      return {'shape': [1, 2, side, side], 'values': logits};
    });
    addTearDown(() {
      TonguePipelineRepository.reset();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    });
    Future<AnalysisStatus> locate() async {
      final result = await TonguePipelineRepository.analyzeRgbImage(
        rgb,
        importedPhoto: true,
        verifyTongue: true,
        localizationOnly: true,
      );
      return result.analysis.status;
    }

    expect(await TonguePipelineRepository.detectLiveTongue(rgb), isNull);
    expect(await locate(), AnalysisStatus.needsLandmarks);
    shift = 25; // IoU = 0,60. Đủ cho khung thường nhưng thiếu cho khung yếu.
    expect(await locate(), AnalysisStatus.rejected);
    score = .02;
    expect(await locate(), AnalysisStatus.rejected);
    expect(surfaceCalls, 2);
  });

  test('Benchmark 1: JSON Pack Ingestion & Integrity', () {
    final questions = QuestionPackLoader.parse(
      QuestionnaireRepository.defaultPackJson,
    );
    expect(questions.length, 10);

    final report = QuestionPackLoader.validatePack(questions);
    expect(report.isValid, isTrue, reason: report.errors.join('; '));
    expect(report.totalQuestions, 10);

    const minimalJson = '''
    [
      {
        "cauhoi": "Bạn có hay bị đắng miệng vào buổi sáng?",
        "luachon": [
          { "noidung": "Thường xuyên", "trongso": "2.5" },
          { "noidung": "Hiếm khi", "trongso": "0.0" }
        ]
      },
      {
        "cauhoi": "Số lần uống nước mỗi ngày của bạn?",
        "so_cau_toi_da": 1,
        "luachon": [
          { "noidung": "Dưới 1 lít", "trongso": 3.0 },
          { "noidung": "Đủ 2 lít", "trongso": 0.0 }
        ]
      }
    ]
    ''';
    final parsedMinimal = QuestionPackLoader.parse(minimalJson);
    expect(parsedMinimal.length, 2);
    expect(parsedMinimal[0].luachon[0].trongso, closeTo(2.5, 0.001));
  });

  test('Benchmark 2: Business Constraints & Exclusive Selection Rules', () {
    final questions = QuestionnaireRepository.loadQuestions();
    final questionMulti = questions.firstWhere((q) => q.id == 'Q_GI');
    final questionSingle = questions.firstWhere((q) => q.id == 'Q_BRUSH_FREQ');

    expect(questionSingle.soCauToiDa, 1);
    expect(questionSingle.validateSelection(<String>{'BF_1'}), isTrue);
    expect(questionSingle.validateSelection(const <String>{}), isFalse);
    expect(questionSingle.validateSelection(<String>{'BF_1', 'BF_2'}), isFalse);

    expect(questionMulti.soCauToiDa, 4);
    expect(questionMulti.validateSelection(<String>{'GI_1', 'GI_2'}), isTrue);
    expect(questionMulti.validateSelection(<String>{'GI_4', 'GI_1'}), isFalse);

    var sel = const <String>{};
    sel = toggleSelection(
      question: questionMulti,
      currentSelections: sel,
      toggledOption: questionMulti.luachon[0],
    );
    sel = toggleSelection(
      question: questionMulti,
      currentSelections: sel,
      toggledOption: questionMulti.luachon[1],
    );
    expect(sel, <String>{'GI_1', 'GI_2'});

    final exclusiveOpt = questionMulti.luachon.firstWhere(
      (opt) => opt.isExclusiveNone,
    );
    sel = toggleSelection(
      question: questionMulti,
      currentSelections: sel,
      toggledOption: exclusiveOpt,
    );
    expect(sel, <String>{'GI_4'});
  });

  test('Benchmark 3: WTCI 6-Zone Anatomical Matrix Calculation', () {
    final sampleResult = QuestionnaireRepository.createSampleResult(level: 2);
    final regions = sampleResult.tongueRegions;
    expect(regions.length, 6);
    expect(regions.where((r) => r.isBackRegion).length, 3);
    expect(regions.where((r) => !r.isBackRegion).length, 3);

    for (final r in regions) {
      expect(r.coatingThicknessLevel, inInclusiveRange(0, 3));
      expect(r.coatingCoveragePercentage, inInclusiveRange(0.0, 100.0));
    }
  });

  test('Benchmark 4: Clinical Diagnostic Engine & Red Flags Safety Gate', () {
    final questions = QuestionnaireRepository.loadQuestions();
    final engine = AIModelRegistry.diagnosticEngine;

    final cleanRegions = List<TongueRegionWTCI>.generate(
      6,
      (i) => TongueRegionWTCI(
        regionIndex: i,
        regionName: 'Vùng $i',
        isBackRegion: i < 3,
        coatingThicknessLevel: 0,
        coatingCoveragePercentage: 0.0,
      ),
    );
    final healthyAnswers = <String, Set<String>>{
      'Q_GI': <String>{'GI_4'},
      'Q_ENT': <String>{'ENT_5'},
      'Q_METABOLIC': <String>{'MET_4'},
      'Q_BRUSH_FREQ': <String>{'BF_2'},
      'Q_GUM_CONDITION': <String>{'GC_3'},
      'Q_DRY_MOUTH': <String>{'DM_NO'},
      'Q_SELF_RATE': <String>{'SR_0'},
    };
    final resultHealthy = engine.evaluate(
      tongueRegions: cleanRegions,
      answers: healthyAnswers,
      questions: questions,
    );
    expect(resultHealthy.severityLevel, 0);

    final redFlagAnswers = <String, Set<String>>{
      'Q_METABOLIC': <String>{'MET_1'},
    };
    final resultRedFlag = engine.evaluate(
      tongueRegions: cleanRegions,
      answers: redFlagAnswers,
      questions: questions,
    );
    expect(resultRedFlag.severityLevel, 3);
    expect(resultRedFlag.aiExplanation, contains('CẢNH BÁO Y TẾ'));
    expect(resultRedFlag.personalizedRecommendation, contains('bệnh viện'));
  });

  test('Severity varies with the measured coating and selected answers', () {
    final engine = FuzzyClinicalDiagnosticEngine();
    final levels = <int>[];
    for (final coatedRegions in [0, 1, 2, 4]) {
      final regions = List<TongueRegionWTCI>.generate(6, (index) {
        final hasCoating = index < coatedRegions;
        return TongueRegionWTCI(
          regionIndex: index,
          regionName: 'Vùng $index',
          isBackRegion: index < 3,
          coatingThicknessLevel: hasCoating ? 3 : 0,
          coatingCoveragePercentage: hasCoating ? 90 : 0,
        );
      });
      final result = engine.evaluate(
        tongueRegions: regions,
        answers: const {},
        questions: QuestionnaireRepository.defaultQuestions,
      );
      levels.add(result.severityLevel);
    }
    expect(levels, [0, 1, 2, 3]);
  });

  test('Benchmark 5: Pluggable AI Core Swap (Zero-Coupling)', () {
    AIModelRegistry.registerTongueAnalyzer(_MockDeepLearningTongueAnalyzer());
    expect(
      AIModelRegistry.tongueAnalyzer.modelName,
      'MobileNetV3-TongueSeg-Int8',
    );
    expect(AIModelRegistry.tongueAnalyzer.isHardwareAccelerated, isTrue);

    final regions = AIModelRegistry.tongueAnalyzer.analyzeTongueCoating(
      Uint8List(0),
    );
    expect(regions.length, 6);
    expect(regions[0].coatingCoveragePercentage, closeTo(95.0, 0.001));
  });

  test(
    'Benchmark 6: Ultra-Lightweight Tongue Quality Model & Preprocessor',
    () {
      const w = LightweightTongueQualityModel.processWidth;
      const h = LightweightTongueQualityModel.processHeight;
      const total = w * h;

      // 1. Centered normal tongue
      final centeredPixels = Int32List(total)..fillRange(0, total, 0xFF151515);
      for (var y = 20; y <= 155; y++) {
        final halfWidth = y < 70 ? 44 : (44 - ((y - 70) * 0.28).toInt());
        for (var x = 96 - halfWidth; x <= 96 + halfWidth; x++) {
          final noise = ((x + y) % 5) * 4;
          centeredPixels[y * w + x] =
              (0xFF << 24) | ((210 + noise) << 16) | ((120 + noise) << 8) | 125;
        }
      }
      final resCentered = LightweightTongueQualityModel.evaluatePixels(
        centeredPixels,
        w,
        h,
      );
      expect(resCentered.isTongueDetected, isTrue);
      expect(resCentered.orientation, TongueOrientation.normal);
      expect(resCentered.alignment, AlignmentStatus.centered);
      expect(resCentered.completeness, CompletenessStatus.optimalFullCoverage);
      expect(resCentered.isPassed, isTrue);

      // 2. Inverted tongue
      final invertedPixels = Int32List(total)..fillRange(0, total, 0xFF151515);
      for (var y = 25; y <= 155; y++) {
        final halfWidth = y > 105 ? 44 : (18 + ((y - 25) * 0.32).toInt());
        for (var x = 96 - halfWidth; x <= 96 + halfWidth; x++) {
          invertedPixels[y * w + x] =
              (0xFF << 24) | (210 << 16) | (120 << 8) | 125;
        }
      }
      final resInverted = LightweightTongueQualityModel.evaluatePixels(
        invertedPixels,
        w,
        h,
      );
      expect(resInverted.orientation, TongueOrientation.inverted);
      expect(resInverted.isPassed, isFalse);

      // 3. Preprocessor Gray-World & RAM reduction
      final highRes = Int32List(384 * 384)..fillRange(0, 384 * 384, 0xFFD2787D);
      final pre = ClinicalImagePreprocessor.processRawPixels(highRes, 384, 384);
      expect(pre.modelPixels.length, w * h);
      expect(pre.memorySavedPercent, greaterThan(70.0));
    },
  );

  test('Benchmark 7: Three-Model Vision Pipeline, SVG Contour, A-F Partition & PNG Writer', () async {
    expect(
      ModelBundlePolicy.accepts(
        'experimental',
        'detection',
        ModelBundlePolicy.experimentalReference,
      ),
      isTrue,
    );
    expect(
      ModelBundlePolicy.accepts('confirmed', 'segmentation', 'unconfirmed_v3'),
      isFalse,
    );

    const w = 160;
    const h = 160;
    final pixels = Int32List(w * h)..fillRange(0, w * h, 0xFF1A1A1A);
    for (var y = 25; y <= 135; y++) {
      final halfW = y < 65 ? 36 : (36 - ((y - 65) * 0.25).toInt());
      for (var x = 80 - halfW; x <= 80 + halfW; x++) {
        final isCoating = y < 75 && (x - 80).abs() < 20;
        pixels[y * w + x] = isCoating ? 0xFFE6DFC8 : 0xFFD47680;
      }
    }
    final sampleImg = RgbImage(width: w, height: h, pixels: pixels);

    final pipeline = ThreeModelTonguePipeline(
      detector: Yolo11nTongueDetector(runner: FallbackYolo11nRunner(320)),
      quality: MobileNetV3SmallTongueVerifier(
        runner: FallbackMobileNetVerifierRunner(224),
        threshold: 0.5,
        uncertainMargin: 0.05,
      ),
      segmenter: MobileUNetSegmenter(runner: FallbackMobileUNetRunner(320)),
      segmentationUsesRoi: false,
      modelReference: ModelBundlePolicy.experimentalReference,
    );

    final analysis = await pipeline.analyze(sampleImg);
    expect(analysis.status, AnalysisStatus.needsLandmarks);
    expect(analysis.masks, isNotNull);

    final masks = analysis.masks!;
    final contour = TongueMaskVisualizer.extractTongueContour(masks);
    expect(contour.normalizedPoints.length, greaterThanOrEqualTo(6));
    expect(contour.svgPath.startsWith('M'), isTrue);
    expect(contour.svgPath.endsWith('Z'), isTrue);

    final suggested = TongueMaskVisualizer.suggestDefaultLandmarks(masks);
    final completed = pipeline.complete(
      analysis,
      suggested.copyWith(confirmed: true),
    );
    expect(completed.status, AnalysisStatus.accepted);
    expect(completed.partition, isNotNull);
    expect(completed.partition!.coverage.length, 6);

    final dividers = TongueMaskVisualizer.extractRegionDividers(
      masks,
      suggested.copyWith(confirmed: true),
      partition: completed.partition,
    );
    expect(dividers.dividerPolylines.length, 3);
    expect(dividers.regionCentroids.length, 6);

    final output = OnnxTonguePostCaptureEvaluator.buildSegmentationOutput(
      analysis: completed,
      masks: masks,
      partition: completed.partition!,
      contour: contour,
      dividers: dividers,
      isExperimental: true,
    );
    expect(output.regions.length, 6);
    expect(output.totalCoveragePercent, isNotNull);

    final pngBytes = MaskPngWriter.encode(w, h, masks.labels);
    expect(pngBytes.sublist(0, 8), <int>[137, 80, 78, 71, 13, 10, 26, 10]);

    pipeline.close();
  });

  test(
    'Portrait preview rotates pixels and A–F coordinates together',
    () async {
      const width = 224;
      const height = 160;
      const center = ui.Offset(85, 76);

      // The red mark is at the wide base and the green mark is near the tip.
      for (final degrees in [0, 90, -90, 34, -37, 180]) {
        final angle = degrees * math.pi / 180;
        final dx = math.sin(angle);
        final dy = math.cos(angle);
        ui.Offset position(double along, double across) =>
            center +
            ui.Offset(along * dx + across * dy, along * dy - across * dx);

        final labels = Uint8List(width * height);
        for (var y = 0; y < height; y++) {
          for (var x = 0; x < width; x++) {
            final along = (x - center.dx) * dx + (y - center.dy) * dy;
            final across = (x - center.dx) * dy - (y - center.dy) * dx;
            if (along.abs() <= 50 && across.abs() <= 22 - along * 0.21) {
              labels[y * width + x] = along < -22 ? 2 : 1;
            }
          }
        }
        final masks = TongueMasks(width: width, height: height, labels: labels);
        final contour = TongueMaskVisualizer.extractTongueContour(masks);
        final landmarks = TongueMaskVisualizer.estimatePortraitLandmarks(
          masks,
        )!;

        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder)
          ..drawColor(const ui.Color(0xFF202020), ui.BlendMode.src)
          ..drawPath(
            ui.Path()..addPolygon([
              position(-50, -32.5),
              position(-50, 32.5),
              position(50, 11.5),
              position(50, -11.5),
            ], true),
            ui.Paint()..color = const ui.Color(0xFF5060C0),
          )
          ..drawCircle(
            position(-35, 0),
            5,
            ui.Paint()..color = const ui.Color(0xFFFF0000),
          )
          ..drawCircle(
            position(35, 0),
            5,
            ui.Paint()..color = const ui.Color(0xFF00FF00),
          );
        final picture = recorder.endRecording();
        final image = picture.toImageSync(width, height);
        picture.dispose();

        final (partition, guides) =
            OnnxTonguePostCaptureEvaluator.recomputePreview(masks, landmarks);
        expect(
          partition!.coverage.map((region) => region.name).join(),
          'ABCDEF',
        );
        for (final region in partition.coverage.take(3)) {
          expect(region.coatingPixels, greaterThan(0));
        }
        for (final region in partition.coverage.skip(3)) {
          expect(region.coatingPixels, 0);
        }

        final preview = TonguePhotoPreview.fromPhoto(
          image,
          contour,
          landmarks,
          guides: guides,
        );
        addTearDown(image.dispose);
        addTearDown(preview.dispose);
        expect(preview.image.height, greaterThan(preview.image.width));
        expect(preview.base!.x, closeTo(preview.tip!.x, 1e-9));
        expect(preview.base!.y, lessThan(preview.tip!.y));
        expect(
          preview.gridFrame.first.x,
          closeTo(preview.gridFrame.last.x, 1e-9),
        );
        for (final col in ['AD', 'BE', 'CF']) {
          expect(
            preview.regionCenters[col[0]]!.y,
            lessThan(preview.regionCenters[col[1]]!.y),
          );
        }
        expect(preview.contourPoints.length, contour.normalizedPoints.length);
        expect(preview.dividers.length, guides.dividerPolylines.length);
        final restoredBase = preview.sourcePoint(preview.base!);
        final restoredTip = preview.sourcePoint(preview.tip!);
        expect(restoredBase.x, closeTo(landmarks.base.x, 1e-9));
        expect(restoredBase.y, closeTo(landmarks.base.y, 1e-9));
        expect(restoredTip.x, closeTo(landmarks.tip.x, 1e-9));
        expect(restoredTip.y, closeTo(landmarks.tip.y, 1e-9));
        final rgba = (await preview.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final red = <int>[], green = <int>[];
        for (var i = 0; i < rgba.lengthInBytes; i += 4) {
          if (rgba.getUint8(i) > 230 && rgba.getUint8(i + 1) < 25) {
            red.add(i ~/ 4 ~/ preview.image.width);
          }
          if (rgba.getUint8(i + 1) > 230 && rgba.getUint8(i) < 25) {
            green.add(i ~/ 4 ~/ preview.image.width);
          }
        }
        expect(red.length, greaterThan(30));
        expect(green.length, greaterThan(30));
        expect(red.last, lessThan(green.first));
      }
    },
  );

  test(
    'A broad tongue follows the taper even if its widest axis is horizontal',
    () {
      const width = 120;
      const height = 96;
      final labels = Uint8List(width * height);
      for (var y = 28; y <= 65; y++) {
        final halfWidth = 48 - (y - 28) * 0.78;
        for (var x = 0; x < width; x++) {
          if ((x - 60).abs() <= halfWidth) labels[y * width + x] = 1;
        }
      }
      final masks = TongueMasks(width: width, height: height, labels: labels);
      final axis = TongueMaskVisualizer.estimatePortraitLandmarks(masks)!;
      expect(axis.base.x, closeTo(axis.tip.x, 1));
      expect(axis.base.y, lessThan(33));
      expect(axis.tip.y, greaterThan(60));
    },
  );

  test('A circular tongue mask has no reliable axis for the preview', () {
    const size = 80;
    final labels = Uint8List(size * size);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if ((x - 40) * (x - 40) + (y - 40) * (y - 40) <= 625) {
          labels[y * size + x] = 1;
        }
      }
    }
    expect(
      TongueMaskVisualizer.estimatePortraitLandmarks(
        TongueMasks(width: size, height: size, labels: labels),
      ),
      isNull,
    );
  });

  test('Two-class contour aligns with the verified tongue box', () async {
    final surfaceRunner = _OffsetTongueMaskRunner();
    final pipeline = ThreeModelTonguePipeline(
      detector: Yolo11nTongueDetector(runner: FallbackYolo11nRunner(320)),
      quality: MobileNetV3SmallTongueVerifier(
        runner: FallbackMobileNetVerifierRunner(224),
        threshold: 0.5,
        uncertainMargin: 0.05,
      ),
      segmenter: MobileUNetSegmenter(runner: FallbackMobileUNetRunner(320)),
      wholeTongueSegmenter: MobileUNetSegmenter(
        runner: surfaceRunner,
        size: 32,
        classes: 2,
      ),
    );
    addTearDown(pipeline.close);
    final photo = RgbImage(width: 64, height: 64, pixels: Int32List(64 * 64));
    const correct = Detection(
      box: PixelBox(left: 35, top: 13, right: 59, bottom: 51),
      confidence: 0.91,
    );
    const other = Detection(
      box: PixelBox(left: 2, top: 13, right: 25, bottom: 51),
      confidence: 0.91,
    );
    final outcome = await pipeline.localizeVerifiedTongue(photo, correct);
    expect(outcome, isNotNull);
    final (detection, masks) = outcome!;
    expect(detection.box.iou(correct.box), greaterThan(0.85));
    expect(detection.confidence, correct.confidence);
    expect(masks.labels[32 * 64 + 46], 1);
    expect(masks.labels[32 * 64 + 10], 0);
    expect(await pipeline.localizeVerifiedTongue(photo, other), isNull);

    final previousCalls = surfaceRunner.calls;
    final live = await pipeline.localizeVerifiedTongue(
      photo,
      correct,
      refineContour: false,
    );
    expect(live?.$1.box.iou(correct.box), greaterThan(0.85));
    expect(surfaceRunner.calls, previousCalls + 1);
  });

  test(
    'A mirrored surface restores its coordinates with unequal padding',
    () async {
      const width = 34;
      const height = 64;
      final pixels = Int32List(width * height);
      for (var y = 0; y < height; y++) {
        pixels.fillRange(y * width, y * width + width ~/ 2, 0x00ff0000);
      }
      final model = MobileUNetSegmenter(
        runner: _OffsetTongueMaskRunner(mirroredInput: true),
        size: 32,
        classes: 2,
      );
      addTearDown(model.close);
      final (original, combined) = await model.segmentWithHorizontalFlip(
        RgbImage(width: width, height: height, pixels: pixels),
      );
      expect(original.labels[32 * width + 10], 1);
      expect(combined?.labels, orderedEquals(original.labels));
    },
  );

  test('Benchmark 8: History Repository, Progress Trend & JSON Round-Trip', () {
    final first = QuestionnaireRepository.createSampleResult(level: 2)
        .copyWith(id: 'BC-001');
    final second = QuestionnaireRepository.createSampleResult(level: 0)
        .copyWith(id: 'BC-002');

    AssessmentHistoryRepository.save(first, timestamp: 1700000000000);
    AssessmentHistoryRepository.save(second, timestamp: 1700500000000);

    final all = AssessmentHistoryRepository.getAll();
    expect(all.length, 2);
    expect(all.first.id, 'BC-002');

    final trend = AssessmentHistoryRepository.calculateTrend();
    expect(trend.totalAssessments, 2);
    expect(trend.isImproving, isTrue);

    final json = AssessmentHistoryRepository.serializeResult(first);
    final restored = AssessmentHistoryRepository.deserializeResult(json);
    expect(restored, isNotNull);
    expect(restored!.id, 'BC-001');
    expect(restored.tongueRegions.length, 6);
  });

  test('Benchmark 9: LiteRT quality, tongue and coating workflow', () async {
    // 1. ModelBundlePolicy accepts LiteRT MobileSAM
    expect(
      ModelBundlePolicy.accepts(
        ModelBundlePolicy.litertMobileSam,
        'detection',
        'any',
      ),
      isTrue,
    );

    // The foreground supplied by the model is independent of the RGB color.
    const w = 160;
    const h = 96;
    final pixels = Int32List(w * h)..fillRange(0, w * h, 0xFFD8CBB5);
    for (var y = 15; y < 80; y++) {
      for (var x = 43; x < 118; x++) {
        final pale = x >= 68 && x < 96 && y >= 32 && y < 58;
        pixels[y * w + x] = pale ? 0xFFD8CBB5 : 0xFFBA6576;
      }
    }
    pixels[63 * w + 80] = 0xFF383838;
    pixels[40 * w + 80] = 0xFFFFFFFF;
    final sampleImg = RgbImage(width: w, height: h, pixels: pixels);

    const channel = MethodChannel('com.example.mobileapp/litert_runtime');
    final calls = <String>[];
    var tonguePresent = true;
    var poorQuality = false;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      final params = call.arguments as Map<Object?, Object?>;
      final values = params['values'] as Float32List;
      if (call.method == 'assessQuality') {
        expect(values.length, 224 * 224 * 3);
        return Float32List.fromList([
          -5,
          -5,
          -5,
          poorQuality ? 5 : -5,
          -5,
          -5,
          -5,
          5,
        ]);
      }
      expect(values.length, 1024 * 1024 * 3);
      if (call.method == 'detectTongue') {
        expect(values[0], closeTo(-0.485 / 0.229, 0.0001));
        expect(values[1], closeTo(-0.456 / 0.224, 0.0001));
        final map = Float32List(256 * 256);
        if (tonguePresent) {
          for (var y = 0; y < 50; y++) {
            map.fillRange(y * 256, (y + 1) * 256, 0.99);
          }
          for (var y = 76; y < 176; y++) {
            map.fillRange(y * 256 + 70, y * 256 + 186, 0.9);
          }
          map[100 * 256 + 25] = 0.95;
        }
        return map;
      }
      expect(call.method, 'segmentCoating');
      final width = params['width'] as int;
      final height = params['height'] as int;
      final labels = params['labels'] as Float32List;
      expect(labels.sublist(labels.length - 2), [2, 3]);
      expect(values.last, 0);
      final masks = Uint8List(width * height * 3)..[0] = 1;
      for (var y = 20; y < 46; y++) {
        masks.fillRange(y * width + 23, y * width + 62, 1);
      }
      return {
        'masks': masks,
        'scores': Float32List.fromList([0.9, 0, 0]),
      };
    });
    addTearDown(
      () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    const litertPipeline = LiteRtMobileSamPipeline();
    final capture = await TonguePipelineRepository.analyzeRgbImage(sampleImg);
    final completed = TonguePipelineRepository.confirm(
      capture,
      const TongueLandmarks(
        base: PixelPoint(80, 20),
        tip: PixelPoint(80, 75),
        confirmed: true,
      ),
    );
    final analysis = completed.analysis;
    expect(analysis.status, AnalysisStatus.accepted);
    expect(analysis.quality!.decision, QualityDecision.accept);
    expect(analysis.quality!.probabilities.length, 8);
    expect(analysis.partition!.coverage.length, 6);
    expect(analysis.partition!.total.coatingPixels, greaterThan(0));
    expect(analysis.modelReference, ModelBundlePolicy.litertMobileSam);
    final mask = analysis.masks!.labels;
    expect(mask[63 * w + 80], 1);
    expect(mask[40 * w + 80], 1);
    expect(mask[45 * w + 65], 1);
    expect(mask[0], 0);
    expect(mask[36 * w + 16], 0);
    expect(calls, ['assessQuality', 'detectTongue', 'segmentCoating']);

    calls.clear();
    poorQuality = true;
    final poor = await litertPipeline.analyze(sampleImg);
    expect(poor.status, AnalysisStatus.rejected);
    expect(poor.masks, isNotNull);
    expect(calls, ['assessQuality', 'detectTongue']);

    calls.clear();
    tonguePresent = false;
    final negative = await litertPipeline.analyze(sampleImg);
    expect(negative.status, AnalysisStatus.rejected);
    expect(negative.masks, isNull);
    expect(calls, ['assessQuality', 'detectTongue']);

    // 4. AIModelRegistry Integration
    AIModelRegistry.useLiteRtMobileSam();
    expect(AIModelRegistry.tongueAnalyzer.modelName, 'LiteRT-MobileSAM-v2');

    expect(
      AIModelRegistry.tongueAnalyzer.analyzeTongueCoating(Uint8List(0)),
      isEmpty,
    );

    // 5. TonguePipelineRepository bundle selection
    TonguePipelineRepository.selectBundle(ModelBundlePolicy.litertMobileSam);
    expect(
      TonguePipelineRepository.activeBundleId,
      ModelBundlePolicy.litertMobileSam,
    );

    TonguePipelineRepository.selectBundle(ModelBundlePolicy.availableLabels001);
    expect(
      TonguePipelineRepository.activeBundleId,
      ModelBundlePolicy.availableLabels001,
    );

    // Reset back to LiteRT default
    TonguePipelineRepository.selectBundle(ModelBundlePolicy.litertMobileSam);
  });

  test(
    'Uploaded photo retries IQA on the tongue and previews six regions',
    () async {
      const width = 320;
      const height = 240;
      RgbImage photo({required bool sharp, bool hasCoating = false}) {
        final pixels = Int32List(width * height)
          ..fillRange(0, width * height, 0xFF0A0A0A);
        for (var y = 53; y < 183; y++) {
          for (var x = 12; x < 99; x++) {
            final alternate = sharp && (x + y).isEven;
            final coating = hasCoating && x > 30 && x < 75 && y > 65 && y < 110;
            pixels[y * width + x] = coating
                ? (alternate ? 0xFFC9B39F : 0xFFB8A18D)
                : (alternate ? 0xFFA65B69 : 0xFF98525E);
          }
        }
        return RgbImage(width: width, height: height, pixels: pixels);
      }

      const channel = MethodChannel('com.example.mobileapp/litert_runtime');
      final qualityInputs = <Float32List>[];
      var coatingCalls = 0;
      var warnsAboutWholePhoto = false;
      final probabilityMap = Float32List(256 * 256);
      for (var y = 76; y < 176; y++) {
        probabilityMap.fillRange(y * 256 + 10, y * 256 + 78, 0.96);
      }
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'detectTongue') return probabilityMap;
        final params = call.arguments as Map<Object?, Object?>;
        if (call.method == 'assessQuality') {
          qualityInputs.add(params['values'] as Float32List);
          return Float32List.fromList(
            warnsAboutWholePhoto
                ? [-5, -5, -5, -5, 3, -5, 3, -1]
                : [-5, -5, -5, -5, -5, -5, -5, -1],
          );
        }
        expect(call.method, 'segmentCoating');
        coatingCalls++;
        final count = (params['width'] as int) * (params['height'] as int);
        return {'masks': Uint8List(3 * count), 'scores': Float32List(3)};
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );

      final good = await OnnxTonguePostCaptureEvaluator.evaluateRgbImage(
        photo(sharp: true),
        importedPhoto: true,
      );
      expect(qualityInputs, hasLength(2));
      expect(
        qualityInputs.first[224 * 100 * 3],
        isNot(qualityInputs.last[224 * 100 * 3]),
      );
      expect(good.evaluation.isPassed, isTrue);
      expect(
        good.previewDividers!.regionCentroids.keys,
        unorderedEquals(['A', 'B', 'C', 'D', 'E', 'F']),
      );
      final confirmed = await OnnxTonguePostCaptureEvaluator.confirmCapture(
        good,
        good.suggestedLandmarks!,
      );
      expect(confirmed!.modelOutput.regions, hasLength(6));

      qualityInputs.clear();
      final blurry = await OnnxTonguePostCaptureEvaluator.evaluateRgbImage(
        photo(sharp: false),
        importedPhoto: true,
      );
      expect(qualityInputs, hasLength(1));
      expect(blurry.evaluation.isTongueDetected, isTrue);
      expect(blurry.evaluation.isPassed, isFalse);
      expect(blurry.evaluation.rejectionReason, contains('chưa đủ nét'));
      expect(blurry.previewPartition!.coverage, hasLength(6));
      expect(blurry.previewDividers!.regionCentroids, hasLength(6));
      expect(blurry.coatingOverlayImage, isNull);
      expect(
        await OnnxTonguePostCaptureEvaluator.confirmCapture(
          blurry,
          blurry.suggestedLandmarks!,
        ),
        isNull,
      );

      const onnxChannel = MethodChannel('com.example.mobileapp/onnx_runtime');
      var confirmsTongue = true;
      final loadedOnnxAssets = <String>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(onnxChannel, (
        call,
      ) async {
        switch (call.method) {
          case 'ping':
            return true;
          case 'loadSession':
            final asset =
                (call.arguments as Map<Object?, Object?>)['assetPath']
                    as String;
            loadedOnnxAssets.add(asset);
            return asset;
          case 'runSession':
            return {
              'shape': [1, 5, 1],
              'values': [
                55.0,
                158.0,
                88.0,
                132.0,
                confirmsTongue ? 0.93 : 0.02,
              ],
            };
          case 'closeSession':
            return null;
          default:
            throw MissingPluginException(call.method);
        }
      });
      addTearDown(() {
        TonguePipelineRepository.reset();
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
          onnxChannel,
          null,
        );
      });

      warnsAboutWholePhoto = true;
      qualityInputs.clear();
      final callsBeforeConfirmation = coatingCalls;
      final rgb = photo(sharp: true, hasCoating: true);
      final detections = await Future.wait([
        TonguePipelineRepository.detectLiveTongue(rgb),
        TonguePipelineRepository.detectLiveTongue(rgb),
      ]);
      expect(detections, everyElement(isNotNull));
      expect(loadedOnnxAssets, [
        'assets/models/compact/yolo11n_tongue_detector_v4.onnx',
      ]);
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
          .drawColor(const ui.Color(0xFF98525E), ui.BlendMode.src);
      final picture = recorder.endRecording();
      final sourceImage = picture.toImageSync(width, height);
      picture.dispose();
      addTearDown(sourceImage.dispose);

      final recognized = await OnnxTonguePostCaptureEvaluator.recognizeRgb(
        rgb,
        uiImage: sourceImage,
      );
      expect(recognized.message, isNull);
      expect(loadedOnnxAssets, hasLength(4));
      expect(loadedOnnxAssets.toSet(), hasLength(4));
      final preview = recognized.capture!;
      expect(preview.contour.normalizedPoints, isNotEmpty);
      expect(preview.capturedImage!.width, width);
      expect(preview.capturedImage!.height, height);
      expect(
        preview.preview!.image.height,
        greaterThan(preview.preview!.image.width),
      );
      expect(preview.snapshot.analysis.partition, isNull);
      expect(preview.snapshot.analysis.masks!.labels, isNot(contains(2)));
      expect(qualityInputs, isEmpty);
      expect(coatingCalls, callsBeforeConfirmation);

      final axis = preview.landmarks;
      expect(
        await preview.withLandmarks(axis.copyWith(tip: axis.base)),
        isNull,
      );
      final corrected = (await preview.withLandmarks(
        TongueLandmarks(base: axis.tip, tip: axis.base, confirmed: false),
      ))!;
      addTearDown(corrected.dispose);
      final original = corrected.preview!;
      expect(original.regionCenters, hasLength(6));
      final correctedBase = original.sourcePoint(original.base!);
      expect(correctedBase.y, closeTo(axis.tip.y, 1e-9));
      expect(coatingCalls, callsBeforeConfirmation);

      final coated =
          await OnnxTonguePostCaptureEvaluator.analyzeRecognizedCapture(
            corrected,
          );
      expect(coated.capture?.modelOutput.regions, hasLength(6));
      final outlines = coated.capture!.modelOutput.regionOutlines;
      expect(outlines, hasLength(6));
      for (final loops in outlines.values) {
        expect(loops, isNotEmpty);
        for (final loop in loops) {
          expect(loop.length, greaterThanOrEqualTo(3));
          expect(
            loop.every(
              (point) =>
                  point.x >= 0 && point.x <= 1 && point.y >= 0 && point.y <= 1,
            ),
            isTrue,
          );
        }
      }
      expect(coated.capture?.capturedImage?.width, original.image.width);
      expect(coated.capture?.capturedImage?.height, original.image.height);
      expect(coated.capture?.overlayImage?.width, original.image.width);
      expect(coated.capture?.overlayImage?.height, original.image.height);
      final centers = coated.capture!.modelOutput.regionCentroids;
      expect(centers.keys, unorderedEquals(original.regionCenters.keys));
      for (final entry in centers.entries) {
        final previewCenter = original.regionCenters[entry.key]!;
        expect(entry.value.x, closeTo(previewCenter.x, .02));
        expect(entry.value.y, closeTo(previewCenter.y, .02));
      }
      expect(
        coated.capture!.modelOutput.regions.map(
          (region) => region.coatingThicknessEstimate,
        ),
        everyElement(isNull),
      );
      expect(coated.retakeReason, isNull);
      expect(coated.capture!.modelOutput.coatingColorEstimate, isNull);
      expect(coated.capture!.modelOutput.tongueExpert, isNull);
      expect(loadedOnnxAssets, hasLength(4));
      expect(coatingCalls, callsBeforeConfirmation + 1);
      expect(corrected.snapshot.analysis.masks!.labels, isNot(contains(2)));
      preview.dispose();
      coated.capture?.dispose();

      final blurryRecognition =
          await OnnxTonguePostCaptureEvaluator.recognizeRgb(
            photo(sharp: false),
          );
      final blurryPreview = blurryRecognition.capture!;
      final blurryCoating =
          await OnnxTonguePostCaptureEvaluator.analyzeRecognizedCapture(
            blurryPreview,
          );
      expect(blurryCoating.capture, isNull);
      expect(blurryCoating.retakeReason, contains('Ảnh lưỡi bị mờ'));
      expect(coatingCalls, callsBeforeConfirmation + 1);
      blurryPreview.dispose();

      confirmsTongue = false;
      final noTongue = await OnnxTonguePostCaptureEvaluator.recognizeRgb(
        photo(sharp: true),
      );
      expect(noTongue.capture, isNull);
      expect(noTongue.message, contains('Không xác định được lưỡi'));
      expect(qualityInputs, isEmpty);
      expect(coatingCalls, callsBeforeConfirmation + 1);
    },
  );
}
