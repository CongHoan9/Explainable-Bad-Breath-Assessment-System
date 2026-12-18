import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobileapp/data/history/assessment_history_repository.dart';
import 'package:mobileapp/engine/vision/onnx_tensor_runner.dart';
import 'package:mobileapp/engine/vision/onnx_tongue_post_capture_evaluator.dart';
import 'package:mobileapp/engine/vision/tongue_mask_visualizer.dart';
import 'package:mobileapp/engine/vision/tongue_portrait.dart';
import 'package:mobileapp/engine/vision/vision_types.dart';
import 'package:mobileapp/model/questionnaire_models.dart';
import 'package:mobileapp/ui/breath_care_camera_screen.dart';

ui.Image sample(int w, int h, {bool overlay = false}) {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  if (!overlay) canvas.drawColor(const Color(0xff202020), ui.BlendMode.src);
  canvas.drawCircle(
    const Offset(40, 60),
    7,
    Paint()..color = const Color(0xffff0000),
  );
  final picture = recorder.endRecording();
  final photo = picture.toImageSync(w, h);
  picture.dispose();
  return photo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Off-center contour stays centered and reversible after rotation and crop',
    () {
      const axis = TongueLandmarks(
        base: PixelPoint(80, 30),
        tip: PixelPoint(130, 180),
        confirmed: true,
      );
      const contour = [
        NormalizedPoint(.1, .1),
        NormalizedPoint(.3, .1),
        NormalizedPoint(.4, .6),
        NormalizedPoint(.2, .6),
      ];
      final view = TonguePortrait.along(400, 300, axis, contour: contour);
      final points = view.line(contour);
      expect(view.width, lessThan(400));
      expect(
        view.project(axis.base).x,
        closeTo(view.project(axis.tip).x, 1e-7),
      );
      for (final values in [points.map((p) => p.x), points.map((p) => p.y)]) {
        expect(
          values.reduce(math.min) + values.reduce(math.max),
          closeTo(1, 1e-7),
        );
        expect(values.reduce(math.min), greaterThan(0));
      }
      expect(view.inverse(points.first).x, closeTo(40, 1e-7));
      expect(view.inverse(points.first).y, closeTo(30, 1e-7));
    },
  );

  test('Automatic direction requires a clear taper', () {
    TongueMasks mask(bool tapered) {
      final labels = Uint8List(100 * 120);
      for (var y = 10; y < 110; y++) {
        final half = tapered ? 35 - y ~/ 4 : 25;
        labels.fillRange(y * 100 + 50 - half, y * 100 + 50 + half, 1);
      }
      return TongueMasks(width: 100, height: 120, labels: labels);
    }

    expect(
      TongueMaskVisualizer.estimatePortraitLandmarks(
        mask(false),
        requireDirection: true,
      ),
      isNull,
    );
    final axis = TongueMaskVisualizer.estimatePortraitLandmarks(
      mask(true),
      requireDirection: true,
    )!;
    expect(axis.tip.y, greaterThan(axis.base.y));
  });

  test('every integer angle on portrait, landscape and square inputs is upright and reversible', () {
    for (final (w, h) in [(800, 320), (320, 800), (512, 512)]) {
      for (var degree = 0; degree < 360; degree++) {
        final angle = degree * math.pi / 180;
        final axis = TongueLandmarks(
          base: PixelPoint(w / 2, h / 2),
          tip: PixelPoint(
            w / 2 + 100 * math.sin(angle),
            h / 2 + 100 * math.cos(angle),
          ),
          confirmed: true,
        );
        final view = TonguePortrait.along(w, h, axis);
        final base = view.project(axis.base), tip = view.project(axis.tip);
        expect(view.width, lessThan(view.height));
        expect(base.x, closeTo(tip.x, 1e-8));
        expect((tip.y - base.y) * view.height, closeTo(100, 1e-8));
        for (final x in [0.0, w.toDouble()]) {
          for (final y in [0.0, h.toDouble()]) {
            final pos = view.project(PixelPoint(x, y));
            expect(pos.x, inInclusiveRange(-1e-8, 1 + 1e-8));
            expect(pos.y, inInclusiveRange(-1e-8, 1 + 1e-8));
            final source = view.inverse(pos);
            expect(source.x, closeTo(x, 1e-8));
            expect(source.y, closeTo(y, 1e-8));
          }
        }
      }
    }
  });

  test('portrait history grid, pixels, contours, transparent coating and scores stay registered', () async {
    final source = sample(200, 120);
    final rawMask = sample(200, 120, overlay: true);
    addTearDown(source.dispose);
    addTearDown(rawMask.dispose);
    const grid = [
      NormalizedPoint(.1, .85),
      NormalizedPoint(.1, .15),
      NormalizedPoint(.9, .15),
      NormalizedPoint(.9, .85),
    ];
    const output = TongueSegmentationModelOutput(
      contourPoints: grid,
      gridFrame: grid,
      regionCentroids: {
        'B': NormalizedPoint(.2, .5),
        'E': NormalizedPoint(.8, .5),
      },
      dividerPolylines: [
        [NormalizedPoint(.1, .4), NormalizedPoint(.9, .4)],
      ],
      regionOutlines: {
        1: [grid],
      },
      posteriorCoveragePercent: 78,
      totalCoveragePercent: 37,
    );
    final view = TonguePortrait.fromHistory(source, output)!;
    final rotated = view.transform(output);
    final photo = view.render(source),
        mask = view.render(rawMask, overlay: true);
    addTearDown(photo.dispose);
    addTearDown(mask.dispose);
    expect(view.upright(rotated.gridFrame), isTrue);
    expect(rotated.gridFrame.first.y, closeTo(.1, 1e-9));
    expect(
      rotated.regionOutlines[1]!.first.first.x,
      closeTo(rotated.contourPoints.first.x, 1e-9),
    );
    final b = rotated.regionCentroids['B']!;
    expect(b.y, lessThan(rotated.regionCentroids['E']!.y));
    for (final img in [photo, mask]) {
      final data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final idx =
          4 *
          ((img.height * b.y).round() * img.width + (img.width * b.x).round());
      expect(data.getUint8(idx), 255);
      expect(data.getUint8(idx + 3), 255);
      expect(data.getUint8(3), img == mask ? 0 : 255);
    }
    final restored = AssessmentHistoryRepository.deserializeResult(
      AssessmentHistoryRepository.serializeResult(
        FullAssessmentResult(tongueSegmentation: rotated),
      ),
    )!.tongueSegmentation!;
    expect(restored.posteriorCoveragePercent, 78);
    expect(restored.totalCoveragePercent, 37);
    expect(TonguePortrait.fromHistory(photo, restored)!.unchanged, isTrue);
  });

  test('turn, reverse, fine tune and reset use original mask and recalculate posterior regions', () async {
    const w = 200, h = 120;
    final labels = Uint8List(w * h);
    for (var y = 15; y < 105; y++) {
      for (var x = 20; x < 180; x++) {
        labels[y * w + x] = x < 70 ? 2 : 1;
      }
    }
    final masks = TongueMasks(width: w, height: h, labels: labels);
    final original = RecognizedTongueCapture(
      snapshot: CapturedTongueAnalysis(
        uiImage: sample(w, h),
        image: RgbImage(width: w, height: h, pixels: Int32List(w * h)),
        analysis: TongueAnalysis(
          status: AnalysisStatus.needsLandmarks,
          message: '',
          masks: masks,
        ),
      ),
      contour: TongueMaskVisualizer.extractTongueContour(masks),
      landmarks: const TongueLandmarks(
        base: PixelPoint(100, 20),
        tip: PixelPoint(100, 100),
        confirmed: false,
        useVisibleLimits: true,
      ),
    );
    addTearDown(original.dispose);
    final right = (await original.rotatePreview(90))!;
    final reversed = (await right.rotatePreview(180))!;
    final fine = (await reversed.rotatePreview(-1))!;
    final reset = (await fine.resetPreview(original.landmarks))!;
    for (final step in [right, reversed, fine, reset]) {
      addTearDown(step.dispose);
      final preview = step.preview!;
      expect(preview.portrait!.upright(preview.gridFrame), isTrue);
      expect(preview.regionCenters, hasLength(6));
      expect(step.snapshot.analysis.masks, same(masks));
    }
    double coverage(RecognizedTongueCapture v) =>
        OnnxTonguePostCaptureEvaluator.recomputePreview(
          masks,
          v.landmarks,
        ).$1!.posteriorCoveragePercent!;
    expect(coverage(right), greaterThan(85));
    expect(coverage(reversed), 0);
    expect(reset.landmarks, same(original.landmarks));
    expect(fine.preview!.portrait!.angle, closeTo(-91 * math.pi / 180, 1e-7));
  });

  testWidgets(
    'failed import can be rotated and resubmitted for actual recognition',
    (tester) async {
      final photo = sample(200, 120);
      addTearDown(photo.dispose);
      final encoded = (await tester.runAsync(
        () => photo.toByteData(format: ui.ImageByteFormat.png),
      ))!;
      final sizes = <(int, int)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BreathCareCameraScreen(
              pickPhoto: () async =>
                  XFile.fromData(encoded.buffer.asUint8List()),
              onBackToHome: () {},
              onProceedToQuiz: (_) => fail('must first detect a tongue'),
              recognizePhoto: (bytes) async {
                final data = ByteData.sublistView(bytes);
                sizes.add((data.getUint32(16), data.getUint32(20)));
                return (capture: null, message: 'Thử xoay ảnh');
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> press(Finder button) async {
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pump(const Duration(milliseconds: 300));
      }

      await press(find.text('Tải ảnh lên'));
      for (
        var i = 0;
        i < 30 && find.text('Nhận diện lại').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Nhận diện lại'), findsOneWidget);
      await press(find.byKey(const ValueKey('turn-90')));
      await press(find.text('Nhận diện lại'));
      for (var i = 0; i < 30 && sizes.length < 2; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(sizes, [(200, 120), (120, 200)]);
      expect(find.text('Tiếp tục'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
